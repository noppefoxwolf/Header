internal import HeaderCore
public import UIKit

/// Receives scroll state updates from a ``HeaderViewController``.
@MainActor
public protocol HeaderViewControllerDelegate: AnyObject {
    /// Called when the header's scroll state changes.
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

        /// Whether the header content currently overlaps the top safe area (`.shrinking(true)` or `.pinned`).
        public var isContentViewOverlappingSafeArea: Bool {
            switch self {
            case .shrinking(true), .pinned:
                return true
            case .stretched, .shrinking(false):
                return false
            }
        }
    }

    /// Configures the background view rendered behind the top safe-area region when scrolled.
    @MainActor
    public enum TopBarBackground: Equatable {
        /// Uses the built-in blur background view sized to the top safe area.
        case automatic
        /// Disables the top bar background view.
        case none
        /// Uses a caller-provided view wrapped in a visibility container so its own alpha and height constraints are preserved.
        case custom(UIView)

        nonisolated public static func == (lhs: TopBarBackground, rhs: TopBarBackground) -> Bool {
            switch (lhs, rhs) {
            case (.automatic, .automatic), (.none, .none):
                return true
            case (.custom(let lhsView), .custom(let rhsView)):
                return lhsView === rhsView
            default:
                return false
            }
        }
    }

    private enum ScrollSource {
        case unattached
        case fallback(allowsInitialExternalAttachment: Bool)
        case external(UIScrollView)

        var isFallback: Bool {
            if case .fallback = self { return true }
            return false
        }

        var externalScrollView: UIScrollView? {
            if case .external(let scrollView) = self { return scrollView }
            return nil
        }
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

    public override var childForScreenEdgesDeferringSystemGestures: UIViewController? {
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
    /// The embedded content view controller displayed beneath the header.
    public let rootViewController: UIViewController

    private struct WeakViewController {
        weak var value: UIViewController?
    }

    private var topBarBackgroundContainerView: UIView?
    private var topBarBackgroundHeightConstraint: NSLayoutConstraint?
    private var scrollSource: ScrollSource = .unattached
    private weak var activeNonScrollableViewController: UIViewController?
    private var pendingNonScrollableViewControllers: [WeakViewController] = []
    private var injectedNonScrollableTopInsets: [ObjectIdentifier: (vc: WeakViewController, appliedTop: CGFloat)] = [:]

    /// Creates a header container wrapping `rootViewController`.
    public init(rootViewController: UIViewController) {
        self.rootViewController = rootViewController
        super.init(nibName: nil, bundle: nil)
        headerView.delegate = self
    }

    @available(*, unavailable)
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

    private let fallbackScrollCoordinator = FallbackScrollCoordinator()
    private let scrollViewPanGestureRelay = ScrollViewPanGestureRelay()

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
        },
        fallbackTransformY: { [weak self] in
            guard let self, self.scrollSource.isFallback, self.isViewLoaded else { return 0 }
            return self.rootViewController.view.transform.ty
        }
    )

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
                  self.scrollSource.isFallback,
                  self.activeNonScrollableViewController == nil || self.activeNonScrollableViewController === self.rootViewController else {
                return nil
            }
            let metrics = self.nonScrollableLayoutMetrics()
            return max(0, self.minimumHeaderHeight) + metrics.safeAreaExtraTop
        }
    )
    private lazy var activeScrollViewCoordinator = ActiveScrollViewCoordinator(
        onContentOffsetChange: { [weak self] scrollView in
            guard let self,
                  !(scrollView === self.fallbackScrollCoordinator.scrollView && self.fallbackScrollCoordinator.isUpdatingMetrics) else {
                return
            }
            self.applyHeaderLayout(for: scrollView)
        },
        onDidActivateScrollView: { [weak self] scrollView in
            guard let self else { return }
            self.fallbackScrollCoordinator.setActive(scrollView === self.fallbackScrollCoordinator.scrollView)
            self.scrollViewPanGestureRelay.updatePanGestureProxy(for: scrollView, in: self.view)
        }
    )

    // MARK: - Lifecycle
    public override func viewDidLoad() {
        super.viewDidLoad()

        fallbackScrollCoordinator.install(in: view)
        embedViewController()
        setupHeaderView()
        installTopBarBackgroundView()

        additionalSafeAreaInsetsCoordinator.refresh()
    }

    public override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        scrollViewPanGestureRelay.cleanupOrphanedPanGestureIfNeeded()
        attachInitialScrollViewIfNeeded()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attachInitialScrollViewIfNeeded()
        refreshHeaderLayout()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scrollViewPanGestureRelay.cleanupOrphanedPanGestureIfNeeded()
        attachInitialScrollViewIfNeeded()
        updateLayoutAttributesSafeAreaInsets()
        refreshHeaderLayout()
        if let topBarBackgroundContainerView,
           view.subviews.last !== topBarBackgroundContainerView {
            view.bringSubviewToFront(topBarBackgroundContainerView)
        }
    }

    private func attachInitialScrollViewIfNeeded() {
        switch scrollSource {
        case .unattached:
            if let scrollView = rootViewController.contentScrollView(for: .top) {
                didFinishTransition(to: scrollView)
            } else {
                activateFallbackScrollView(allowsInitialExternalAttachment: true, offsetBehavior: .reset)
            }
        case .fallback(let allowsInitialExternalAttachment) where allowsInitialExternalAttachment:
            if let scrollView = rootViewController.contentScrollView(for: .top) {
                didFinishTransition(to: scrollView)
            }
        case .fallback, .external:
            break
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
        let previousPadding = layoutAttributes.safeAreaPadding
        layoutAttributes.setSafeAreaInsets(
            top: topInset,
            leading: isRTL ? horizontalInsets.right : horizontalInsets.left,
            bottom: bottomInset,
            trailing: isRTL ? horizontalInsets.left : horizontalInsets.right
        )
        if layoutAttributes.safeAreaPadding != previousPadding {
            headerView.invalidateLayoutMetrics()
        }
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
        if let viewController, hostedHeaderControllers[slot] === viewController {
            assignView(viewController.view)
            return
        }
        detachHeaderHostingController(for: slot)
        guard let viewController else {
            assignView(nil)
            return
        }
        if let existingSlot = hostedHeaderControllers.first(where: { $0.value === viewController })?.key {
            detachHeaderHostingController(for: existingSlot)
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
        var observedScrollViews = pendingScrollViews
        if let externalScrollView = scrollSource.externalScrollView {
            observedScrollViews.append(externalScrollView)
        }
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews(observedScrollViews)
        pendingScrollOffsetSynchronizer.startObservingPendingScrollOffsets(pendingScrollViews)
        pendingScrollOffsetSynchronizer.synchronizePendingScrollOffsets(pendingScrollViews)
    }

    /// Begins synchronizing scroll offsets for a single incoming page.
    public func willTransition(to pendingScrollView: UIScrollView) {
        willTransition(to: [pendingScrollView])
    }

    /// Begins synchronizing scroll offsets for incoming page view controllers by loading their views and resolving `contentScrollView(for: .top)`.
    public func willTransition(to pendingViewControllers: [UIViewController]) {
        var scrollViews: [UIScrollView] = []
        var nonScrollable: [WeakViewController] = []
        for viewController in pendingViewControllers {
            viewController.loadViewIfNeeded()
            if let scrollView = viewController.contentScrollView(for: .top) {
                scrollViews.append(scrollView)
            } else {
                nonScrollable.append(WeakViewController(value: viewController))
            }
        }
        pendingNonScrollableViewControllers = nonScrollable
        willTransition(to: scrollViews)
        updateNonScrollableContentTransform()
    }

    /// Completes a page transition and activates `scrollView`, or switches to fallback header scrolling while preserving the current header position when `nil` (for non-scrollable pages).
    public func didFinishTransition(to scrollView: UIScrollView?) {
        didFinishTransition(to: scrollView, nonScrollableViewController: nil)
    }

    private func didFinishTransition(to scrollView: UIScrollView?, nonScrollableViewController: UIViewController?) {
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        pendingNonScrollableViewControllers.removeAll(keepingCapacity: true)
        guard let scrollView else {
            activeNonScrollableViewController = nonScrollableViewController
            let offsetBehavior: FallbackScrollCoordinator.OffsetBehavior = activeScrollView.map { .match($0) } ?? .reset
            activateFallbackScrollView(allowsInitialExternalAttachment: false, offsetBehavior: offsetBehavior)
            return
        }
        activeNonScrollableViewController = nil
        let wasFallback = scrollSource.isFallback
        let isInitialAttachmentFromFallback: Bool
        if case .fallback(let allowsInitial) = scrollSource {
            isInitialAttachmentFromFallback = allowsInitial
        } else {
            isInitialAttachmentFromFallback = false
        }
        let fallbackScrollView = fallbackScrollCoordinator.scrollView
        let fallbackWasAtTop = abs(fallbackScrollView.contentOffset.y + fallbackScrollView.contentInset.top) <= 1.0
        let fallbackSync: PendingOffsetSync? = (wasFallback && !(isInitialAttachmentFromFallback && fallbackWasAtTop))
            ? PendingOffsetSync(
                currentOffsetY: Double(fallbackScrollView.contentOffset.y),
                minimumHeaderHeight: Double(minimumHeaderHeight),
                safeAreaTop: Double(view.safeAreaInsets.top)
            )
            : nil
        scrollSource = .external(scrollView)
        updateNonScrollableContentTransform()
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([scrollView])
        if wasFallback, scrollView.window != nil {
            rootViewController.view.layoutIfNeeded()
        }
        if let fallbackSync,
           let targetOffsetY = fallbackSync.targetOffsetY(forPendingOffsetY: Double(scrollView.contentOffset.y)),
           targetOffsetY.isFinite,
           scrollView.contentOffset.x.isFinite,
           abs(scrollView.contentOffset.y - CGFloat(targetOffsetY)) > 0.5 {
            scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: CGFloat(targetOffsetY))
        }
        activeScrollViewCoordinator.startObserving(scrollView)
        applyHeaderLayout(for: scrollView)
    }

    /// Completes a page transition and activates `viewController`'s `contentScrollView(for: .top)` (or fallback header scrolling when none is provided).
    public func didFinishTransition(to viewController: UIViewController) {
        viewController.loadViewIfNeeded()
        let scrollView = viewController.contentScrollView(for: .top)
        didFinishTransition(to: scrollView, nonScrollableViewController: scrollView == nil ? viewController : nil)
    }

    /// Cancels an in-flight page transition and restores observation to the previously active scroll view.
    public func didCancelTransition() {
        pendingScrollOffsetSynchronizer.stopObservingPendingScrollOffsets()
        pendingNonScrollableViewControllers.removeAll(keepingCapacity: true)
        updateNonScrollableContentTransform()
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews(
            scrollSource.externalScrollView.map { [$0] } ?? []
        )
    }

    private func activateFallbackScrollView(
        allowsInitialExternalAttachment: Bool,
        offsetBehavior: FallbackScrollCoordinator.OffsetBehavior
    ) {
        guard isViewLoaded else { return }
        scrollSource = .fallback(allowsInitialExternalAttachment: allowsInitialExternalAttachment)
        updateFallbackScrollMetrics(offsetBehavior: offsetBehavior)
        activeScrollViewCoordinator.startObserving(fallbackScrollCoordinator.scrollView)
        applyHeaderLayout(for: fallbackScrollCoordinator.scrollView)
        additionalSafeAreaInsetsCoordinator.updateObservedScrollViews([])
    }

    private func updateFallbackScrollMetrics(offsetBehavior: FallbackScrollCoordinator.OffsetBehavior) {
        fallbackScrollCoordinator.updateMetrics(
            viewportSize: view.bounds.size,
            inset: topInset,
            minimumHeaderHeight: minimumHeaderHeight,
            headerHeight: headerViewHeight,
            safeAreaTop: view.safeAreaInsets.top,
            offsetBehavior: offsetBehavior
        )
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
        additionalSafeAreaInsetsCoordinator.refresh()
        if scrollSource.isFallback {
            updateFallbackScrollMetrics(offsetBehavior: .preserveCurrent)
        }
        if let activeScrollView {
            applyHeaderLayout(for: activeScrollView)
        } else {
            applyInitialHeaderLayout()
        }
    }

    private func applyInitialHeaderLayout() {
        guard isViewLoaded else { return }
        headerView.isStretched = false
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
        headerView.isStretched = (state == .stretched)
        updateNonScrollableContentTransform()
        scrollState = ScrollState(from: state)
    }

    private func nonScrollableLayoutMetrics() -> (safeAreaExtraTop: CGFloat, overflowTranslationY: CGFloat) {
        let safeAreaTop = view.safeAreaInsets.top
        let safeAreaBottom = view.safeAreaInsets.bottom
        let desiredExtraTop = max(0, headerBottomConstraint.constant - safeAreaTop - minimumHeaderHeight)
        let maxUsableTop = max(0, view.bounds.height - safeAreaTop - safeAreaBottom - minimumHeaderHeight)
        let safeAreaExtraTop = min(desiredExtraTop, maxUsableTop)
        let overflowTranslationY = max(0, desiredExtraTop - safeAreaExtraTop)
        return (safeAreaExtraTop, overflowTranslationY)
    }

    private func updateNonScrollableContentTransform() {
        guard isViewLoaded else { return }
        let metrics = nonScrollableLayoutMetrics()

        var targetChildVCs: [ObjectIdentifier: UIViewController] = [:]
        for weakVC in pendingNonScrollableViewControllers {
            if let vc = weakVC.value, vc !== rootViewController {
                targetChildVCs[ObjectIdentifier(vc)] = vc
            }
        }
        if scrollSource.isFallback,
           let activeVC = activeNonScrollableViewController,
           activeVC !== rootViewController {
            targetChildVCs[ObjectIdentifier(activeVC)] = activeVC
        }

        for id in Array(injectedNonScrollableTopInsets.keys) where targetChildVCs[id] == nil {
            if let entry = injectedNonScrollableTopInsets.removeValue(forKey: id),
               let vc = entry.vc.value,
               entry.appliedTop > 0 {
                var insets = vc.additionalSafeAreaInsets
                insets.top = max(0, insets.top - entry.appliedTop)
                vc.additionalSafeAreaInsets = insets
            }
        }

        for (id, vc) in targetChildVCs {
            let currentApplied = injectedNonScrollableTopInsets[id]?.appliedTop ?? 0
            let delta = metrics.safeAreaExtraTop - currentApplied
            if abs(delta) > 0.5 {
                var insets = vc.additionalSafeAreaInsets
                insets.top = max(0, insets.top + delta)
                vc.additionalSafeAreaInsets = insets
                injectedNonScrollableTopInsets[id] = (WeakViewController(value: vc), metrics.safeAreaExtraTop)
            }
        }

        if scrollSource.isFallback,
           activeNonScrollableViewController == nil || activeNonScrollableViewController === rootViewController {
            additionalSafeAreaInsetsCoordinator.refresh()
        }

        let targetTranslationY: CGFloat = scrollSource.isFallback ? metrics.overflowTranslationY : 0
        if abs(rootViewController.view.transform.ty - targetTranslationY) > 0.5 ||
           (targetTranslationY == 0 && !rootViewController.view.transform.isIdentity) {
            rootViewController.view.transform = targetTranslationY == 0
                ? .identity
                : CGAffineTransform(translationX: 0, y: targetTranslationY)
        }
    }

    private func shouldShowTopBarBackground(for state: ScrollState) -> Bool {
        state.isContentViewOverlappingSafeArea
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
