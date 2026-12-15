import HeaderCore
public import UIKit

@MainActor
public protocol HeaderViewControllerDelegate: AnyObject {
    func headerViewController(_ headerViewController: HeaderViewController, scrollStateDidChange state: HeaderViewController.ScrollState)
}

public final class HeaderViewController: UIViewController {
    
    let layoutAttributes = LayoutAttributes()
    var hostedHeaderControllers: [HeaderSlot: UIViewController] = [:]
    
    public enum ScrollState: Equatable, Hashable, Sendable {
        case stretched
        case shrinking(isContentViewOverlappingSafeArea: Bool)
        case pinned
    }
    
    public private(set) var scrollState: ScrollState = .shrinking(
        isContentViewOverlappingSafeArea: false
    ) {
        didSet {
            if oldValue != scrollState {
                onScrollStateChanged()
            }
        }
    }
    
    // MARK: - UI Elements
    public let headerView = HeaderView()
    
    public weak var delegate: HeaderViewControllerDelegate?
    
    public override var navigationItem: UINavigationItem {
        rootViewController.navigationItem
    }
    
    private var activeScrollView: UIScrollView? {
        activeScrollViewCoordinator.activeScrollView
    }
    
    private var headerViewHeight: CGFloat {
        headerView.headerViewHeight(for: view.bounds.width)
    }

    private var contentViewTopOffset: CGFloat {
        headerView.contentViewTopOffset(for: view.bounds.width)
    }

    private var minimumHeaderHeight: CGFloat {
        headerView.paletteHeight(for: view.bounds.width)
    }
    
    private var topInset: CGFloat {
        -view.safeAreaInsets.top
    }
    
    // MARK: - Child View Controller
    public let rootViewController: UIViewController
    
    // Workaround: iPhone DuoのnavigationBarがsafeAreaの外まで引かれていないので自前で描画する
    private let topToolbarBackgroundView = ToolbarBackgroundView()
    private var topToolbarBackgroundViewHeightConstraint: NSLayoutConstraint?
    
    public init(rootViewController: UIViewController) {
        self.rootViewController = rootViewController
        super.init(nibName: nil, bundle: nil)
        headerView.delegate = self
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Constraints
    private let headerLayoutGuide = UILayoutGuide()
    private lazy var headerTopConstraint: NSLayoutConstraint = {
        headerLayoutGuide.topAnchor.constraint(equalTo: view.topAnchor, constant: 0)
    }()
    private lazy var headerBottomConstraint: NSLayoutConstraint = {
        headerLayoutGuide.bottomAnchor.constraint(equalTo: view.topAnchor, constant: headerViewHeight)
    }()
    
    private var headerViewLayoutCoordinator: HeaderViewLayoutCoordinator?
    private var pendingScrollOffsetSynchronizer: PendingScrollOffsetSynchronizer?
    private let scrollViewPanGestureRelay = ScrollViewPanGestureRelay()
    
    private lazy var additionalSafeAreaInsetsCoordinator = AdditionalSafeAreaInsetsCoordinator(
        rootViewController: rootViewController,
        inset: { [weak self] in self?.topInset ?? 0 },
        headerViewHeight: { [weak self] in
            self?.headerViewHeight ?? 0
        },
        minimumHeaderHeight: { [weak self] in
            self?.minimumHeaderHeight ?? 0
        },
        availableHeight: { [weak self] in
            guard let self else { return 0 }
            let availableHeight = view.safeAreaLayoutGuide.layoutFrame.height - minimumHeaderHeight
            return max(0, availableHeight)
        }
    )
    private lazy var activeScrollViewCoordinator = ActiveScrollViewCoordinator(
        onContentOffsetChange: { [weak self] scrollView in
            self?.applyHeaderLayout(for: scrollView)
        },
        onDidActivateScrollView: { [weak self] scrollView in
            guard let self else { return }
            scrollViewPanGestureRelay.updatePanGestureProxy(for: scrollView, in: view)
        }
    )
    
    // MARK: - Lifecycle
    public override func viewDidLoad() {
        super.viewDidLoad()
        
        topToolbarBackgroundView.alpha = 0
        topToolbarBackgroundViewHeightConstraint = topToolbarBackgroundView.heightAnchor.constraint(equalToConstant: 0)
        view.addSubview(topToolbarBackgroundView)
        topToolbarBackgroundView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            topToolbarBackgroundView.topAnchor.constraint(equalTo: view.topAnchor),
            topToolbarBackgroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topToolbarBackgroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topToolbarBackgroundViewHeightConstraint!
        ])
        
        pendingScrollOffsetSynchronizer = PendingScrollOffsetSynchronizer(
            activeScrollView: { [weak self] in self?.activeScrollView },
            minimumHeaderHeight: { [weak self] in
                self?.minimumHeaderHeight ?? 0
            },
            safeAreaTop: { [weak self] in
                self?.view.safeAreaInsets.top ?? 0
            }
        )
        
        embedViewController()
        setupHeaderView()
        
        additionalSafeAreaInsetsCoordinator.refresh()
    }
    
    public override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        
        if activeScrollView == nil,
           let scrollView = rootViewController.contentScrollView(for: .top) {
            didFinishTransition(to: scrollView)
        }
    }
    
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateLayoutAttributesSafeAreaInsets()
        refreshHeaderLayout()
        if view.subviews.last !== topToolbarBackgroundView {
            view.bringSubviewToFront(topToolbarBackgroundView)
        }
    }
    
    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        
        updateLayoutAttributesSafeAreaInsets()
        if isViewLoaded {
            topToolbarBackgroundViewHeightConstraint?.constant = view.safeAreaInsets.top
            refreshHeaderLayout()
        }
    }

    private func updateLayoutAttributesSafeAreaInsets() {
        guard isViewLoaded else { return }
        let topInset: CGFloat
        let bottomInset: CGFloat
        if let window = view.window {
            let frameInWindow = view.convert(view.bounds, to: window)
            let vertical = InsetCalculation.modalAwareVerticalSafeArea(
                windowTopInset: Double(window.safeAreaInsets.top),
                windowBottomInset: Double(window.safeAreaInsets.bottom),
                viewMinYInWindow: Double(frameInWindow.minY),
                viewMaxYInWindow: Double(frameInWindow.maxY),
                windowHeight: Double(window.bounds.height)
            )
            topInset = CGFloat(vertical.top)
            bottomInset = CGFloat(vertical.bottom)
        } else {
            topInset = view.safeAreaInsets.top
            bottomInset = view.safeAreaInsets.bottom
        }
        let horizontalInsets = view.safeAreaInsets
        let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        layoutAttributes.setSafeAreaInsets(
            top: topInset,
            leading: isRTL ? horizontalInsets.right : horizontalInsets.left,
            bottom: bottomInset,
            trailing: isRTL ? horizontalInsets.left : horizontalInsets.right
        )
    }

    @MainActor deinit {
        pendingScrollOffsetSynchronizer?.stopObservingPendingScrollOffsets()
    }
    
    // MARK: - Setup
    private func setupHeaderView() {
        view.addLayoutGuide(headerLayoutGuide)
        headerBottomConstraint.priority = .defaultHigh
        headerViewLayoutCoordinator = HeaderViewLayoutCoordinator(
            headerTopConstraint: headerTopConstraint,
            headerBottomConstraint: headerBottomConstraint
        )
        NSLayoutConstraint.activate([
            headerTopConstraint,
            headerLayoutGuide.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerLayoutGuide.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerBottomConstraint,
        ])
        
        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.delegate = self
        view.addSubview(headerView)
        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: headerLayoutGuide.topAnchor),
            headerLayoutGuide.bottomAnchor.constraint(equalTo: headerView.bottomAnchor),
            headerView.leadingAnchor.constraint(equalTo: headerLayoutGuide.leadingAnchor),
            headerLayoutGuide.trailingAnchor.constraint(equalTo: headerView.trailingAnchor),
        ])
    }
    
    func willTransition(to pendingScrollViews: [UIScrollView]) {
        pendingScrollOffsetSynchronizer?.startObservingPendingScrollOffsets(pendingScrollViews)
        pendingScrollOffsetSynchronizer?.synchronizePendingScrollOffsets(pendingScrollViews)
        var observedScrollViews = pendingScrollViews
        if let activeScrollView {
            observedScrollViews.append(activeScrollView)
        }
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews(observedScrollViews)
    }
    
    func didFinishTransition(to scrollView: UIScrollView) {
        pendingScrollOffsetSynchronizer?.stopObservingPendingScrollOffsets()
        startObservingCurrentScrollView(scrollView)
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([scrollView])
    }

    func didCancelTransition() {
        pendingScrollOffsetSynchronizer?.stopObservingPendingScrollOffsets()
        if let activeScrollView {
            additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([activeScrollView])
        } else {
            additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
        }
    }

    public func clearActiveScrollView() {
        pendingScrollOffsetSynchronizer?.stopObservingPendingScrollOffsets()
        activeScrollViewCoordinator.stopObserving()
        scrollViewPanGestureRelay.restorePanGestureProxy()
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
        applyInitialHeaderLayout()
    }
    
    private func embedViewController() {
        addChild(rootViewController)
        view.addSubview(rootViewController.view)
        rootViewController.view.translatesAutoresizingMaskIntoConstraints = false
        rootViewController.didMove(toParent: self)
        NSLayoutConstraint.activate([
            rootViewController.view.topAnchor.constraint(equalTo: view.topAnchor),
            view.bottomAnchor.constraint(equalTo: rootViewController.view.bottomAnchor),
            rootViewController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: rootViewController.view.trailingAnchor)
        ])
    }
    
    private func startObservingCurrentScrollView(_ scrollView: UIScrollView) {
        activeScrollViewCoordinator.startObserving(scrollView)
    }

    // MARK: - Observation
    private func refreshHeaderLayout() {
        additionalSafeAreaInsetsCoordinator.refresh()
        if let activeScrollView {
            applyHeaderLayout(for: activeScrollView)
        } else {
            applyInitialHeaderLayout()
        }
    }

    private func applyInitialHeaderLayout() {
        let initial = HeaderLayout.initial(
            inset: Double(topInset),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            headerHeight: Double(headerViewHeight),
            safeAreaTop: Double(view.safeAreaInsets.top)
        )
        let topConstant = CGFloat(initial.topConstant)
        let bottomConstant = CGFloat(initial.bottomConstant)
        if headerTopConstraint.constant != topConstant {
            headerTopConstraint.constant = topConstant
        }
        if headerBottomConstraint.constant != bottomConstant {
            headerBottomConstraint.constant = bottomConstant
        }
    }

    private func applyHeaderLayout(for scrollView: UIScrollView) {
        guard let headerViewLayoutCoordinator else { return }
        let layoutState = headerViewLayoutCoordinator.calculateLayoutState(
            for: scrollView,
            inset: topInset,
            minimumHeaderHeight: minimumHeaderHeight,
            headerHeight: headerViewHeight,
            safeAreaTop: view.safeAreaInsets.top,
            contentViewTopOffset: contentViewTopOffset
        )
        headerViewLayoutCoordinator.applyLayout(layoutState)
        scrollState = ScrollState(from: layoutState.state)
    }
    
    private func onScrollStateChanged() {
        switch self.scrollState {
        case .shrinking(true), .pinned:
            setNavigationBarHidden(false, animated: true)
        default:
            setNavigationBarHidden(true, animated: true)
        }
        
        delegate?.headerViewController(self, scrollStateDidChange: scrollState)
    }
    
    private func setNavigationBarHidden(_ hidden: Bool, animated: Bool) {
        func action() {
            topToolbarBackgroundView.alpha = hidden ? 0 : 1
        }
        
        if animated {
            UIView.animate(
                withDuration: CATransaction.animationDuration(),
                delay: 0,
                options: [.beginFromCurrentState, .allowUserInteraction]
            ) {
                action()
            }
        } else {
            action()
        }
    }
}

extension HeaderViewController: HeaderViewDelegate {
    func headerViewDidChangeLayoutHeight(_ headerView: HeaderView) {
        refreshHeaderLayout()
        view.setNeedsLayout()
    }

    func headerView(_ headerView: HeaderView, didRemoveSubview subview: UIView) {
        detachHeaderHostingController(matching: subview)
    }
}

private extension HeaderViewController.ScrollState {
    init(from state: HeaderViewLayoutCoordinator.HeaderScrollState) {
        switch state {
        case .stretched:
            self = .stretched
        case .shrinking(_, let isContentViewOverlappingSafeArea):
            self = .shrinking(isContentViewOverlappingSafeArea: isContentViewOverlappingSafeArea)
        case .pinned:
            self = .pinned
        }
    }
}
