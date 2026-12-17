import UIKit
import SwiftUI
import Header
import Pager

@MainActor
enum HeaderDemoFactory {
    enum BannerStyle {
        case standard
        case dawnBackgroundExtension
    }

    static func make(
        rootViewController: UIViewController & HeaderViewControllerDelegate,
        palette: Palette = .automatic,
        bannerImageStyle: HeaderBannerView.ImageStyle = .square,
        bannerStyle: BannerStyle = .standard,
        tallContent: Bool = false
    ) -> HeaderViewController {
        let headerViewController = HeaderViewController(rootViewController: rootViewController)
        headerViewController.delegate = rootViewController

        switch bannerStyle {
        case .standard:
            headerViewController.setHeaderBannerView(HeaderBannerView(imageStyle: bannerImageStyle))
        case .dawnBackgroundExtension:
            let bannerHostingController = UIHostingController(
                rootView: DawnCroppedBannerView(imageStyle: bannerImageStyle)
            )
            bannerHostingController.safeAreaRegions = []
            bannerHostingController.sizingOptions = .intrinsicContentSize
            bannerHostingController.view.clipsToBounds = true

            headerViewController.addChild(bannerHostingController)
            if #available(iOS 26.0, *) {
                let backgroundView = DawnBannerBackgroundView()
                backgroundView.contentView = bannerHostingController.view!
                headerViewController.headerView.bannerView = backgroundView
            } else {
                headerViewController.headerView.bannerView = bannerHostingController.view
            }
            bannerHostingController.didMove(toParent: headerViewController)
        }

        headerViewController.setHeaderContentView(HeaderContentView(isTall: tallContent))
        
        configurePalette(
            for: rootViewController,
            in: headerViewController,
            palette: palette
        )
        
        return headerViewController
    }

    enum Palette {
        case none
        case automatic
        case view(UIView)
        case viewController(UIViewController)
    }

    private static func configurePalette(
        for rootViewController: UIViewController,
        in headerViewController: HeaderViewController,
        palette: Palette
    ) {
        switch palette {
        case .automatic:
            if let vc = rootViewController as? PagerPageViewController {
                headerViewController.headerView.paletteView = PageTabBar(pagerState: vc.pagerState)
            } else {
                let onSelectPage: ((Int) -> Void)?
                if let pageViewController = rootViewController as? PageViewController {
                    onSelectPage = { [weak pageViewController] index in
                        pageViewController?.selectPage(at: index)
                    }
                } else {
                    onSelectPage = nil
                }
                headerViewController.setHeaderPaletteView(
                    HeaderPaletteView(onSelectPage: onSelectPage)
                )
            }
        case .none:
            break
        case .view(let paletteView):
            headerViewController.headerView.paletteView = paletteView
        case .viewController(let paletteViewController):
            headerViewController.setHeaderPalette(paletteViewController)
        }
    }
}
