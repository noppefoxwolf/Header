public enum PendingOffsetSync: Equatable, Hashable, Sendable {
    case matchCurrent(offsetY: Double)
    case clamp(minimumOffsetY: Double)

    public init(currentOffsetY: Double, minimumHeaderHeight: Double, safeAreaTop: Double) {
        let minimumOffsetY = -(minimumHeaderHeight + safeAreaTop)
        if currentOffsetY < minimumOffsetY {
            self = .matchCurrent(offsetY: currentOffsetY)
        } else {
            self = .clamp(minimumOffsetY: minimumOffsetY)
        }
    }

    /// Resolves a synchronization plan from an active scroll view.
    /// When the fallback view is translated downward due to a header taller than the viewport,
    /// incoming scrollable pages align to the pinned offset so they remain visible under the header.
    public static func forActiveScrollView(
        currentOffsetY: Double,
        minimumHeaderHeight: Double,
        safeAreaTop: Double,
        fallbackOverflowTranslationY: Double
    ) -> PendingOffsetSync {
        if fallbackOverflowTranslationY > 0.5 {
            return .matchCurrent(offsetY: -(minimumHeaderHeight + safeAreaTop))
        }
        return PendingOffsetSync(
            currentOffsetY: currentOffsetY,
            minimumHeaderHeight: minimumHeaderHeight,
            safeAreaTop: safeAreaTop
        )
    }

    /// Resolves a synchronization plan when switching from fallback scrolling to an external scroll view.
    /// Returns `nil` when attaching an initial external scroll view while the fallback scroll view is still resting at the top.
    public static func forFallbackToExternalTransition(
        fallbackOffsetY: Double,
        fallbackInsetTop: Double,
        allowsInitialExternalAttachment: Bool,
        minimumHeaderHeight: Double,
        safeAreaTop: Double
    ) -> PendingOffsetSync? {
        let isRestingAtTop = abs(fallbackOffsetY + fallbackInsetTop) <= 1.0
        if allowsInitialExternalAttachment && isRestingAtTop {
            return nil
        }
        return PendingOffsetSync(
            currentOffsetY: fallbackOffsetY,
            minimumHeaderHeight: minimumHeaderHeight,
            safeAreaTop: safeAreaTop
        )
    }

    public func targetOffsetY(forPendingOffsetY pendingOffsetY: Double) -> Double? {
        switch self {
        case .matchCurrent(let offsetY):
            return offsetY
        case .clamp(let minimumOffsetY):
            return pendingOffsetY < minimumOffsetY ? minimumOffsetY : nil
        }
    }
}
