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
    /// Hosts a SwiftUI view in the banner slot with safe-area padding applied automatically.
    public func setHeaderBannerView<ContentView: View>(
        _ content: ContentView
    ) {
        setHeaderBanner(
            makeHostingController(content, ignoreSafeAreaPadding: [.bottom])
        )
    }
    
    /// Hosts a SwiftUI view in the content slot with horizontal safe-area padding applied automatically.
    public func setHeaderContentView<ContentView: View>(
        _ content: ContentView
    ) {
        setHeaderContent(
            makeHostingController(content, ignoreSafeAreaPadding: [.top, .bottom])
        )
    }

    /// Hosts a SwiftUI view in the palette slot with horizontal safe-area padding applied automatically.
    public func setHeaderPaletteView<ContentView: View>(
        _ content: ContentView
    ) {
        setHeaderPalette(
            makeHostingController(content, ignoreSafeAreaPadding: [.top, .bottom])
        )
    }

    private func makeHostingController<ContentView: View>(
        _ content: ContentView,
        ignoreSafeAreaPadding: Edge.Set
    ) -> UIHostingController<some View> {
        let hostingController = UIHostingController(
            rootView: LayoutAttributesView(
                rootView: content,
                ignoreSafeAreaPadding: ignoreSafeAreaPadding
            ).environment(layoutAttributes)
        )
        hostingController.safeAreaRegions = []
        hostingController.sizingOptions = .intrinsicContentSize
        hostingController.view.backgroundColor = .clear
        return hostingController
    }
}
