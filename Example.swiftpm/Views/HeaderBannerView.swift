import SwiftUI

struct HeaderBannerView: View {
    let imageStyle: ImageStyle

    var body: some View {
        backgroundExtendsImage
    }
    
    @ViewBuilder
    var backgroundExtendsImage: some View {
        if #available(iOS 26.0, *) {
            image
                .backgroundExtensionEffect()
        } else {
            image
                .ignoresSafeArea(.container, edges: .top)
        }
    }
    
    var image: some View {
        Image(imageStyle.resource)
            .resizable()
            .scaledToFill()
            .clipped()
    }

    enum ImageStyle: Equatable {
        case landscape
        case square

        var resource: ImageResource {
            switch self {
            case .landscape:
                return .landscape
            case .square:
                return .square
            }
        }
    }
}
