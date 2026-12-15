internal import HeaderCore
public import UIKit

@MainActor
public protocol HeaderViewControllerDelegate: AnyObject {
    func headerViewController(_ headerViewController: HeaderViewController, scrollStateDidChange state: HeaderViewController.ScrollState)
}

public final class HeaderViewController: UIViewController {
    public enum ScrollState: Equatable, Hashable, Sendable {
        case stretched
        case shrinking(isContentViewOverlappingSafeArea: Bool)
        case pinned
    }

    public enum TopBarBackground {
        case automatic
        case none
        case custom(UIView)
    }

    let layoutAttributes = LayoutAttributes()
    var hostedHeaderControllers: [HeaderSlot: UIViewController] = [:]

    public private(set) var scrollState: ScrollState = .shrinking(
        isContentViewOverlappingSafeArea: false
    ) {
        didSet {
            if oldValue != scrollState {
                onScrollStateChanged()
            }
        }
    }

    public var topBarBackground: TopBarBackground = .automatic {
        didSet {
            if isViewLoaded {
                installTopBarBackgroundView()
            }
        }
    }

    // MARK: - UI Elements
    public let headerView = HeaderView()

    public weak var delegate: HeaderViewControllerDelegate?

    public override var navigationItem: UINavigationItem {
        rootViewController.navigationItem
    }

    public override var childForStatusBarStyle: UIViewController? {
        rootViewController
    }

    public override var childForStatusBarHidden: UIViewController? {
        rootViewController
    }

    public override var childForHomeIndicatorAutoHidden: UIViewController? {
        rootViewController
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

    private var installedTopBarBackgroundView: UIView?
    private var topBarBackgroundHeightConstraint: NSLayoutConstraint?

    public init(rootViewController: UIViewController) {
        self.rootViewController = rootViewController
        super.init(nibName: nil, bundle: nil)
        headerView.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Constraints & Coordinators
    private let headerLayoutGuide = UILayoutGuide()
    private lazy var headerTopConstraint: NSLayoutConstraint = {
        headerLayoutGuide.topAnchor.constraint(equalTo: view.topAnchor, constant: 0)
    }()
    private lazy var headerBottomConstraint: NSLayoutConstraint = {
        headerLayoutGuide.bottomAnchor.constraint(equalTo: view.topAnchor, constant: headerViewHeight)
    }()

    private lazy var headerViewLayoutCoordinator = HeaderViewLayoutCoordinator(
        headerTopConstraint: headerTopConstraint,
        headerBottomConstraint: headerBottomConstraint
    )
    private lazy var pendingScrollOffsetSynchronizer = PendingScrollOffsetSynchronizer(
        activeScrollView: { [weak self] in self?.activeScrollView },
        minimumHeaderHeight: { [weak self] in
            self?.minimumHeaderHeight ?? 0
        },
        safeAreaTop: { [weak self] in
            self?.view.safeAreaInsets.top ?? 0
        }
    )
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

        embedViewController()
        setupHeaderView()
        installTopBarBackgroundView()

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
        if let installedTopBarBackgroundView,
           view.subviews.last !== installedTopBarBackgroundView {
            view.bringSubviewToFront(installedTopBarBackgroundView)
        }
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()

        updateLayoutAttributesSafeAreaInsets()
        if isViewLoaded {
            topBarBackgroundHeightConstraint?.constant = view.safeAreaInsets.top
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
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
    }

    // MARK: - Header Child View Controllers
    public func setHeaderBanner(_ viewController: UIViewController?) {
        replaceHeaderChildViewController(viewController, slot: .banner) { [weak self] view in
            self?.headerView.bannerView = view
        }
    }

    public func setHeaderContent(_ viewController: UIViewController?) {
        replaceHeaderChildViewController(viewController, slot: .content) { [weak self] view in
            self?.headerView.contentView = view
        }
    }

    public func setHeaderPalette(_ viewController: UIViewController?) {
        replaceHeaderChildViewController(viewController, slot: .palette) { [weak self] view in
            self?.headerView.paletteView = view
        }
    }

    func replaceHeaderChildViewController(
        _ viewController: UIViewController?,
        slot: HeaderSlot,
        assignView: (UIView?) -> Void
    ) {
        detachHeaderHostingController(for: slot)
        guard let viewController else {
            assignView(nil)
            return
        }
        addChild(viewController)
        hostedHeaderControllers[slot] = viewController
        assignView(viewController.view)
        viewController.didMove(toParent: self)
    }

    func detachHeaderHostingController(for slot: HeaderSlot) {
        guard let existing = hostedHeaderControllers.removeValue(forKey: slot) else { return }
        existing.willMove(toParent: nil)
        existing.viewIfLoaded?.removeFromSuperview()
        existing.removeFromParent()
    }

    func detachHeaderHostingController(matching subview: UIView) {
        guard let slot = hostedHeaderControllers.first(where: { $0.value.viewIfLoaded === subview })?.key else {
            return
        }
        detachHeaderHostingController(for: slot)
    }

    // MARK: - Page Transition Coordination
    public func willTransition(to pendingScrollViews: [UIScrollView]) {
        pendingScrollOffsetSynchronizer.startObservingPendingScrollOffsets(pendingScrollViews)
        pendingScrollOffsetSynchronizer.synchronizePendingScrollOffsets(pendingScrollViews)
        var observedScrollViews = pendingScrollViews
        if let activeScrollView {
            observedScrollViews.append(activeScrollView)
        }
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews(observedScrollViews)
    }

    public func willTransition(to pendingScrollView: UIScrollView) {
        willTransition(to: [pendingScrollView])
    }

    public func didFinishTransition(to scrollView: UIScrollView?) {
        guard let scrollView else {
            clearActiveScrollView()
            return
        }
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        activeScrollViewCoordinator.startObserving(scrollView)
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([scrollView])
    }

    public func didCancelTransition() {
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        if let activeScrollView {
            additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([activeScrollView])
        } else {
            additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
        }
    }

    public func clearActiveScrollView() {
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        activeScrollViewCoordinator.stopObserving()
        scrollViewPanGestureRelay.restorePanGestureProxy()
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
        applyInitialHeaderLayout()
    }

    // MARK: - Setup
    private func setupHeaderView() {
        view.addLayoutGuide(headerLayoutGuide)
        headerBottomConstraint.priority = .defaultHigh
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

    private func installTopBarBackgroundView() {
        installedTopBarBackgroundView?.removeFromSuperview()
        installedTopBarBackgroundView = nil
        topBarBackgroundHeightConstraint = nil

        let backgroundView: UIView?
        switch topBarBackground {
        case .automatic:
            backgroundView = ToolbarBackgroundView()
        case .none:
            backgroundView = nil
        case .custom(let customView):
            backgroundView = customView
        }

        guard let backgroundView else { return }
        let heightConstraint = backgroundView.heightAnchor.constraint(equalToConstant: view.safeAreaInsets.top)
        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(backgroundView)
        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: view.topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            heightConstraint,
        ])
        installedTopBarBackgroundView = backgroundView
        topBarBackgroundHeightConstraint = heightConstraint
        setTopBarBackgroundHidden(!shouldShowTopBarBackground(for: scrollState), animated: false)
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
        guard isViewLoaded else { return }
        headerViewLayoutCoordinator.applyInitialLayout(
            inset: topInset,
            minimumHeaderHeight: minimumHeaderHeight,
            headerHeight: headerViewHeight,
            safeAreaTop: view.safeAreaInsets.top
        )
    }

    private func applyHeaderLayout(for scrollView: UIScrollView) {
        let state = headerViewLayoutCoordinator.applyLayout(
            for: scrollView,
            inset: topInset,
            minimumHeaderHeight: minimumHeaderHeight,
            headerHeight: headerViewHeight,
            safeAreaTop: view.safeAreaInsets.top,
            contentViewTopOffset: contentViewTopOffset
        )
        scrollState = ScrollState(from: state)
    }

    private func shouldShowTopBarBackground(for state: ScrollState) -> Bool {
        switch state {
        case .shrinking(true), .pinned:
            return true
        default:
            return false
        }
    }

    private func onScrollStateChanged() {
        setTopBarBackgroundHidden(!shouldShowTopBarBackground(for: scrollState), animated: true)
        delegate?.headerViewController(self, scrollStateDidChange: scrollState)
    }

    private func setTopBarBackgroundHidden(_ hidden: Bool, animated: Bool) {
        guard let installedTopBarBackgroundView else { return }
        func action() {
            installedTopBarBackgroundView.alpha = hidden ? 0 : 1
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
    init(from state: HeaderCore.ScrollState) {
        switch state {
        case .stretched:
            self = .stretched
        case .shrinking(let isContentViewOverlappingSafeArea):
            self = .shrinking(isContentViewOverlappingSafeArea: isContentViewOverlappingSafeArea)
        case .pinned:
            self = .pinned
        }
    }
}
