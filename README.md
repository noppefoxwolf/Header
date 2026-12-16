# Header

![](.github/example.gif)

A stretch header container for UIKit. The header expands and contracts with scrolling, and lets you lay out both content and a palette (such as a row of buttons) inside the header.

## Features
- The header expands when the user pulls down.
- `HeaderView` stacks optional `bannerView`, `contentView`, and `paletteView` slots (`nil` clears a slot).
- Supports SwiftUI views (`setHeaderBannerView`, `setHeaderContentView`, `setHeaderPaletteView`) and child `UIViewController`s (`setHeaderBanner`, `setHeaderContent`, `setHeaderPalette`).
- Configurable `topBarBackground` (`.automatic`, `.none`, `.custom(UIView)`).
- Optional hit-area extension (`headerView.extendsContentViewHitArea`) for UIKit controls overlapping outside an unclipped `contentView` (`clipsToBounds == false`).
- Syncs scroll positions when switching pages via `HeaderViewController.willTransition(to:)`, `didFinishTransition(to:)`, and `didCancelTransition()`.
- Exposes scroll state changes via `HeaderViewControllerDelegate`.

## Requirements
- iOS 18+
- Swift 6.2+

## Installation (Swift Package Manager)
In Xcode, use “Add Packages” to add this repository, then select the `Header` target.

## Usage
1. Create a root view controller that can provide a scroll view via `contentScrollView(for:)`.
   - `UICollectionViewController` / `UITableViewController` already implement this.
   - For custom controllers, override `contentScrollView(for:)` to return your scroll view.
2. Create `HeaderViewController(rootViewController:)`.
3. Configure the header via `headerView.bannerView`, `headerView.contentView`, and `headerView.paletteView`, or via `HeaderViewController`'s SwiftUI / child view controller helpers.
4. If you switch pages, notify `HeaderViewController` via `willTransition(to:)`, `didFinishTransition(to:)`, and `didCancelTransition()`.

### Minimal Example (single scroll view)
```swift
import UIKit
import Header

let rootViewController = UITableViewController(style: .plain)
let headerViewController = HeaderViewController(rootViewController: rootViewController)

let bannerView = UIImageView(image: UIImage(named: "header"))
bannerView.contentMode = .scaleAspectFill
headerViewController.headerView.bannerView = bannerView

let headerContentView = UIView()
headerViewController.headerView.contentView = headerContentView

let paletteView = UIView()
headerViewController.headerView.paletteView = paletteView

let navigationController = UINavigationController(rootViewController: headerViewController)
```

### Page Containers (UIPageViewController)
When changing pages, notify the header so it can sync scroll offsets. Passing `nil` to `didFinishTransition(to:)` switches to fallback header scrolling for non-scrollable pages while preserving the current header position.
```swift
final class PagesViewController: UIPageViewController, UIPageViewControllerDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
    }

    func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
        guard let headerViewController else { return }
        let scrollViews = pendingViewControllers.compactMap { $0.contentScrollView(for: .top) }
        if !scrollViews.isEmpty {
            headerViewController.willTransition(to: scrollViews)
        }
    }

    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        guard let headerViewController else { return }
        guard completed else {
            headerViewController.didCancelTransition()
            return
        }
        headerViewController.didFinishTransition(to: viewControllers?.first?.contentScrollView(for: .top))
    }
}
```

### Using SwiftUI Views
Use `setHeaderBannerView(_:)`, `setHeaderContentView(_:)`, and `setHeaderPaletteView(_:)` to embed SwiftUI views with safe-area padding handled automatically:
```swift
headerViewController.setHeaderBannerView(MyBannerView())
headerViewController.setHeaderContentView(MyProfileContentView())
headerViewController.setHeaderPaletteView(MyPaletteView())
```
See `Example.swiftpm` for a concrete example.

## Example App
```sh
open Example.swiftpm
```

## Build / Test

```sh
xcodebuild -scheme Header -destination "platform=iOS Simulator,name=iPhone 17,OS=latest"
```

```sh
xcodebuild -scheme Header test -destination "platform=iOS Simulator,name=iPhone 17,OS=latest"
```

## License
MIT. See `LICENSE`.
