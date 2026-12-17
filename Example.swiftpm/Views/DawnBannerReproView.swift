import SwiftUI
import UIKit

@available(iOS 26.0, *)
@MainActor
final class DawnBannerBackgroundView: UIBackgroundExtensionView {
    private var topConstraint: NSLayoutConstraint?

    override var contentView: UIView? {
        didSet {
            if let contentView {
                contentView.translatesAutoresizingMaskIntoConstraints = false
                contentView.clipsToBounds = true
                automaticallyPlacesContentView = false
                let constraint = contentView.topAnchor.constraint(
                    equalTo: topAnchor,
                    constant: statusBarHeight
                )
                topConstraint = constraint
                NSLayoutConstraint.activate([
                    constraint,
                    bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
                    contentView.leadingAnchor.constraint(equalTo: leadingAnchor),
                    trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                ])
            }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateTopConstraintIfNeeded()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateTopConstraintIfNeeded()
    }

    override func layoutSubviews() {
        updateTopConstraintIfNeeded()
        super.layoutSubviews()
    }

    private var statusBarHeight: CGFloat {
        window?.windowScene?.statusBarManager?.statusBarFrame.height ?? 0
    }

    private func updateTopConstraintIfNeeded() {
        let height = statusBarHeight
        guard let topConstraint, topConstraint.constant != height else { return }
        topConstraint.constant = height
    }
}

struct DawnCroppedBannerView: View {
    let imageStyle: HeaderBannerView.ImageStyle
    let aspectRatio = CGSize(width: 3, height: 1)

    var body: some View {
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                Image(imageStyle.resource)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
    }
}
