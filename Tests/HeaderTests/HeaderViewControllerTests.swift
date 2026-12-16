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
            safeAreaTop: { 59 },
            headerViewHeight: { 44 },
            minimumHeaderHeight: { 44 },
            availableHeight: { 600 }
        )

        coordinator.refresh()
        #expect(rootVC.additionalSafeAreaInsets.top == 44)

        let emptyRootVC = UIViewController()
        let emptyCoordinator = AdditionalSafeAreaInsetsCoordinator(
            rootViewController: emptyRootVC,
            safeAreaTop: { 59 },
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
            safeAreaTop: { 0 },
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
        #expect(abs(customBar.alpha - 0.6) < 0.001)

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
        autoreleasepool {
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

        let safeAreaTop = headerVC.view.safeAreaInsets.top
        let safeAreaBottom = headerVC.view.safeAreaInsets.bottom
        let expectedMaxSafeAreaTop = headerVC.view.bounds.height - safeAreaTop - safeAreaBottom
        let expectedOverflowTy = 1240 - safeAreaTop - expectedMaxSafeAreaTop
        // Non-scrollable root injects safe area up to the visible height and translates only the overflow below the tall header.
        #expect(abs(rootVC.additionalSafeAreaInsets.top - expectedMaxSafeAreaTop) <= 1.0)
        #expect(abs(rootVC.view.transform.ty - expectedOverflowTy) <= 1.0)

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

        let safeAreaTop = headerVC.view.safeAreaInsets.top
        headerVC.didFinishTransition(to: nil)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - (240 - safeAreaTop)) <= 1.0)
        #expect(rootVC.view.transform.isIdentity)

        headerVC.didFinishTransition(to: rootVC.scrollView)
        headerVC.view.layoutIfNeeded()
        #expect(rootVC.view.transform.isIdentity)
        #expect(rootVC.scrollView.panGestureRecognizer.view === headerVC.view)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 40) <= 1.0)
        #expect(abs(rootVC.scrollView.adjustedContentInset.top - 240) <= 1.0)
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

        let safeAreaTop = headerVC.view.safeAreaInsets.top
        let initialTy = rootVC.view.transform.ty
        #expect(rootVC.view.transform.isIdentity)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - (240 - safeAreaTop)) <= 1.0)

        let incomingScrollView = UIScrollView()
        headerVC.willTransition(to: [incomingScrollView])
        #expect(abs(rootVC.view.transform.ty - initialTy) <= 1.0)

        headerVC.didCancelTransition()
        #expect(abs(rootVC.view.transform.ty - initialTy) <= 1.0)
    }

    @Test
    func fallbackWillTransitionAlignsIncomingScrollViewContentWithHeaderBottom() throws {
        let rootVC = UIViewController()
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

        let fallbackScrollView = try #require(
            headerVC.view.subviews.compactMap { $0 as? UIScrollView }.first
        )
        // Scroll slightly (shrinking state, not yet pinned)
        fallbackScrollView.contentOffset.y += 60
        headerVC.view.layoutIfNeeded()

        let incomingScrollView = UIScrollView(frame: rootVC.view.bounds)
        incomingScrollView.contentSize = CGSize(width: 390, height: 2000)
        rootVC.view.addSubview(incomingScrollView)
        rootVC.view.layoutIfNeeded()

        let headerBottomBefore = headerVC.headerView.frame.maxY
        headerVC.willTransition(to: [incomingScrollView])
        headerVC.view.layoutIfNeeded()

        // During transition, cell at y=0 in incomingScrollView must align with header bottom (no double transform + offset shift).
        let cellMinYDuringTransition = rootVC.view.transform.ty - incomingScrollView.contentOffset.y
        #expect(abs(cellMinYDuringTransition - headerBottomBefore) <= 1.0)

        headerVC.didFinishTransition(to: incomingScrollView)
        headerVC.view.layoutIfNeeded()

        let cellMinYAfterTransition = rootVC.view.transform.ty - incomingScrollView.contentOffset.y
        #expect(abs(cellMinYAfterTransition - headerVC.headerView.frame.maxY) <= 1.0)
    }

    @Test
    func externalToNonScrollableWillTransitionDoesNotShrinkPlainContentSafeArea() {
        let rootVC = ScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 200).isActive = true
        let contentView = UIView()
        contentView.heightAnchor.constraint(equalToConstant: 160).isActive = true
        let paletteView = UIView()
        paletteView.heightAnchor.constraint(equalToConstant: 40).isActive = true
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        // Scroll slightly while on scrollable tab
        rootVC.scrollView.contentOffset.y += 60
        headerVC.view.layoutIfNeeded()

        // Incoming non-scrollable page embedded inside rootVC (like PlainViewController in Pager)
        let plainVC = UIViewController()
        rootVC.addChild(plainVC)
        plainVC.view.frame = rootVC.view.bounds
        rootVC.view.addSubview(plainVC.view)
        plainVC.didMove(toParent: rootVC)
        rootVC.view.layoutIfNeeded()

        headerVC.willTransition(to: [plainVC])
        headerVC.view.layoutIfNeeded()

        // During transition, plainVC receives safe area matching the current header bottom (including palette height),
        // without mutating rootVC's base palette additionalSafeAreaInsets.top.
        let expectedTopDuringTransition = headerVC.headerView.frame.maxY
        #expect(abs(plainVC.view.safeAreaInsets.top - expectedTopDuringTransition) <= 1.0)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 40) <= 1.0)

        headerVC.didFinishTransition(to: plainVC)
        headerVC.view.layoutIfNeeded()
        #expect(abs(plainVC.view.safeAreaInsets.top - headerVC.headerView.frame.maxY) <= 1.0)
        #expect(abs(rootVC.additionalSafeAreaInsets.top - 40) <= 1.0)
    }

    @Test
    func headerWithoutPalettePinsAtTopSafeAreaAndHandlesNonScrollableTransition() {
        let rootVC = ScrollRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = UIView()
        bannerView.heightAnchor.constraint(equalToConstant: 180).isActive = true
        let contentView = UIView()
        contentView.heightAnchor.constraint(equalToConstant: 120).isActive = true
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = nil

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        #expect(rootVC.additionalSafeAreaInsets.top == 0)

        // Scroll to pinned: header bottom must align with top safe area.
        rootVC.scrollView.contentOffset = CGPoint(x: 0, y: 400)
        headerVC.view.layoutIfNeeded()
        #expect(headerVC.scrollState == .pinned)
        #expect(abs(headerVC.headerView.frame.maxY - headerVC.view.safeAreaInsets.top) <= 1.0)

        // Transition to non-scrollable page while pinned preserves pinned bottom and zero additional top inset.
        headerVC.didFinishTransition(to: nil)
        headerVC.view.layoutIfNeeded()
        #expect(headerVC.scrollState == .pinned)
        #expect(abs(rootVC.additionalSafeAreaInsets.top) <= 1.0)
        #expect(rootVC.view.transform.isIdentity)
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
}
