import UIKit
public import SwiftUI

enum HeaderSlot: Hashable {
    case banner
    case content
    case palette
}

@MainActor
@Observable
final class LayoutAttributes {
    var safeAreaPadding: EdgeInsets = .init(.zero)

    func setSafeAreaInsets(
        top: CGFloat,
        leading: CGFloat,
        bottom: CGFloat,
        trailing: CGFloat
    ) {
        let newPadding = EdgeInsets(
            top: top,
            leading: leading,
            bottom: bottom,
            trailing: trailing
        )
        guard safeAreaPadding != newPadding else { return }
        safeAreaPadding = newPadding
    }
}

// workaround: safeAreaRegionsを有効にするとレイアウトでクラッシュするので、自前で送り込む
struct LayoutAttributesView<ContentView: View>: View {
    let rootView: ContentView
    
    @Environment(LayoutAttributes.self)
    var layoutAttributes: LayoutAttributes
    
    let ignoreSafeAreaPadding: Edge.Set
    
    init(rootView: ContentView, ignoreSafeAreaPadding: Edge.Set) {
        self.rootView = rootView
        self.ignoreSafeAreaPadding = ignoreSafeAreaPadding
    }
    
    // workaround: ignoreSafeArea(.bottom)を使うとimageのレイアウトがズレるのでここで無効化する
    var body: some View {
        rootView
            .safeAreaPadding(.top, ignoreSafeAreaPadding.contains(.top) ? 0 : layoutAttributes.safeAreaPadding.top)
            .safeAreaPadding(.leading, ignoreSafeAreaPadding.contains(.leading) ? 0 : layoutAttributes.safeAreaPadding.leading)
            .safeAreaPadding(.bottom, ignoreSafeAreaPadding.contains(.bottom) ? 0 : layoutAttributes.safeAreaPadding.bottom)
            .safeAreaPadding(.trailing, ignoreSafeAreaPadding.contains(.trailing) ? 0 : layoutAttributes.safeAreaPadding.trailing)
    }
}

extension HeaderViewController {
    /// Hosts a SwiftUI view in the banner slot with top and horizontal safe-area padding applied automatically, or clears the slot when `nil`.
    public func setHeaderBannerView<ContentView: View>(
        _ content: ContentView?
    ) {
        guard let content else {
            setHeaderBanner(nil)
            return
        }
        setHeaderBanner(
            makeHostingController(content, ignoreSafeAreaPadding: [.bottom])
        )
    }

    /// Hosts an `EmptyView` in the banner slot, or clears the slot when `nil`.
    public func setHeaderBannerView(_ content: EmptyView?) {
        guard let content else {
            setHeaderBanner(nil)
            return
        }
        setHeaderBanner(
            makeHostingController(content, ignoreSafeAreaPadding: [.bottom])
        )
    }
    
    /// Hosts a SwiftUI view in the content slot with horizontal safe-area padding applied automatically, or clears the slot when `nil`.
    public func setHeaderContentView<ContentView: View>(
        _ content: ContentView?
    ) {
        guard let content else {
            setHeaderContent(nil)
            return
        }
        setHeaderContent(
            makeHostingController(content, ignoreSafeAreaPadding: [.top, .bottom])
        )
    }

    /// Hosts an `EmptyView` in the content slot, or clears the slot when `nil`.
    public func setHeaderContentView(_ content: EmptyView?) {
        guard let content else {
            setHeaderContent(nil)
            return
        }
        setHeaderContent(
            makeHostingController(content, ignoreSafeAreaPadding: [.top, .bottom])
        )
    }

    /// Hosts a SwiftUI view in the palette slot with horizontal safe-area padding applied automatically, or clears the slot when `nil`.
    public func setHeaderPaletteView<ContentView: View>(
        _ content: ContentView?
    ) {
        guard let content else {
            setHeaderPalette(nil)
            return
        }
        setHeaderPalette(
            makeHostingController(content, ignoreSafeAreaPadding: [.top, .bottom])
        )
    }

    /// Hosts an `EmptyView` in the palette slot, or clears the slot when `nil`.
    public func setHeaderPaletteView(_ content: EmptyView?) {
        guard let content else {
            setHeaderPalette(nil)
            return
        }
        setHeaderPalette(
            makeHostingController(content, ignoreSafeAreaPadding: [.top, .bottom])
        )
    }

    private func makeHostingController<ContentView: View>(
        _ content: ContentView,
        ignoreSafeAreaPadding: Edge.Set,
        tracksDynamicHeight: Bool = true
    ) -> UIHostingController<some View> {
        let hostingController = HeaderHostingController(
            rootView: LayoutAttributesView(
                rootView: content,
                ignoreSafeAreaPadding: ignoreSafeAreaPadding
            ).environment(layoutAttributes)
        )
        hostingController.safeAreaRegions = []
        hostingController.sizingOptions = .intrinsicContentSize
        hostingController.view.backgroundColor = .clear
        if tracksDynamicHeight {
            hostingController.onViewDidLayoutSubviews = { [weak self] in
                guard let self, !self.headerView.isStretched else { return }
                self.headerView.setNeedsLayout()
            }
        }
        return hostingController
    }
}

private final class HeaderHostingController<Content: View>: UIHostingController<Content> {
    var onViewDidLayoutSubviews: (() -> Void)?

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        onViewDidLayoutSubviews?()
    }
}
