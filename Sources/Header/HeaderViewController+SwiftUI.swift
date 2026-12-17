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

// Workaround: Enabling `UIHostingController.safeAreaRegions` causes layout crashes in header slots,
// so safe-area insets are injected manually through the environment instead.
struct LayoutAttributesView<ContentView: View>: View {
    let rootView: ContentView
    
    @Environment(LayoutAttributes.self)
    var layoutAttributes: LayoutAttributes
    
    let ignoreSafeAreaPadding: Edge.Set
    
    init(rootView: ContentView, ignoreSafeAreaPadding: Edge.Set) {
        self.rootView = rootView
        self.ignoreSafeAreaPadding = ignoreSafeAreaPadding
    }
    
    // Workaround: Using `.ignoresSafeArea(.bottom)` shifts image layout, so excluded edges are zeroed here.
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
            makeHostingController(content, ignoreSafeAreaPadding: [.bottom, .leading, .trailing])
        )
    }

    // Disambiguates `setHeaderBannerView(nil)` without requiring an explicit generic type.
    /// Hosts an `EmptyView` in the banner slot, or clears the slot when `nil`.
    public func setHeaderBannerView(_ content: EmptyView?) {
        guard let content else {
            setHeaderBanner(nil)
            return
        }
        setHeaderBanner(
            makeHostingController(content, ignoreSafeAreaPadding: [.bottom, .leading, .trailing])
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

    // Disambiguates `setHeaderContentView(nil)` without requiring an explicit generic type.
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

    // Disambiguates `setHeaderPaletteView(nil)` without requiring an explicit generic type.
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
        ignoreSafeAreaPadding: Edge.Set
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
        hostingController.onViewDidLayoutSubviews = { [weak self] in
            guard let self, !self.headerView.isStretched else { return }
            self.headerView.setNeedsLayout()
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
