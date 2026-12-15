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
    public func setHeaderBannerView<ContentView: View>(
        _ content: ContentView,
    ) {
        replaceHeaderHostingController(
            content,
            ignoreSafeAreaPadding: [.bottom],
            slot: .banner
        ) { [weak self] view in
            self?.headerView.bannerView = view
        }
    }
    
    public func setHeaderContentView<ContentView: View>(
        _ content: ContentView,
    ) {
        replaceHeaderHostingController(
            content,
            ignoreSafeAreaPadding: [.top, .bottom],
            slot: .content
        ) { [weak self] view in
            self?.headerView.contentView = view
        }
    }

    public func setHeaderPaletteView<ContentView: View>(
        _ content: ContentView,
    ) {
        replaceHeaderHostingController(
            content,
            ignoreSafeAreaPadding: [.top, .bottom],
            slot: .palette
        ) { [weak self] view in
            self?.headerView.paletteView = view
        }
    }

    private func replaceHeaderHostingController<ContentView: View>(
        _ content: ContentView,
        ignoreSafeAreaPadding: Edge.Set,
        slot: HeaderSlot,
        assignView: (UIView) -> Void
    ) {
        detachHeaderHostingController(for: slot)

        let hostingController = UIHostingController(
            rootView: LayoutAttributesView(
                rootView: content,
                ignoreSafeAreaPadding: ignoreSafeAreaPadding
            ).environment(layoutAttributes)
        )
        hostingController.safeAreaRegions = []
        hostingController.sizingOptions = .intrinsicContentSize
        hostingController.view.backgroundColor = .clear
        addChild(hostingController)
        hostedHeaderControllers[slot] = hostingController
        assignView(hostingController.view!)
        hostingController.didMove(toParent: self)
    }

    func detachHeaderHostingController(for slot: HeaderSlot) {
        guard let existing = hostedHeaderControllers.removeValue(forKey: slot) else { return }
        existing.willMove(toParent: nil)
        existing.viewIfLoaded?.removeFromSuperview()
        existing.removeFromParent()
    }

    func detachHeaderHostingController(matching subview: UIView) {
        guard let slot = hostedHeaderControllers.first(where: { $0.value.viewIfLoaded === subview })?.key else {
            return
        }
        detachHeaderHostingController(for: slot)
    }
}
