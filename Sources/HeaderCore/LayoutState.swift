public enum ScrollState: Equatable, Hashable, Sendable {
    case stretched(adjustedTopOffset: Double)
    case shrinking(adjustedTopOffset: Double, isContentViewOverlappingSafeArea: Bool)
    case pinned

    public init(
        adjustedTopOffset: Double,
        maxHeaderShift: Double,
        safeAreaTop: Double,
        contentViewTopOffset: Double
    ) {
        if adjustedTopOffset < 0 {
            self = .stretched(adjustedTopOffset: adjustedTopOffset)
        } else if maxHeaderShift <= 0 {
            self = .shrinking(
                adjustedTopOffset: adjustedTopOffset,
                isContentViewOverlappingSafeArea: adjustedTopOffset > 0
            )
        } else if adjustedTopOffset >= maxHeaderShift {
            self = .pinned
        } else {
            let isOverlapping = adjustedTopOffset >= (contentViewTopOffset - safeAreaTop)
            self = .shrinking(
                adjustedTopOffset: adjustedTopOffset,
                isContentViewOverlappingSafeArea: isOverlapping
            )
        }
    }
}

public struct LayoutMetrics: Equatable, Hashable, Sendable {
    public let width: Double
    public let bannerHeight: Double
    public let contentHeight: Double
    public let paletteHeight: Double

    public init(
        width: Double,
        bannerHeight: Double,
        contentHeight: Double,
        paletteHeight: Double
    ) {
        self.width = width
        self.bannerHeight = bannerHeight
        self.contentHeight = contentHeight
        self.paletteHeight = paletteHeight
    }

    public var totalHeight: Double {
        bannerHeight + contentHeight + paletteHeight
    }

    public func isApproximatelyEqual(to other: LayoutMetrics, tolerance: Double = 0.5) -> Bool {
        abs(bannerHeight - other.bannerHeight) <= tolerance
            && abs(contentHeight - other.contentHeight) <= tolerance
            && abs(paletteHeight - other.paletteHeight) <= tolerance
    }
}

public struct HeaderLayout: Equatable, Hashable, Sendable {
    public let state: ScrollState
    public let headerEffectiveHeight: Double
    public let maxHeaderShift: Double
    public let topConstant: Double
    public let bottomConstant: Double

    public static func calculate(
        contentOffsetY: Double,
        adjustedContentInsetTop: Double,
        inset: Double,
        minimumHeaderHeight: Double,
        headerHeight: Double,
        safeAreaTop: Double,
        contentViewTopOffset: Double
    ) -> HeaderLayout {
        let headerBaseHeight = headerHeight + safeAreaTop + inset
        let headerEffectiveHeight = max(headerBaseHeight, safeAreaTop + minimumHeaderHeight)
        let adjustedTopOffset = contentOffsetY + adjustedContentInsetTop
        let maxHeaderShift = max(0, headerEffectiveHeight - (safeAreaTop + minimumHeaderHeight))
        let state = ScrollState(
            adjustedTopOffset: adjustedTopOffset,
            maxHeaderShift: maxHeaderShift,
            safeAreaTop: safeAreaTop,
            contentViewTopOffset: contentViewTopOffset
        )

        let topConstant: Double
        let bottomConstant: Double
        switch state {
        case .stretched(let offset):
            topConstant = 0
            bottomConstant = headerEffectiveHeight - offset
        case .shrinking(let offset, _):
            let headerShift = min(offset, maxHeaderShift)
            topConstant = -headerShift
            bottomConstant = topConstant + headerEffectiveHeight
        case .pinned:
            topConstant = -maxHeaderShift
            bottomConstant = topConstant + headerEffectiveHeight
        }

        return HeaderLayout(
            state: state,
            headerEffectiveHeight: headerEffectiveHeight,
            maxHeaderShift: maxHeaderShift,
            topConstant: topConstant,
            bottomConstant: bottomConstant
        )
    }

    public static func initial(
        inset: Double,
        minimumHeaderHeight: Double,
        headerHeight: Double,
        safeAreaTop: Double
    ) -> (topConstant: Double, bottomConstant: Double) {
        let headerBaseHeight = headerHeight + safeAreaTop + inset
        let headerEffectiveHeight = max(headerBaseHeight, safeAreaTop + minimumHeaderHeight)
        return (topConstant: 0, bottomConstant: headerEffectiveHeight)
    }
}
