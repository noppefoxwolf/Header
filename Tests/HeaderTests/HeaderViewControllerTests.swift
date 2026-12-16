import SwiftUI
import Testing
import UIKit
@testable import Header

@MainActor
private final class ScrollStateRecorder: HeaderViewControllerDelegate {
    var states: [HeaderViewController.ScrollState] = []

    func headerViewController(
        _ headerViewController: HeaderViewController,
        scrollStateDidChange state: HeaderViewController.ScrollState
    ) {
        states.append(state)
    }
}

@MainActor
private final class ScrollRootViewController: UIViewController {
    let scrollView = UIScrollView()

    override func viewDidLoad() {
        super.viewDidLoad()
        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.contentSize = CGSize(width: 390, height: 2000)
        view.addSubview(scrollView)
        setContentScrollView(scrollView, for: .top)
    }
}

@Suite
@MainActor
struct HeaderViewControllerTests {

    @Test
    func additionalSafeAreaInsetsTopClampsToMinimumHeaderHeight() {
        let rootVC = UIViewController()
        let coordinator = AdditionalSafeAreaInsetsCoordinator(
            rootViewController: rootVC,
            inset: { -59 },
            headerViewHeight: { 44 },
            minimumHeaderHeight: { 44 },
            availableHeight: { 600 }
        )

        coordinator.refresh()
        #expect(rootVC.additionalSafeAreaInsets.top == 44)

        let emptyRootVC = UIViewController()
        let emptyCoordinator = AdditionalSafeAreaInsetsCoordinator(
            rootViewController: emptyRootVC,
            inset: { -59 },
            headerViewHeight: { 0 },
            minimumHeaderHeight: { 0 },
            availableHeight: { 600 }
        )

        emptyCoordinator.refresh()
        #expect(emptyRootVC.additionalSafeAreaInsets.top == 0)
    }

    @Test
    func shortContentBottomCompensationAppliesPerScrollViewWithoutMutatingRootSafeArea() {
        let rootVC = UIViewController()
        let shortScrollView = UIScrollView()
        shortScrollView.contentInset.bottom = 20
        shortScrollView.contentSize = CGSize(width: 390, height: 200)

        let tallScrollView = UIScrollView()
        tallScrollView.contentSize = CGSize(width: 390, height: 800)

        let coordinator = AdditionalSafeAreaInsetsCoordinator(
            rootViewController: rootVC,
            inset: { 0 },
            headerViewHeight: { 100 },
            minimumHeaderHeight: { 44 },
            availableHeight: { 600 }
        )

        coordinator.updateObservedScrollViews([shortScrollView, tallScrollView])
        #expect(rootVC.additionalSafeAreaInsets.bottom == 0)
        #expect(shortScrollView.contentInset.bottom == 420)
        #expect(tallScrollView.contentInset.bottom == 0)

        shortScrollView.contentSize = CGSize(width: 390, height: 800)
        #expect(shortScrollView.contentInset.bottom == 20)

        shortScrollView.contentSize = CGSize(width: 390, height: 200)
        #expect(shortScrollView.contentInset.bottom == 420)

        coordinator.updateObservedScrollViews([tallScrollView])
        #expect(shortScrollView.contentInset.bottom == 20)
        #expect(rootVC.additionalSafeAreaInsets.bottom == 0)
    }

    @Test
    func scrollViewPanGestureRelayRestoresPreviousScrollView() {
        let container = UIView()
        let scrollView1 = UIScrollView()
        let scrollView2 = UIScrollView()
        let relay = ScrollViewPanGestureRelay()

        relay.updatePanGestureProxy(for: scrollView1, in: container)
        #expect(scrollView1.panGestureRecognizer.view === container)

        relay.updatePanGestureProxy(for: scrollView2, in: container)
        #expect(scrollView1.panGestureRecognizer.view === scrollView1)
        #expect(scrollView2.panGestureRecognizer.view === container)

        relay.restorePanGestureProxy()
        #expect(scrollView2.panGestureRecognizer.view === scrollView2)
    }

    @Test
    func extendedContentViewHitAreaReturnsActualDescendantControlAndRespectsClipsToBounds() {
        let headerView = HeaderView(frame: CGRect(x: 0, y: 0, width: 390, height: 200))
        let bannerView = UIView()
        let contentView = UIView()
        contentView.clipsToBounds = false

        bannerView.heightAnchor.constraint(equalToConstant: 100).isActive = true
        contentView.heightAnchor.constraint(equalToConstant: 100).isActive = true

        let avatarButton = UIButton(frame: CGRect(x: 16, y: -30, width: 60, height: 60))
        contentView.addSubview(avatarButton)

        headerView.bannerView = bannerView
        headerView.contentView = contentView
        headerView.setNeedsLayout()
        headerView.layoutIfNeeded()

        let pointInOverlappingButton = CGPoint(x: 40, y: 80)

        headerView.extendsContentViewHitArea = false
        #expect(headerView.hitTest(pointInOverlappingButton, with: nil) === bannerView)

        headerView.extendsContentViewHitArea = true
        #expect(headerView.hitTest(pointInOverlappingButton, with: nil) === avatarButton)

        contentView.clipsToBounds = true
        #expect(headerView.hitTest(pointInOverlappingButton, with: nil) === bannerView)
    }

    @Test
    func headerViewSlotsCanBeClearedWithNil() {
        let headerView = HeaderView()
        #expect(headerView.bannerView == nil)
        #expect(headerView.contentView == nil)
        #expect(headerView.paletteView == nil)

        let banner = UIView()
        headerView.bannerView = banner
        #expect(headerView.bannerView === banner)

        headerView.bannerView = nil
        #expect(headerView.bannerView == nil)
    }

    @Test
    func replacingSwiftUIHeaderAndChildVCsDetachesPreviousControllers() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        headerVC.loadViewIfNeeded()

        #expect(headerVC.children.count == 1)

        headerVC.setHeaderBannerView(Text("First"))
        #expect(headerVC.children.count == 2)

        headerVC.setHeaderBannerView(Text("Second"))
        #expect(headerVC.children.count == 2)

        headerVC.setHeaderBanner(nil)
        #expect(headerVC.children.count == 1)
        #expect(headerVC.headerView.bannerView == nil)

        let customChildVC = UIViewController()
        headerVC.setHeaderPalette(customChildVC)
        #expect(headerVC.children.count == 2)
        headerVC.headerView.paletteView = nil
        #expect(headerVC.children.count == 1)
    }

    @Test
    func replacingSwiftUIHeaderBeforeViewDidLoadDetachesPreviousHostingController() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        headerVC.setHeaderBannerView(Text("Initial"))
        #expect(headerVC.children.count == 1)

        headerVC.headerView.bannerView = UIView()
        #expect(headerVC.children.isEmpty)

        headerVC.setHeaderBannerView(Text("Second"))
        #expect(headerVC.children.count == 1)
        headerVC.setHeaderBannerView(nil)
        #expect(headerVC.children.isEmpty)
        #expect(headerVC.headerView.bannerView == nil)
    }

    @Test
    func didFinishTransitionWithNilRestoresPanGestureAndPreservesScrollState() {
        let rootVC = ScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        let recorder = ScrollStateRecorder()
        headerVC.delegate = recorder

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 120).isActive = true
        headerVC.headerView.bannerView = bannerView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.view.layoutIfNeeded()

        headerVC.didFinishTransition(to: rootVC.scrollView)
        #expect(rootVC.scrollView.panGestureRecognizer.view === headerVC.view)

        rootVC.scrollView.contentOffset = CGPoint(x: 0, y: 400)
        #expect(headerVC.scrollState == .pinned)

        headerVC.didFinishTransition(to: nil)
        #expect(rootVC.scrollView.panGestureRecognizer.view === rootVC.scrollView)
        #expect(headerVC.scrollState == .pinned)
        #expect(recorder.states.last == .pinned)

        let fallbackScrollView = headerVC.view.subviews.compactMap { $0 as? UIScrollView }.first
        #expect(fallbackScrollView?.panGestureRecognizer.view === headerVC.view)
        fallbackScrollView?.contentOffset = CGPoint(x: 0, y: -120)
        #expect(headerVC.scrollState == .shrinking(isContentViewOverlappingSafeArea: false))
    }

    @Test
    func topBarBackgroundSupportsNoneAndCustomViewsWithoutOverwritingAlpha() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        headerVC.topBarBackground = .none
        headerVC.loadViewIfNeeded()

        let customBar = UIView()
        customBar.alpha = 0.6
        headerVC.topBarBackground = .custom(customBar)
        #expect(customBar.isDescendant(of: headerVC.view))
        #expect(customBar.alpha == 0.6)

        headerVC.topBarBackground = .none
        #expect(customBar.superview == nil)
    }

    @Test
    func pendingScrollOffsetSynchronizerMatchesStretchedAndClampsPinned() {
        let activeScrollView = UIScrollView()
        let pendingScrollView = UIScrollView()

        let synchronizer = PendingScrollOffsetSynchronizer(
            activeScrollView: { activeScrollView },
            minimumHeaderHeight: { 44 },
            safeAreaTop: { 50 }
        )

        activeScrollView.contentOffset = CGPoint(x: 0, y: -200)
        pendingScrollView.contentOffset = CGPoint(x: 0, y: 0)
        synchronizer.startObservingPendingScrollOffsets([pendingScrollView])
        synchronizer.synchronizePendingScrollOffsets([pendingScrollView])
        #expect(abs(pendingScrollView.contentOffset.y - (-200)) <= 0.5)

        activeScrollView.contentOffset = CGPoint(x: 0, y: 100)
        pendingScrollView.contentOffset = CGPoint(x: 0, y: -180)
        synchronizer.synchronizePendingScrollOffsets([pendingScrollView])
        #expect(abs(pendingScrollView.contentOffset.y - (-94)) <= 0.5)

        synchronizer.stopObservingPendingScrollOffsets()
    }

    @Test
    func headerViewControllerScrollUpdatesScrollStateAndNotifiesDelegate() {
        let rootVC = ScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        let recorder = ScrollStateRecorder()
        headerVC.delegate = recorder

        let bannerView = UIView()
        let contentView = UIView()
        let paletteView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 120).isActive = true
        contentView.heightAnchor.constraint(equalToConstant: 160).isActive = true
        paletteView.heightAnchor.constraint(equalToConstant: 44).isActive = true

        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        let topInset = rootVC.scrollView.adjustedContentInset.top

        rootVC.scrollView.contentOffset = CGPoint(x: 0, y: -topInset - 30)
        #expect(headerVC.scrollState == .stretched)

        rootVC.scrollView.contentOffset = CGPoint(x: 0, y: -topInset + 140)
        #expect(headerVC.scrollState == .shrinking(isContentViewOverlappingSafeArea: true))

        rootVC.scrollView.contentOffset = CGPoint(x: 0, y: -topInset + 400)
        #expect(headerVC.scrollState == .pinned)
        #expect(recorder.states.contains(.stretched))
        #expect(recorder.states.contains(.pinned))
    }

    @Test
    func headerViewControllerPropertyTraversesParentChain() {
        let leafVC = UIViewController()
        let containerVC = UIViewController()
        containerVC.addChild(leafVC)
        leafVC.didMove(toParent: containerVC)

        let headerVC = HeaderViewController(rootViewController: containerVC)
        headerVC.loadViewIfNeeded()

        #expect(containerVC.headerViewController === headerVC)
        #expect(leafVC.headerViewController === headerVC)
    }

    @Test
    func headerViewControllerDeallocatesSafelyWithoutPendingSynchronizerAccess() {
        weak var weakHeaderVC: HeaderViewController?
        do {
            let rootVC = UIViewController()
            let headerVC = HeaderViewController(rootViewController: rootVC)
            weakHeaderVC = headerVC
            headerVC.loadViewIfNeeded()
        }
        #expect(weakHeaderVC == nil)
    }

    @Test
    func headerViewControllerAttachesScrollViewRegisteredDuringChildLayout() {
        @MainActor
        final class DeferredScrollRootViewController: UIViewController {
            let scrollView = UIScrollView()

            override func viewDidLayoutSubviews() {
                super.viewDidLayoutSubviews()
                if contentScrollView(for: .top) == nil {
                    setContentScrollView(scrollView, for: .top)
                }
            }
        }

        let rootVC = DeferredScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        headerVC.viewIsAppearing(false)
        #expect(rootVC.scrollView.panGestureRecognizer.view === rootVC.scrollView)

        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()
        headerVC.viewDidAppear(false)

        #expect(rootVC.scrollView.panGestureRecognizer.view === headerVC.view)
    }

    @Test
    func headerViewControllerScrollsTallHeaderForNonScrollableRootContent() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        let contentView = UIView()
        contentView.heightAnchor.constraint(equalToConstant: 1000).isActive = true
        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 40).isActive = true

        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let fallbackScrollView = headerVC.view.subviews.compactMap { $0 as? UIScrollView }.first
        #expect(fallbackScrollView != nil)
        #expect(fallbackScrollView?.panGestureRecognizer.view === headerVC.view)
        #expect(headerVC.scrollState == .shrinking(isContentViewOverlappingSafeArea: false))

        // Non-scrollable root keeps a fixed top additionalSafeAreaInset (palette height) and translates below the tall header.
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 40) <= 1.0)
        #expect(abs(rootVC.view.transform.ty - 1200) <= 1.0)

        // Scrolling the fallback scroll view collapses the tall header to pinned and slides rootVC to identity without resizing its safe area.
        fallbackScrollView?.contentOffset = CGPoint(x: 0, y: -40)
        #expect(headerVC.scrollState == .pinned)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 40) <= 1.0)
        #expect(rootVC.view.transform.isIdentity)
    }

    @Test
    func headerViewControllerRestoresTransformAndInsetsWhenReturningFromNilToScrollView() {
        let rootVC = ScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 40).isActive = true
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        headerVC.didFinishTransition(to: nil)
        // Normal header (< viewport) keeps the same top additionalSafeAreaInset as scrollable tabs and stays at identity when expanded.
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 240) <= 1.0)
        #expect(rootVC.view.transform.isIdentity)

        let fallbackScrollView = headerVC.view.subviews.compactMap { $0 as? UIScrollView }.first
        fallbackScrollView?.contentOffset = CGPoint(x: 0, y: -40)
        #expect(abs(rootVC.view.transform.ty - (-200)) <= 1.0)

        headerVC.didFinishTransition(to: rootVC.scrollView)
        #expect(rootVC.view.transform.isIdentity)
        #expect(rootVC.scrollView.panGestureRecognizer.view === headerVC.view)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 240) <= 1.0)
    }

    @Test
    func pendingScrollOffsetSynchronizerClampsAfterLayoutResetFromZero() {
        let activeScrollView = UIScrollView()
        let pendingScrollView = UIScrollView()

        let synchronizer = PendingScrollOffsetSynchronizer(
            activeScrollView: { activeScrollView },
            minimumHeaderHeight: { 44 },
            safeAreaTop: { 50 }
        )

        // Active is pinned (100 >= -94); pending starts at 0 (no initial clamp needed).
        activeScrollView.contentOffset = CGPoint(x: 0, y: 100)
        pendingScrollView.contentOffset = CGPoint(x: 0, y: 0)
        synchronizer.startObservingPendingScrollOffsets([pendingScrollView])
        synchronizer.synchronizePendingScrollOffsets([pendingScrollView])
        #expect(abs(pendingScrollView.contentOffset.y - 0) <= 0.5)

        // UIKit layout subsequently resets pendingScrollView to -adjustedContentInset.top (-200) -> synchronizer must clamp to -94.
        pendingScrollView.contentOffset = CGPoint(x: 0, y: -200)
        #expect(abs(pendingScrollView.contentOffset.y - (-94)) <= 0.5)
    }

    @Test
    func headerViewHitTestRespectsPalettePriorityAndClipsToBounds() {
        let headerView = HeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: 220))
        headerView.extendsContentViewHitArea = true

        let contentView = UIView()
        contentView.clipsToBounds = false
        contentView.heightAnchor.constraint(equalToConstant: 100).isActive = true

        let downwardButton = UIButton(frame: CGRect(x: 20, y: 80, width: 80, height: 60))
        contentView.addSubview(downwardButton)

        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 44).isActive = true

        headerView.contentView = contentView
        headerView.paletteView = paletteView
        headerView.layoutIfNeeded()

        // Touch in palette area should hit paletteView (higher z-order), not downwardButton extending from contentView.
        let pointInPalette = headerView.convert(CGPoint(x: 40, y: 10), from: paletteView)
        #expect(headerView.hitTest(pointInPalette, with: nil) === paletteView)

        // With clipsToBounds = true, touches outside HeaderView bounds must return nil.
        headerView.clipsToBounds = true
        let outsidePoint = CGPoint(x: 40, y: -20)
        #expect(headerView.hitTest(outsidePoint, with: nil) == nil)
    }

    @Test
    func fallbackWillTransitionDoesNotJumpTransformBeforeCommit() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 1000).isActive = true
        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 40).isActive = true
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        let initialTy = rootVC.view.transform.ty
        #expect(abs(initialTy - 1000) <= 1.0)

        let incomingScrollView = UIScrollView()
        headerVC.willTransition(to: [incomingScrollView])
        #expect(abs(rootVC.view.transform.ty - initialTy) <= 1.0)

        headerVC.didCancelTransition()
        #expect(abs(rootVC.view.transform.ty - initialTy) <= 1.0)
    }

    @Test
    func headerViewRecalculatesHeightWhenBannerGrowsDynamically() {
        let headerView = HeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))

        let bannerView = UIView()
        let bannerHeight = bannerView.heightAnchor.constraint(equalToConstant: 120)
        bannerHeight.isActive = true

        let contentView = UIView()
        contentView.heightAnchor.constraint(equalToConstant: 100).isActive = true

        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 34).isActive = true

        headerView.bannerView = bannerView
        headerView.contentView = contentView
        headerView.paletteView = paletteView
        headerView.layoutIfNeeded()

        #expect(abs(headerView.headerViewHeight(for: 320) - 254) <= 1.0)

        // Simulate banner growing dynamically (e.g. top safeAreaPadding applied to SwiftUI HeaderBannerView).
        bannerHeight.constant = 220
        headerView.frame.size.height = 354
        headerView.setNeedsLayout()
        headerView.layoutIfNeeded()

        #expect(abs(headerView.headerViewHeight(for: 320) - 354) <= 1.0)
    }

    @Test
    func reassigningSameHeaderChildViewControllerKeepsViewAttached() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        headerVC.loadViewIfNeeded()

        let bannerVC = UIViewController()
        bannerVC.view.heightAnchor.constraint(equalToConstant: 120).isActive = true

        headerVC.setHeaderBanner(bannerVC)
        #expect(bannerVC.view.superview != nil)
        #expect(headerVC.headerView.bannerView === bannerVC.view)

        headerVC.setHeaderBanner(bannerVC)
        #expect(bannerVC.view.superview != nil)
        #expect(headerVC.headerView.bannerView === bannerVC.view)
        #expect(bannerVC.parent === headerVC)
    }

    @Test
    func headerViewHitTestIgnoresPaletteWhenHeaderIsHiddenOrDisabled() {
        let headerView = HeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
        headerView.extendsContentViewHitArea = true

        let paletteButton = UIButton(type: .system)
        paletteButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        headerView.paletteView = paletteButton
        headerView.layoutIfNeeded()

        let paletteCenter = headerView.convert(
            CGPoint(x: paletteButton.bounds.midX, y: paletteButton.bounds.midY),
            from: paletteButton
        )
        #expect(headerView.hitTest(paletteCenter, with: nil) === paletteButton)

        headerView.isHidden = true
        #expect(headerView.hitTest(paletteCenter, with: nil) == nil)

        headerView.isHidden = false
        headerView.isUserInteractionEnabled = false
        #expect(headerView.hitTest(paletteCenter, with: nil) == nil)
    }

    @Test
    func headerViewFlushesHeightChangesAfterStretchEnds() {
        let headerView = HeaderView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))

        let bannerView = UIView()
        let bannerHeight = bannerView.heightAnchor.constraint(equalToConstant: 120)
        bannerHeight.isActive = true

        let contentView = UIView()
        contentView.heightAnchor.constraint(equalToConstant: 100).isActive = true

        headerView.bannerView = bannerView
        headerView.contentView = contentView
        headerView.layoutIfNeeded()
        #expect(abs(headerView.headerViewHeight(for: 320) - 220) <= 1.0)

        headerView.isStretched = true
        bannerHeight.constant = 180
        headerView.frame.size.height = 360
        headerView.setNeedsLayout()
        headerView.layoutIfNeeded()

        // Once stretch ends, the deferred metrics recalculation flushes immediately.
        headerView.isStretched = false
        #expect(abs(headerView.headerViewHeight(for: 320) - 280) <= 1.0)
    }

    @Test
    func willTransitionAlignsPendingScrollableAndNonScrollablePagesWhenCollapsed() {
        let rootVC = ScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 40).isActive = true
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        // Collapse header to pinned on scrollable page (shift = -200).
        rootVC.scrollView.contentOffset = CGPoint(x: 0, y: -40)
        #expect(headerVC.scrollState == .pinned)

        // Swiping from scrollable -> non-scrollable aligns the incoming plain VC upward by -200.
        let plainVC = UIViewController()
        headerVC.willTransition(to: [plainVC])
        #expect(abs(plainVC.view.transform.ty - (-200)) <= 1.0)

        // Finishing on non-scrollable transfers the -200 transform to rootVC, extends its bottom to avoid clipping, and resets plainVC.
        headerVC.didFinishTransition(to: plainVC)
        headerVC.view.layoutIfNeeded()
        #expect(plainVC.view.transform.isIdentity)
        #expect(abs(rootVC.view.transform.ty - (-200)) <= 1.0)
        #expect(abs(rootVC.view.frame.maxY - headerVC.view.bounds.maxY) <= 1.0)

        // Swiping from collapsed non-scrollable -> scrollable cancels rootVC's -200 transform on the incoming scrollable VC (+200).
        let incomingScrollVC = ScrollRootViewController()
        headerVC.willTransition(to: [incomingScrollVC])
        #expect(abs(incomingScrollVC.view.transform.ty - 200) <= 1.0)

        // Canceling or finishing restores identity cleanly.
        headerVC.didCancelTransition()
        #expect(incomingScrollVC.view.transform.isIdentity)
    }
}
