import UIKit
import SwiftUI
import Header
import Pager

@MainActor
enum HeaderDemoFactory {
    static func make(
        rootViewController: UIViewController & HeaderViewControllerDelegate,
        palette: Palette = .automatic,
        bannerImageStyle: HeaderBannerView.ImageStyle = .square,
        tallContent: Bool = false
    ) -> HeaderViewController {
        let headerViewController = HeaderViewController(rootViewController: rootViewController)
        headerViewController.delegate = rootViewController
        
        headerViewController.setHeaderBannerView(HeaderBannerView(imageStyle: bannerImageStyle))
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

    private static func addChild(
        _ child: UIViewController,
        to parent: UIViewController,
        attach: () -> Void
    ) {
        parent.addChild(child)
        attach()
        child.didMove(toParent: parent)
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
            addChild(paletteViewController, to: headerViewController) {
                headerViewController.headerView.paletteView = paletteViewController.view
            }
        }
    }
}
