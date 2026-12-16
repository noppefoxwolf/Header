internal import HeaderCore
import UIKit

@MainActor
final class HeaderViewLayoutCoordinator {
    private let headerTopConstraint: NSLayoutConstraint
    private let headerBottomConstraint: NSLayoutConstraint

    init(
        headerTopConstraint: NSLayoutConstraint,
        headerBottomConstraint: NSLayoutConstraint
    ) {
        self.headerTopConstraint = headerTopConstraint
        self.headerBottomConstraint = headerBottomConstraint
    }

    func applyInitialLayout(
        inset: CGFloat,
        minimumHeaderHeight: CGFloat,
        headerHeight: CGFloat,
        safeAreaTop: CGFloat
    ) {
        let initial = HeaderLayout.initial(
            inset: Double(inset),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            headerHeight: Double(headerHeight),
            safeAreaTop: Double(safeAreaTop)
        )
        updateHeaderConstants(
            top: CGFloat(initial.topConstant),
            bottom: CGFloat(initial.bottomConstant)
        )
    }

    @discardableResult
    func applyLayout(
        for scrollView: UIScrollView,
        inset: CGFloat,
        minimumHeaderHeight: CGFloat,
        headerHeight: CGFloat,
        safeAreaTop: CGFloat,
        contentViewTopOffset: CGFloat
    ) -> HeaderCore.ScrollState {
        let layout = HeaderLayout.calculate(
            contentOffsetY: Double(scrollView.contentOffset.y),
            adjustedContentInsetTop: Double(scrollView.adjustedContentInset.top),
            inset: Double(inset),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            headerHeight: Double(headerHeight),
            safeAreaTop: Double(safeAreaTop),
            contentViewTopOffset: Double(contentViewTopOffset)
        )
        updateHeaderConstants(
            top: CGFloat(layout.topConstant),
            bottom: CGFloat(layout.bottomConstant)
        )
        return layout.state
    }

    private func updateHeaderConstants(top: CGFloat, bottom: CGFloat) {
        guard top.isFinite, bottom.isFinite else { return }
        if headerTopConstraint.constant != top {
            headerTopConstraint.constant = top
        }
        if headerBottomConstraint.constant != bottom {
            headerBottomConstraint.constant = bottom
        }
    }
}
