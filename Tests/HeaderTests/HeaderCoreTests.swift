import SwiftUI
import Testing
import UIKit
@testable import Header

@Suite
@MainActor
struct HeaderCoreTests {

    @Test
    func headerScrollStateHandlesMaxHeaderShiftZero() {
        let initial = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: 0,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(initial == .shrinking(adjustedTopOffset: 0, isContentViewOverlappingSafeArea: false))

        let scrolled = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: 10,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(scrolled == .shrinking(adjustedTopOffset: 10, isContentViewOverlappingSafeArea: true))

        let stretched = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: -20,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(stretched == .stretched(adjustedTopOffset: -20))
    }

    @Test
    func headerScrollStateTransitionsAcrossStretchedShrinkingAndPinned() {
        let stretched = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: -10,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(stretched == .stretched(adjustedTopOffset: -10))

        let beforeOverlap = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: 0,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(beforeOverlap == .shrinking(adjustedTopOffset: 0, isContentViewOverlappingSafeArea: false))

        let overlapping = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: 70,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(overlapping == .shrinking(adjustedTopOffset: 70, isContentViewOverlappingSafeArea: true))

        let pinned = HeaderViewLayoutCoordinator.HeaderScrollState(
            adjustedTopOffset: 200,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(pinned == .pinned)
    }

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
    func additionalSafeAreaInsetsBottomCompensatesShortContent() {
        let rootVC = UIViewController()
        let scrollView = UIScrollView()
        scrollView.contentSize = CGSize(width: 390, height: 200)

        let coordinator = AdditionalSafeAreaInsetsCoordinator(
            rootViewController: rootVC,
            inset: { 0 },
            headerViewHeight: { 100 },
            minimumHeaderHeight: { 44 },
            availableHeight: { 600 }
        )

        coordinator.updateObservedScrollViews([scrollView])
        #expect(rootVC.additionalSafeAreaInsets.bottom == 400)

        scrollView.contentSize = CGSize(width: 390, height: 800)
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
    func extendedContentViewHitAreaReturnsActualDescendantControl() {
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
    }

    @Test
    func replacingSwiftUIHeaderDetachesPreviousHostingController() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)
        headerVC.loadViewIfNeeded()

        #expect(headerVC.children.count == 1)

        headerVC.setHeaderBannerView(Text("First"))
        #expect(headerVC.children.count == 2)

        headerVC.setHeaderBannerView(Text("Second"))
        #expect(headerVC.children.count == 2)

        headerVC.headerView.bannerView = UIView()
        #expect(headerVC.children.count == 1)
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
}
