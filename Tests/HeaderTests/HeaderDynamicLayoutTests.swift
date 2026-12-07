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
}
