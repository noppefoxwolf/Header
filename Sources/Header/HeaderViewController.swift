internal import HeaderCore
public import UIKit

/// Receives scroll state updates from a ``HeaderViewController``.
@MainActor
public protocol HeaderViewControllerDelegate: AnyObject {
    func headerViewController(_ headerViewController: HeaderViewController, scrollStateDidChange state: HeaderViewController.ScrollState)
}

/// A container view controller that coordinates a stretchable ``HeaderView`` with a scrollable child view controller.
public final class HeaderViewController: UIViewController {
    /// The current scroll state of the header.
    public enum ScrollState: Equatable, Hashable, Sendable {
        /// The header is stretched beyond its resting height while pulling down.
        case stretched
        /// The header is between its resting height and its pinned height.
        case shrinking(isContentViewOverlappingSafeArea: Bool)
        /// The header is fully collapsed to its minimum height.
        case pinned
    }

    /// Configures the background view rendered behind the top safe-area region when scrolled.
    public enum TopBarBackground {
        /// Uses the built-in blur background view sized to the top safe area.
        case automatic
        /// Disables the top bar background view.
        case none
        /// Uses a caller-provided view wrapped in a visibility container so its own alpha and height constraints are preserved.
        case custom(UIView)
    }

    let layoutAttributes = LayoutAttributes()
    var hostedHeaderControllers: [HeaderSlot: UIViewController] = [:]

    /// The current scroll state of the header.
    public private(set) var scrollState: ScrollState = .shrinking(
        isContentViewOverlappingSafeArea: false
    ) {
        didSet {
            if oldValue != scrollState {
                onScrollStateChanged()
            }
        }
    }

    /// Controls the top bar background appearance when header content overlaps the top safe area.
    public var topBarBackground: TopBarBackground = .automatic {
        didSet {
            if isViewLoaded {
                installTopBarBackgroundView()
            }
        }
    }

    // MARK: - UI Elements
    /// The stretchable header view managed by this container.
    public let headerView = HeaderView()

    /// The delegate notified when ``scrollState`` changes.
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

    private var isUsingFallbackScrollView: Bool {
        activeScrollView === fallbackScrollView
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
    /// The embedded content view controller displayed beneath the header.
    public let rootViewController: UIViewController

    private let fallbackScrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.backgroundColor = .clear
        scrollView.isUserInteractionEnabled = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.alwaysBounceHorizontal = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.scrollsToTop = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        return scrollView
    }()

    private var topBarBackgroundContainerView: UIView?
    private var topBarBackgroundHeightConstraint: NSLayoutConstraint?
    private var hasAttachedExternalScrollView = false
    private var hasPendingExternalScrollViews = false
    private var isUpdatingFallbackMetrics = false

    /// Creates a header container wrapping `rootViewController`.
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
        },
        topInsetOverride: { [weak self] in
            guard let self,
                  self.isUsingFallbackScrollView,
                  !self.hasPendingExternalScrollViews else {
                return nil
            }
            return CGFloat(
                FallbackScrollMetrics.nonScrollableTopAdditionalSafeAreaInset(
                    headerBottomConstant: Double(self.headerBottomConstraint.constant),
                    safeAreaTop: Double(self.view.safeAreaInsets.top)
                )
            )
        }
    )
    private lazy var activeScrollViewCoordinator = ActiveScrollViewCoordinator(
        onContentOffsetChange: { [weak self] scrollView in
            guard let self, !(scrollView === self.fallbackScrollView && self.isUpdatingFallbackMetrics) else {
                return
            }
            self.applyHeaderLayout(for: scrollView)
        },
        onDidActivateScrollView: { [weak self] scrollView in
            guard let self else { return }
            self.fallbackScrollView.scrollsToTop = (scrollView === self.fallbackScrollView)
            scrollViewPanGestureRelay.updatePanGestureProxy(for: scrollView, in: view)
        }
    )

    // MARK: - Lifecycle
    public override func viewDidLoad() {
        super.viewDidLoad()

        setupFallbackScrollView()
        embedViewController()
        setupHeaderView()
        installTopBarBackgroundView()

        additionalSafeAreaInsetsCoordinator.refresh()
    }

    public override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        attachInitialScrollViewIfNeeded()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attachInitialScrollViewIfNeeded()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        attachInitialScrollViewIfNeeded()
        updateLayoutAttributesSafeAreaInsets()
        refreshHeaderLayout()
        if let topBarBackgroundContainerView,
           view.subviews.last !== topBarBackgroundContainerView {
            view.bringSubviewToFront(topBarBackgroundContainerView)
        }
    }

    private func attachInitialScrollViewIfNeeded() {
        guard !hasAttachedExternalScrollView,
              activeScrollView == nil || isUsingFallbackScrollView else {
            return
        }
        if let scrollView = rootViewController.contentScrollView(for: .top) {
            hasAttachedExternalScrollView = true
            didFinishTransition(to: scrollView)
        } else if activeScrollView == nil {
            activateFallbackScrollView(resetOffset: true)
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

    // MARK: - Header Child View Controllers
    /// Embeds a child view controller in the banner slot, or clears the slot when `nil`.
    public func setHeaderBanner(_ viewController: UIViewController?) {
        replaceHeaderChildViewController(viewController, slot: .banner) { [weak self] view in
            self?.headerView.bannerView = view
        }
    }

    /// Embeds a child view controller in the content slot, or clears the slot when `nil`.
    public func setHeaderContent(_ viewController: UIViewController?) {
        replaceHeaderChildViewController(viewController, slot: .content) { [weak self] view in
            self?.headerView.contentView = view
        }
    }

    /// Embeds a child view controller in the palette slot, or clears the slot when `nil`.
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
    /// Begins synchronizing scroll offsets for incoming pages during an interactive or animated transition.
    public func willTransition(to pendingScrollViews: [UIScrollView]) {
        hasPendingExternalScrollViews = !pendingScrollViews.isEmpty
        var observedScrollViews = pendingScrollViews
        if let activeScrollView, !isUsingFallbackScrollView {
            observedScrollViews.append(activeScrollView)
        }
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews(observedScrollViews)
        pendingScrollOffsetSynchronizer.startObservingPendingScrollOffsets(pendingScrollViews)
        pendingScrollOffsetSynchronizer.synchronizePendingScrollOffsets(pendingScrollViews)
    }

    /// Begins synchronizing scroll offsets for a single incoming page.
    public func willTransition(to pendingScrollView: UIScrollView) {
        willTransition(to: [pendingScrollView])
    }

    /// Completes a page transition and activates `scrollView`, or activates fallback header scrolling when `nil` (for non-scrollable pages).
    public func didFinishTransition(to scrollView: UIScrollView?) {
        hasPendingExternalScrollViews = false
        guard let scrollView else {
            hasAttachedExternalScrollView = true
            clearActiveScrollView()
            return
        }
        hasAttachedExternalScrollView = true
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        activeScrollViewCoordinator.startObserving(scrollView)
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([scrollView])
        applyHeaderLayout(for: scrollView)
    }

    /// Cancels an in-flight page transition and restores observation to the previously active scroll view.
    public func didCancelTransition() {
        hasPendingExternalScrollViews = false
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        if let activeScrollView, !isUsingFallbackScrollView {
            additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([activeScrollView])
        } else {
            additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
        }
    }

    private func clearActiveScrollView() {
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        activateFallbackScrollView(resetOffset: true)
    }

    private func activateFallbackScrollView(resetOffset: Bool) {
        guard isViewLoaded else { return }
        updateFallbackScrollViewMetrics(resetOffset: resetOffset)
        activeScrollViewCoordinator.startObserving(fallbackScrollView)
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
        applyHeaderLayout(for: fallbackScrollView)
    }

    private func updateFallbackScrollViewMetrics(resetOffset: Bool) {
        let metrics = FallbackScrollMetrics.calculate(
            viewportHeight: Double(view.bounds.height),
            inset: Double(topInset),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            headerHeight: Double(headerViewHeight),
            safeAreaTop: Double(view.safeAreaInsets.top)
        )
        let targetInsetTop = CGFloat(metrics.contentInsetTop)
        let targetContentSize = CGSize(
            width: view.bounds.width,
            height: CGFloat(metrics.contentHeight)
        )
        let insetChanged = abs(fallbackScrollView.contentInset.top - targetInsetTop) > 0.5
        let sizeChanged = abs(fallbackScrollView.contentSize.width - targetContentSize.width) > 0.5
            || abs(fallbackScrollView.contentSize.height - targetContentSize.height) > 0.5
        guard resetOffset || insetChanged || sizeChanged else { return }

        let previousInsetTop = Double(fallbackScrollView.contentInset.top)
        let previousOffsetY = Double(fallbackScrollView.contentOffset.y)
        let targetOffsetY: CGFloat
        if resetOffset {
            targetOffsetY = -targetInsetTop
        } else {
            targetOffsetY = CGFloat(
                metrics.preservedOffsetY(
                    previousOffsetY: previousOffsetY,
                    previousInsetTop: previousInsetTop,
                    isUserInteracting: fallbackScrollView.isDragging || fallbackScrollView.isDecelerating
                )
            )
        }

        isUpdatingFallbackMetrics = true
        defer { isUpdatingFallbackMetrics = false }

        if insetChanged {
            fallbackScrollView.contentInset = UIEdgeInsets(top: targetInsetTop, left: 0, bottom: 0, right: 0)
        }
        if sizeChanged {
            fallbackScrollView.contentSize = targetContentSize
        }
        if abs(fallbackScrollView.contentOffset.y - targetOffsetY) > 0.5 {
            fallbackScrollView.contentOffset = CGPoint(x: 0, y: targetOffsetY)
        }
    }

    // MARK: - Setup
    private func setupFallbackScrollView() {
        view.addSubview(fallbackScrollView)
        NSLayoutConstraint.activate([
            fallbackScrollView.topAnchor.constraint(equalTo: view.topAnchor),
            view.bottomAnchor.constraint(equalTo: fallbackScrollView.bottomAnchor),
            fallbackScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: fallbackScrollView.trailingAnchor),
        ])
    }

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
        topBarBackgroundContainerView?.subviews.forEach { $0.removeFromSuperview() }
        topBarBackgroundContainerView?.removeFromSuperview()
        topBarBackgroundContainerView = nil
        topBarBackgroundHeightConstraint = nil

        let backgroundView: UIView?
        let heightPriority: UILayoutPriority
        switch topBarBackground {
        case .automatic:
            backgroundView = ToolbarBackgroundView()
            heightPriority = .required
        case .none:
            backgroundView = nil
            heightPriority = .required
        case .custom(let customView):
            backgroundView = customView
            heightPriority = .defaultLow
        }

        guard let backgroundView else { return }
        let containerView = UIView()
        containerView.backgroundColor = .clear
        containerView.isUserInteractionEnabled = false
        containerView.translatesAutoresizingMaskIntoConstraints = false

        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(backgroundView)

        let heightConstraint = containerView.heightAnchor.constraint(equalToConstant: view.safeAreaInsets.top)
        heightConstraint.priority = heightPriority

        view.addSubview(containerView)
        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: view.topAnchor),
            containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            heightConstraint,
            backgroundView.topAnchor.constraint(equalTo: containerView.topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])
        topBarBackgroundContainerView = containerView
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
        if isUsingFallbackScrollView {
            updateFallbackScrollViewMetrics(resetOffset: false)
        }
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
        if scrollView === fallbackScrollView {
            additionalSafeAreaInsetsCoordinator.refresh()
        }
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
        guard let topBarBackgroundContainerView else { return }
        func action() {
            topBarBackgroundContainerView.alpha = hidden ? 0 : 1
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
