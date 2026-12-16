public enum InsetCalculation {
    public static func topAdditionalSafeAreaInset(
        headerHeight: Double,
        safeAreaTop: Double,
        minimumHeaderHeight: Double
    ) -> Double {
        max(max(0, minimumHeaderHeight), headerHeight - safeAreaTop)
    }

    public static func bottomAdditionalSafeAreaInset(
        availableHeight: Double,
        contentHeights: [Double]
    ) -> Double {
        let targetHeight = max(0, availableHeight)
        return contentHeights
            .map { max(0, targetHeight - $0) }
            .max() ?? 0
    }

    public static func modalAwareVerticalSafeArea(
        windowTopInset: Double,
        windowBottomInset: Double,
        viewMinYInWindow: Double,
        viewMaxYInWindow: Double,
        windowHeight: Double
    ) -> (top: Double, bottom: Double) {
        let top = max(0, windowTopInset - max(0, viewMinYInWindow))
        let bottom = max(0, windowBottomInset - max(0, windowHeight - viewMaxYInWindow))
        return (top: top, bottom: bottom)
    }
}
