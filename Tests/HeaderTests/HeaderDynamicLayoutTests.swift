import SwiftUI
import Testing
import UIKit
@testable import Header

@MainActor
private final class IntrinsicHeightView: UIView {
    var fixedHeight: CGFloat {
        didSet {
            invalidateIntrinsicContentSize()
        }
    }

    init(height: CGFloat) {
        self.fixedHeight = height
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: fixedHeight)
    }
}

@MainActor
private final class ScrollableRootViewController: UIViewController {
    let scrollView = UIScrollView()

    override func viewDidLoad() {
        super.viewDidLoad()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        setContentScrollView(scrollView, for: .top)
    }
}

@Observable
@MainActor
private final class AsyncProfileState {
    var isLoaded = false
}

private struct AsyncProfileContent: View {
    let state: AsyncProfileState
    var body: some View {
        if state.isLoaded {
            VStack(alignment: .leading, spacing: 8) {
                Text("Display Name").font(.title2).bold()
                Text("@username")
                Text("Long bio line 1\nLong bio line 2\nLong bio line 3\nLong bio line 4")
                Text("fedibird.com")
                Text("Joined July 4, 2022")
                Text("50 Following  55 Followers")
            }
            .padding()
        }
    }
}

@Suite
@MainActor
struct HeaderDynamicLayoutTests {

    @Test
    func initialLayoutBeforeScrollViewActivationDoesNotCompressBanner() {
        let rootVC = ScrollableRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 120)
        let contentView = IntrinsicHeightView(height: 200)
        let paletteView = IntrinsicHeightView(height: 44)

        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        headerVC.loadViewIfNeeded()
        headerVC.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.headerView.frame.height == 364)
        #expect(bannerView.frame.height == 120)
        #expect(contentView.frame.minY == 120)
    }

    @Test
    func dynamicContentViewGrowthDoesNotCompressBanner() {
        let rootVC = ScrollableRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 120)
        let contentView = IntrinsicHeightView(height: 0)
        let paletteView = IntrinsicHeightView(height: 44)

        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.headerView.frame.height == 164)
        #expect(bannerView.frame.height == 120)
        #expect(contentView.frame.height == 0)

        // Simulate asynchronous bio arrival (contentView height 0 -> 200)
        contentView.fixedHeight = 200
        headerVC.headerView.setNeedsLayout()
        headerVC.headerView.layoutIfNeeded()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.headerView.frame.height == 364)
        #expect(bannerView.frame.height == 120)
        #expect(contentView.frame.minY == 120)
    }

    @Test
    func swiftUIHostingContentViewAsyncLoadDoesNotOverlapBannerOrPalette() async throws {
        let state = AsyncProfileState()
        let rootVC = ScrollableRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 130)
        let paletteView = IntrinsicHeightView(height: 44)
        headerVC.headerView.bannerView = bannerView
        headerVC.setHeaderContentView(AsyncProfileContent(state: state))
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let contentView = try #require(headerVC.headerView.contentView)
        let initialContentHeight = contentView.frame.height
        #expect(initialContentHeight == 0)

        // Simulate async data arrival (like GRDB observeAccount)
        state.isLoaded = true
        for _ in 0..<200 {
            window.layoutIfNeeded()
            if contentView.frame.height > 100 {
                break
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
        window.layoutIfNeeded()

        let expectedContentHeight = contentView.systemLayoutSizeFitting(
            CGSize(width: 390, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height

        #expect(expectedContentHeight > 100)
        #expect(abs(contentView.frame.height - expectedContentHeight) <= 1)
        #expect(abs(bannerView.frame.height - 130) <= 1)
        #expect(abs(contentView.frame.minY - bannerView.frame.maxY) <= 1)
        #expect(abs(paletteView.frame.minY - contentView.frame.maxY) <= 1)
    }

    @Test
    func tallSwiftUIHeaderInitialLayoutDoesNotOverlapBannerAndContent() throws {
        struct TallContent: View {
            var body: some View {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .bottom) {
                        Spacer()
                        Button("Follow") {}
                            .buttonStyle(.borderedProminent)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Circle()
                            .frame(width: 80, height: 80)
                            .alignmentGuide(VerticalAlignment.top) {
                                $0[VerticalAlignment.center]
                            }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(0..<24, id: \.self) { index in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Title \(index + 1)").font(.headline).bold()
                                Text("Subtitle \(index + 1)").font(.subheadline)
                            }
                        }
                    }
                }
                .padding()
            }
        }

        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        headerVC.setHeaderBannerView(
            Color.blue.aspectRatio(16.0 / 9.0, contentMode: .fill).clipped()
        )
        headerVC.setHeaderContentView(TallContent())
        headerVC.setHeaderPaletteView(
            Color.gray.frame(height: 44)
        )

        let navVC = UINavigationController(rootViewController: headerVC)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = navVC
        window.makeKeyAndVisible()

        navVC.view.setNeedsLayout()
        navVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let bannerView = try #require(headerVC.headerView.bannerView)
        let contentView = try #require(headerVC.headerView.contentView)
        let paletteView = try #require(headerVC.headerView.paletteView)

        let expectedBannerHeight = 390.0 * 9.0 / 16.0 + headerVC.layoutAttributes.safeAreaPadding.top
        #expect(abs(bannerView.frame.height - expectedBannerHeight) <= 1)
        #expect(abs(contentView.frame.minY - bannerView.frame.maxY) <= 1)
        #expect(abs(paletteView.frame.minY - contentView.frame.maxY) <= 1)
        #expect(headerVC.headerView.frame.height > 1000)
    }

    @Test
    func tallHeaderScrollsSmoothlyAllTheWayToPinned() throws {
        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 220)
        let contentView = IntrinsicHeightView(height: 1200)
        let paletteView = IntrinsicHeightView(height: 44)

        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let scrollView = rootVC.scrollView
        let initialOffsetY = scrollView.contentOffset.y
        let expectedInitialOffsetY = -scrollView.adjustedContentInset.top
        #expect(abs(initialOffsetY - expectedInitialOffsetY) <= 1.0)

        // Scroll in steps from top to pinned and ensure header bottom decreases monotonically to pinned.
        var previousHeaderMaxY = headerVC.headerView.frame.maxY
        for step in 1...16 {
            scrollView.contentOffset.y = initialOffsetY + CGFloat(step * 100)
            headerVC.view.layoutIfNeeded()
            let currentHeaderMaxY = headerVC.headerView.frame.maxY
            #expect(currentHeaderMaxY <= previousHeaderMaxY + 0.5)
            previousHeaderMaxY = currentHeaderMaxY
        }

        let expectedPinnedBottom = headerVC.view.safeAreaInsets.top + 44
        #expect(headerVC.scrollState == .pinned)
        #expect(abs(headerVC.headerView.frame.maxY - expectedPinnedBottom) <= 1.0)
    }

    @Test
    func newlyAttachedTallHeaderScrollViewStartsAtTopEvenWhenInitialOffsetIsZero() {
        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 220)
        let contentView = IntrinsicHeightView(height: 1200)
        let paletteView = IntrinsicHeightView(height: 44)
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        // Simulate a newly attached scrollView (e.g. Pager tab) whose contentOffset is still 0 before top inset is applied.
        let newScrollView = UIScrollView(frame: rootVC.view.bounds)
        newScrollView.contentSize = CGSize(width: 390, height: 2000)
        rootVC.view.addSubview(newScrollView)
        rootVC.view.layoutIfNeeded()
        newScrollView.contentOffset = .zero

        headerVC.didFinishTransition(to: newScrollView)
        headerVC.view.layoutIfNeeded()

        // Header must remain at initial top (not jumped to pinned), and scrollView must be at -adjustedContentInset.top.
        #expect(headerVC.scrollState == .shrinking(isContentViewOverlappingSafeArea: false))
        #expect(abs(newScrollView.contentOffset.y - (-newScrollView.adjustedContentInset.top)) <= 1.0)
    }

    @Test
    func paletteWithIntrinsicHeightOnlyDoesNotCompressBanner() {
        @MainActor
        final class IntrinsicOnlyPaletteView: UIView {
            override var intrinsicContentSize: CGSize {
                CGSize(width: UIView.noIntrinsicMetric, height: 48)
            }
            override func systemLayoutSizeFitting(
                _ targetSize: CGSize,
                withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
                verticalFittingPriority: UILayoutPriority
            ) -> CGSize {
                // Simulate a palette view (like PageTabBar) whose compressed fitting height is smaller than its intrinsic height.
                CGSize(width: targetSize.width, height: 26)
            }
        }

        let rootVC = ScrollableRootViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 288)
        let contentView = IntrinsicHeightView(height: 1200)
        let paletteView = IntrinsicOnlyPaletteView()
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(abs(headerVC.headerView.headerViewHeight(for: 390) - (288 + 1200 + 48)) <= 1.0)
        #expect(abs(bannerView.frame.height - 288) <= 1.0)
        #expect(abs(contentView.frame.minY - bannerView.frame.maxY) <= 1.0)
    }

    @Test
    func topSafeAreaIncreaseDoesNotShiftInitialHeaderPositionUpward() {
        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerView = IntrinsicHeightView(height: 220)
        let contentView = IntrinsicHeightView(height: 1200)
        let paletteView = IntrinsicHeightView(height: 44)
        headerVC.headerView.bannerView = bannerView
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        // Simulate additional top safe area arriving (e.g. navigation bar), causing contentInset.top delta < 0.
        headerVC.additionalSafeAreaInsets.top = 54
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        // Header must remain flush at top (minY == 0), not shifted upward.
        #expect(abs(headerVC.headerView.frame.minY) <= 1.0)
        #expect(headerVC.scrollState == .shrinking(isContentViewOverlappingSafeArea: false))
    }

    @Test
    func widthChangeRecalculatesAspectRatioBannerAndContentInset() throws {
        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        headerVC.setHeaderBannerView(
            Color.blue.aspectRatio(16.0 / 9.0, contentMode: .fill).clipped()
        )
        let contentView = IntrinsicHeightView(height: 120)
        let paletteView = IntrinsicHeightView(height: 44)
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()
        headerVC.viewIsAppearing(false)
        headerVC.view.layoutIfNeeded()

        let portraitHeight = headerVC.headerView.frame.height

        // Rotate / resize to landscape width (844pt)
        window.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let landscapeHeight = headerVC.headerView.frame.height
        let bannerView = try #require(headerVC.headerView.bannerView)
        #expect(landscapeHeight > portraitHeight + 100)
        #expect(abs(contentView.frame.minY - bannerView.frame.maxY) <= 1.0)
        #expect(abs(rootVC.scrollView.adjustedContentInset.top - landscapeHeight) <= 1.0)
    }

    @Test
    func initialScrollViewTopAlignsWithHeaderBottomInsideNavigationController() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 900))
        let landscapeImage = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1600, height: 900))
        }

        struct BannerWithBackgroundExtension: View {
            let image: UIImage
            var body: some View {
                let base = Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipped()
                if #available(iOS 26.0, *) {
                    base.backgroundExtensionEffect()
                } else {
                    base
                }
            }
        }

        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        headerVC.setHeaderBannerView(BannerWithBackgroundExtension(image: landscapeImage))
        let contentView = IntrinsicHeightView(height: 114)
        let paletteView = IntrinsicHeightView(height: 42)
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let navVC = UINavigationController(rootViewController: headerVC)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = navVC
        window.makeKeyAndVisible()

        navVC.view.setNeedsLayout()
        navVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let bannerView = try #require(headerVC.headerView.bannerView)
        let expectedBannerHeight = 390.0 * 9.0 / 16.0 + headerVC.layoutAttributes.safeAreaPadding.top
        let expectedHeaderHeight = expectedBannerHeight + 114 + 42

        let headerMaxY = headerVC.headerView.frame.maxY
        let scrollTopInset = rootVC.scrollView.adjustedContentInset.top
        let firstCellY = -rootVC.scrollView.contentOffset.y

        #expect(abs(bannerView.frame.height - expectedBannerHeight) <= 1.0)
        #expect(abs(headerMaxY - expectedHeaderHeight) <= 1.0)
        #expect(
            abs(scrollTopInset - headerMaxY) <= 1.0,
            "scrollTopInset=\(scrollTopInset) headerMaxY=\(headerMaxY) headerHeight=\(headerVC.headerView.headerViewHeight(for: 390)) bannerFrame=\(bannerView.frame) headerFrame=\(headerVC.headerView.frame) scrollState=\(headerVC.scrollState) isStretched=\(headerVC.headerView.isStretched)"
        )
        #expect(abs(firstCellY - headerMaxY) <= 1.0)
    }

    @Test
    func pullToStretchAndReleaseDoesNotRatchetBannerHeight() throws {
        struct AspectFitOverlayBanner: View {
            var body: some View {
                Color.clear
                    .aspectRatio(CGSize(width: 3, height: 1), contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay {
                        Color.orange
                    }
                    .clipped()
            }
        }

        let rootVC = ScrollableRootViewController()
        rootVC.scrollView.contentSize = CGSize(width: 390, height: 2000)
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let bannerHostingVC = UIHostingController(rootView: AspectFitOverlayBanner())
        bannerHostingVC.safeAreaRegions = []
        bannerHostingVC.sizingOptions = .intrinsicContentSize
        bannerHostingVC.view.clipsToBounds = true
        headerVC.addChild(bannerHostingVC)
        headerVC.headerView.bannerView = bannerHostingVC.view
        bannerHostingVC.didMove(toParent: headerVC)

        let contentView = IntrinsicHeightView(height: 180)
        let paletteView = IntrinsicHeightView(height: 44)
        headerVC.headerView.contentView = contentView
        headerVC.headerView.paletteView = paletteView

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()
        headerVC.viewIsAppearing(false)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        let scrollView = rootVC.scrollView
        let bannerView = try #require(headerVC.headerView.bannerView)
        let initialBannerHeight = bannerView.frame.height
        let initialHeaderHeight = headerVC.headerView.frame.height
        let initialTopInset = scrollView.adjustedContentInset.top

        #expect(abs(initialBannerHeight - 130) <= 1.0)

        // Pull down repeatedly to stretch the banner, then release back to resting offset.
        for _ in 0..<2 {
            let restingOffsetY = -scrollView.adjustedContentInset.top
            scrollView.contentOffset.y = restingOffsetY - 160
            headerVC.view.setNeedsLayout()
            headerVC.view.layoutIfNeeded()

            #expect(headerVC.headerView.isStretched)
            #expect(bannerView.frame.height > initialBannerHeight + 100)

            scrollView.contentOffset.y = restingOffsetY
            headerVC.view.setNeedsLayout()
            headerVC.view.layoutIfNeeded()
        }

        #expect(
            abs(bannerView.frame.height - initialBannerHeight) <= 1.0,
            "bannerHeight ratcheted from \(initialBannerHeight) to \(bannerView.frame.height)"
        )
        #expect(
            abs(headerVC.headerView.frame.height - initialHeaderHeight) <= 1.0,
            "headerHeight ratcheted from \(initialHeaderHeight) to \(headerVC.headerView.frame.height)"
        )
        #expect(
            abs(scrollView.adjustedContentInset.top - initialTopInset) <= 1.0,
            "topInset ratcheted from \(initialTopInset) to \(scrollView.adjustedContentInset.top)"
        )
    }
}
