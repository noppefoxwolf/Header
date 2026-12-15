import HeaderCore
import UIKit

@MainActor
final class HeaderViewLayoutCoordinator {
    struct LayoutState {
        let state: HeaderScrollState
        let headerEffectiveHeight: CGFloat
        let maxHeaderShift: CGFloat
        let topConstant: CGFloat
        let bottomConstant: CGFloat
    }

    typealias HeaderScrollState = HeaderCore.ScrollState

    private let headerTopConstraint: NSLayoutConstraint
    private let headerBottomConstraint: NSLayoutConstraint

    init(
        headerTopConstraint: NSLayoutConstraint,
        headerBottomConstraint: NSLayoutConstraint,
    ) {
        self.headerTopConstraint = headerTopConstraint
        self.headerBottomConstraint = headerBottomConstraint
    }

    func calculateLayoutState(
        for scrollView: UIScrollView,
        inset: CGFloat,
        minimumHeaderHeight: CGFloat,
        headerHeight: CGFloat,
        safeAreaTop: CGFloat,
        contentViewTopOffset: CGFloat
    ) -> LayoutState {
        let layout = HeaderLayout.calculate(
            contentOffsetY: Double(scrollView.contentOffset.y),
            adjustedContentInsetTop: Double(scrollView.adjustedContentInset.top),
            inset: Double(inset),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            headerHeight: Double(headerHeight),
            safeAreaTop: Double(safeAreaTop),
            contentViewTopOffset: Double(contentViewTopOffset)
        )
        return LayoutState(
            state: layout.state,
            headerEffectiveHeight: CGFloat(layout.headerEffectiveHeight),
            maxHeaderShift: CGFloat(layout.maxHeaderShift),
            topConstant: CGFloat(layout.topConstant),
            bottomConstant: CGFloat(layout.bottomConstant)
        )
    }

    func applyLayout(_ layoutState: LayoutState) {
        updateHeaderConstants(
            top: layoutState.topConstant,
            bottom: layoutState.bottomConstant
        )
    }

    private func updateHeaderConstants(top: CGFloat, bottom: CGFloat) {
        if headerTopConstraint.constant != top {
            headerTopConstraint.constant = top
        }
        if headerBottomConstraint.constant != bottom {
            headerBottomConstraint.constant = bottom
        }
    }
}
