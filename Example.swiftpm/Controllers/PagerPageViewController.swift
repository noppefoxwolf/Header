import Pager
import SwiftUI
import UIKit
import Header

final class PagerPageViewController: Pager.PageTabBarController {
    private var hasNotifiedInitialScrollView = false
    private var didNotifyTransitionInDelegate = false

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Edit")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if !hasNotifiedInitialScrollView,
           let headerViewController,
           let selectedVC = pagerState.selectedTab?.viewControllerIfLoaded {
            hasNotifiedInitialScrollView = true
            headerViewController.didFinishTransition(to: selectedVC)
        }
    }

    override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        super.collectionView(collectionView, willDisplay: cell, forItemAt: indexPath)
        guard tabs.indices.contains(indexPath.row) else { return }
        let tab = tabs[indexPath.row]
        if tab.id == pagerState.selectedTabID {
            if !hasNotifiedInitialScrollView, let headerViewController {
                hasNotifiedInitialScrollView = true
                headerViewController.didFinishTransition(to: tab.viewController)
            }
        } else {
            headerViewController?.willTransition(to: [tab.viewController])
        }
    }

    override func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        didNotifyTransitionInDelegate = false
        super.scrollViewDidEndScrollingAnimation(scrollView)
        if !didNotifyTransitionInDelegate {
            notifySettledScrollView()
        }
    }

    override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        didNotifyTransitionInDelegate = false
        super.scrollViewDidEndDecelerating(scrollView)
        if !didNotifyTransitionInDelegate {
            notifySettledScrollView()
        }
    }

    override func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        didNotifyTransitionInDelegate = false
        super.scrollViewDidEndDragging(scrollView, willDecelerate: decelerate)
        if !decelerate, !didNotifyTransitionInDelegate {
            notifySettledScrollView()
        }
    }

    private func notifySettledScrollView() {
        guard let headerViewController else { return }
        if let selectedVC = pagerState.selectedTab?.viewControllerIfLoaded {
            headerViewController.didFinishTransition(to: selectedVC)
        } else {
            headerViewController.didFinishTransition(to: contentScrollView(for: .top))
        }
    }
}

extension PagerPageViewController: Pager.PageTabBarControllerDelegate {
    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        willTransitionTo pendingTabs: [PageTab]
    ) {
        headerViewController?.willTransition(to: pendingTabs.map(\.viewController))
    }

    func pageTabBarController(
        _ pageTabBarController: Pager.PageTabBarController,
        didFinishTransitionTo selectedTab: PageTab?
    ) {
        didNotifyTransitionInDelegate = true
        guard let headerViewController else { return }
        if let selectedVC = selectedTab?.viewController {
            headerViewController.didFinishTransition(to: selectedVC)
        } else {
            headerViewController.didFinishTransition(to: contentScrollView(for: .top))
        }
    }
}

extension PagerPageViewController: HeaderViewControllerDelegate {
    func headerViewController(_ headerViewController: HeaderViewController, scrollStateDidChange state: HeaderViewController.ScrollState) {
        title = state.isContentViewOverlappingSafeArea ? "Pager.PageTabBarController" : nil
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
