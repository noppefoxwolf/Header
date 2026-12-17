import Header
import Pager
import SwiftUI
import UIKit

@MainActor
final class DawnSidebarTabBarController: UITabBarController {
    private let bannerImageStyle: HeaderBannerView.ImageStyle
    private let paletteEnabled: Bool
    private let onClose: () -> Void
    private var profileTab: UITab?

    init(
        bannerImageStyle: HeaderBannerView.ImageStyle,
        paletteEnabled: Bool,
        onClose: @escaping () -> Void
    ) {
        self.bannerImageStyle = bannerImageStyle
        self.paletteEnabled = paletteEnabled
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        mode = .tabSidebar

        let homeTab = UITab(
            title: "Home",
            image: UIImage(systemName: "house"),
            identifier: "repro.home"
        ) { [weak self] _ in
            let homeVC = DawnReproHomeViewController(
                onOpenProfile: { [weak self] in
                    self?.openProfileFromSidebar()
                },
                onClose: { [weak self] in
                    self?.onClose()
                }
            )
            return UINavigationController(rootViewController: homeVC)
        }

        let notificationsTab = UITab(
            title: "Notifications",
            image: UIImage(systemName: "bell"),
            identifier: "repro.notifications"
        ) { _ in
            UINavigationController(
                rootViewController: CollectionViewController(title: "Notifications", cellCount: 30)
            )
        }

        let searchTab = UISearchTab { _ in
            UINavigationController(
                rootViewController: CollectionViewController(title: "Search", cellCount: 30)
            )
        }

        let profileTab = UITab(
            title: "Profile",
            image: UIImage(systemName: "person.circle"),
            identifier: "repro.profile"
        ) { [weak self] _ in
            let style = self?.bannerImageStyle ?? .landscape
            let palette = self?.paletteEnabled ?? true
            let profileVC = DawnProfileWrapperViewController(
                bannerImageStyle: style,
                paletteEnabled: palette,
                onClose: { [weak self] in
                    self?.onClose()
                }
            )
            return UINavigationController(rootViewController: profileVC)
        }
        profileTab.isHidden = true
        self.profileTab = profileTab

        let compactTabs: [UITab] = [homeTab, notificationsTab, searchTab]
        compactTabIdentifiers = compactTabs.map(\.identifier)
        setTabs(compactTabs + [profileTab], animated: false)
    }

    private func openProfileFromSidebar() {
        guard let profileTab else { return }
        sidebar.isHidden = true
        if let viewController = profileTab.viewController, viewController.parent == nil {
            addChild(viewController)
        }
        selectedTab = profileTab
    }
}

@MainActor
private final class DawnReproHomeViewController: UIViewController {
    private let onOpenProfile: () -> Void
    private let onClose: () -> Void

    init(onOpenProfile: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.onOpenProfile = onOpenProfile
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "DAWN Sidebar Repro"
        view.backgroundColor = .systemBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in
                self?.onClose()
            }
        )

        var config = UIButton.Configuration.filled()
        config.title = "Open Profile Tab (like Sidebar)"
        let button = UIButton(
            configuration: config,
            primaryAction: UIAction { [weak self] _ in
                self?.onOpenProfile()
            }
        )
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            button.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }
}

@MainActor
final class DawnProfileWrapperViewController: UIViewController {
    private let bannerImageStyle: HeaderBannerView.ImageStyle
    private let paletteEnabled: Bool
    private let onClose: () -> Void
    private var embeddedHeaderViewController: HeaderViewController?
    private var headerScrollState: HeaderViewController.ScrollState?
    private var hasStartedLoading = false

    init(
        bannerImageStyle: HeaderBannerView.ImageStyle,
        paletteEnabled: Bool,
        onClose: @escaping () -> Void
    ) {
        self.bannerImageStyle = bannerImageStyle
        self.paletteEnabled = paletteEnabled
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        configureNavigationItem()
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in
                self?.onClose()
            }
        )
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !hasStartedLoading else { return }
        hasStartedLoading = true
        // Match DAWN AccountProfileViewController async Task -> configure(with:)
        Task { @MainActor [weak self] in
            await Task.yield()
            self?.configureHeader()
        }
    }

    private func configureHeader() {
        guard embeddedHeaderViewController == nil else { return }

        let tabs = [
            PageTab(
                title: "Posts",
                id: "dawn-posts",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "Posts", cellCount: 100)
                }
            ),
            PageTab(
                title: "Media",
                id: "dawn-media",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "Media", cellCount: 50)
                }
            ),
            PageTab(
                title: "Pinned",
                id: "dawn-pinned",
                viewControllerProvider: { _ in
                    CollectionViewController(title: "Pinned", cellCount: 20)
                }
            ),
        ]
        let pageVC = DawnAccountPageReproViewController(tabs: tabs)
        let headerVC = HeaderViewController(rootViewController: pageVC)

        let bannerHostingVC = UIHostingController(
            rootView: DawnCroppedBannerView(imageStyle: bannerImageStyle)
        )
        bannerHostingVC.safeAreaRegions = []
        bannerHostingVC.sizingOptions = .intrinsicContentSize
        bannerHostingVC.view.clipsToBounds = true

        headerVC.addChild(bannerHostingVC)
        if #available(iOS 26.0, *) {
            let backgroundView = DawnBannerBackgroundView()
            backgroundView.contentView = bannerHostingVC.view!
            headerVC.headerView.bannerView = backgroundView
        } else {
            headerVC.headerView.bannerView = bannerHostingVC.view
        }
        bannerHostingVC.didMove(toParent: headerVC)

        headerVC.setHeaderContentView(HeaderContentView(isTall: false))
        headerVC.headerView.backgroundColor = .systemBackground
        headerVC.headerView.extendsContentViewHitArea = true
        headerVC.headerView.contentView?.backgroundColor = .systemBackground
        if paletteEnabled {
            headerVC.headerView.paletteView = pageVC.pageTabBar
        }
        headerVC.delegate = self
        self.embeddedHeaderViewController = headerVC

        let contentView = headerVC.view!
        contentView.backgroundColor = .clear
        contentView.translatesAutoresizingMaskIntoConstraints = false
        addChild(headerVC)
        view.addSubview(contentView)
        NSLayoutConstraint.activate([
            contentView.topAnchor.constraint(equalTo: view.topAnchor),
            view.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            contentView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        headerVC.didMove(toParent: self)
    }

    private func configureNavigationItem() {
        navigationItem.backButtonDisplayMode = .minimal
        let appearance = UINavigationBarAppearance()
        navigationItem.compactAppearance = appearance
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactScrollEdgeAppearance = appearance
        updateNavigationBarAppearance()
    }

    private func updateNavigationBarAppearance() {
        let isVisible: Bool
        switch headerScrollState {
        case .shrinking(true), .pinned:
            isVisible = true
        default:
            isVisible = false
        }

        navigationItem.title = isVisible ? "DAWN Profile" : nil
        func apply(_ appearance: UINavigationBarAppearance?) {
            if isVisible {
                appearance?.configureWithOpaqueBackground()
            } else {
                appearance?.configureWithTransparentBackground()
            }
        }
        apply(navigationItem.compactAppearance)
        apply(navigationItem.standardAppearance)
        apply(navigationItem.scrollEdgeAppearance)
        apply(navigationItem.compactScrollEdgeAppearance)
    }
}

extension DawnProfileWrapperViewController: HeaderViewControllerDelegate {
    func headerViewController(
        _ headerViewController: HeaderViewController,
        scrollStateDidChange state: HeaderViewController.ScrollState
    ) {
        headerScrollState = state
        updateNavigationBarAppearance()
    }
}

@MainActor
private final class DawnAccountPageReproViewController: Pager.PageTabBarController {
    lazy var pageTabBar = Pager.PageTabBar(pagerState: pagerState)
    private var didNotifyTransitionInDelegate = false

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        view.backgroundColor = .systemBackground
        collectionView.backgroundColor = .systemBackground
        if #available(iOS 26.0, *) {
            collectionView.topEdgeEffect.isHidden = true
        }
        pageTabBar.backgroundColor = .systemBackground
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        commitContentScrollView()
    }

    override func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        super.collectionView(collectionView, willDisplay: cell, forItemAt: indexPath)
        guard tabs.indices.contains(indexPath.row) else { return }
        let tab = tabs[indexPath.row]
        if tab.id != pagerState.selectedTabID {
            headerViewController?.willTransition(to: [tab.viewController])
        }
    }

    override func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        didNotifyTransitionInDelegate = false
        super.scrollViewDidEndScrollingAnimation(scrollView)
        if !didNotifyTransitionInDelegate {
            commitContentScrollView()
        }
    }

    override func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        didNotifyTransitionInDelegate = false
        super.scrollViewDidEndDecelerating(scrollView)
        if !didNotifyTransitionInDelegate {
            commitContentScrollView()
        }
    }

    override func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        didNotifyTransitionInDelegate = false
        super.scrollViewDidEndDragging(scrollView, willDecelerate: decelerate)
        if !decelerate, !didNotifyTransitionInDelegate {
            commitContentScrollView()
        }
    }

    private func commitContentScrollView() {
        guard let headerViewController else { return }
        if let selectedVC = pagerState.selectedTab?.viewControllerIfLoaded {
            headerViewController.didFinishTransition(to: selectedVC)
        } else {
            headerViewController.didFinishTransition(to: contentScrollView(for: .top))
        }
    }
}

extension DawnAccountPageReproViewController: Pager.PageTabBarControllerDelegate {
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
