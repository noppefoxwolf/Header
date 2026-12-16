internal import HeaderCore
import UIKit

@MainActor
final class FallbackScrollCoordinator {
    enum OffsetBehavior {
        case preserveCurrent
        case match(UIScrollView)
        case reset
    }

    let scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.backgroundColor = .clear
        scrollView.isUserInteractionEnabled = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.alwaysBounceHorizontal = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.scrollsToTop = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        return scrollView
    }()

    private(set) var isUpdatingMetrics = false

    func install(in containerView: UIView) {
        guard scrollView.superview == nil else { return }
        containerView.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: containerView.topAnchor),
            containerView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
        ])
    }

    func setActive(_ isActive: Bool) {
        scrollView.scrollsToTop = isActive
    }

    func updateMetrics(
        viewportSize: CGSize,
        inset: CGFloat,
        minimumHeaderHeight: CGFloat,
        headerHeight: CGFloat,
        safeAreaTop: CGFloat,
        offsetBehavior: OffsetBehavior
    ) {
        let metrics = FallbackScrollMetrics.calculate(
            viewportHeight: Double(viewportSize.height),
            inset: Double(inset),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            headerHeight: Double(headerHeight),
            safeAreaTop: Double(safeAreaTop)
        )
        let targetInsetTop = CGFloat(metrics.contentInsetTop)
        let targetContentSize = CGSize(
            width: viewportSize.width,
            height: CGFloat(metrics.contentHeight)
        )
        let insetChanged = abs(scrollView.contentInset.top - targetInsetTop) > 0.5
        let sizeChanged = abs(scrollView.contentSize.width - targetContentSize.width) > 0.5
            || abs(scrollView.contentSize.height - targetContentSize.height) > 0.5

        let isUserInteracting = scrollView.isDragging || scrollView.isDecelerating
        let targetOffsetY: CGFloat
        switch offsetBehavior {
        case .preserveCurrent:
            guard insetChanged || sizeChanged else { return }
            if isUserInteracting, !insetChanged {
                isUpdatingMetrics = true
                defer { isUpdatingMetrics = false }
                scrollView.contentSize = targetContentSize
                return
            }
            targetOffsetY = CGFloat(
                metrics.preservedOffsetY(
                    previousOffsetY: Double(scrollView.contentOffset.y),
                    previousInsetTop: Double(scrollView.contentInset.top),
                    isUserInteracting: isUserInteracting
                )
            )
        case .match(let sourceScrollView):
            targetOffsetY = CGFloat(
                metrics.preservedOffsetY(
                    previousOffsetY: Double(sourceScrollView.contentOffset.y),
                    previousInsetTop: Double(sourceScrollView.adjustedContentInset.top),
                    isUserInteracting: false
                )
            )
        case .reset:
            targetOffsetY = -targetInsetTop
        }

        isUpdatingMetrics = true
        defer { isUpdatingMetrics = false }

        if insetChanged {
            scrollView.contentInset = UIEdgeInsets(top: targetInsetTop, left: 0, bottom: 0, right: 0)
        }
        if sizeChanged {
            scrollView.contentSize = targetContentSize
        }
        if abs(scrollView.contentOffset.y - targetOffsetY) > 0.5 {
            scrollView.contentOffset = CGPoint(x: 0, y: targetOffsetY)
        }
    }
}
