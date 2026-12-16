import Pager
import SwiftUI
import UIKit
import Header

final class PagerPageViewController: Pager.PageTabBarController {
    private var hasNotifiedInitialScrollView = false

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Edit")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if !hasNotifiedInitialScrollView,
           let headerViewController,
           let scrollView = contentScrollView(for: .top) {
            hasNotifiedInitialScrollView = true
            headerViewController.didFinishTransition(to: scrollView)
        }
    }

    override func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        super.scrollViewDidEndScrollingAnimation(scrollView)
        notifySettledScrollView()
    }

    override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        super.scrollViewDidEndDecelerating(scrollView)
        notifySettledScrollView()
    }

    override func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        super.scrollViewDidEndDragging(scrollView, willDecelerate: decelerate)
        if !decelerate {
            notifySettledScrollView()
        }
    }

    private func notifySettledScrollView() {
        guard let headerViewController else { return }
        let scrollView = pagerState.selectedTab?.viewControllerIfLoaded?.contentScrollView(for: .top)
            ?? contentScrollView(for: .top)
        headerViewController.didFinishTransition(to: scrollView)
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
            headerViewController.willTransition(to: scrollViews)
        }
    }

    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    ) {
        guard let headerViewController else { return }
        let scrollView = selectedTab?.viewController.contentScrollView(for: .top) ?? contentScrollView(for: .top)
        headerViewController.didFinishTransition(to: scrollView)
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
