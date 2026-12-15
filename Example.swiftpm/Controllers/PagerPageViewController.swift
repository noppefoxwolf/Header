import Pager
import SwiftUI
import UIKit
import Header

final class PagerPageViewController: Pager.PageTabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Edit")
    }
}

extension PagerPageViewController: Pager.PageTabBarControllerDelegate {
    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    ) {
        guard let headerViewController else { return }
        let scrollViews = pendingTabs.compactMap { tab -> UIScrollView? in
            let viewController = tab.viewController
            viewController.loadViewIfNeeded()
            return viewController.contentScrollView(for: .top)
        }
        if !scrollViews.isEmpty {
            scrollViews.willMove(to: headerViewController)
        }
    }

    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    ) {
        guard let headerViewController else { return }
        if let scrollView = selectedTab?.viewController.contentScrollView(for: .top) ?? contentScrollView(for: .top) {
            scrollView.didMove(to: headerViewController)
        } else {
            headerViewController.clearActiveScrollView()
        }
    }
}

extension PagerPageViewController: HeaderViewControllerDelegate {
    func headerViewController(_ headerViewController: HeaderViewController, scrollStateDidChange state: HeaderViewController.ScrollState) {
        switch state {
        case .shrinking(true), .pinned:
            title = "Pager.PageTabBarController"
        default:
            title = nil
        }
    }
}

extension PagerPageViewController {
    static func makeDefaultTabs() -> [PageTab] {
        [
            PageTab(
                title: "Posts",
                id: "1",
                viewControllerProvider: { _ in
                    PlainViewController()
                }
            ),
            PageTab(
                title: "Media",
                id: "2",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "CollectionView:2", cellCount: 3, applyDelay: 3)
                }
            ),
            PageTab(
                title: "Likes",
                id: "3",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "CollectionView:3", cellCount: 100)
                }
            ),
        ]
    }

    static func makeTallHeaderTabs() -> [PageTab] {
        [
            PageTab(
                title: "Posts",
                id: "tall-posts",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "Tall Header: Posts", cellCount: 100)
                }
            ),
            PageTab(
                title: "Media",
                id: "tall-media",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "Tall Header: Media", cellCount: 100)
                }
            ),
            PageTab(
                title: "Likes",
                id: "tall-likes",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "Tall Header: Likes", cellCount: 100)
                }
            ),
        ]
    }
}
