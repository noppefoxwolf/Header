public enum ScrollState: Equatable, Hashable, Sendable {
    case stretched
    case shrinking(isContentViewOverlappingSafeArea: Bool)
    case pinned

    public var isContentViewOverlappingSafeArea: Bool {
        switch self {
        case .shrinking(true), .pinned:
            return true
        case .stretched, .shrinking(false):
            return false
        }
    }

    public init(
        adjustedTopOffset: Double,
        maxHeaderShift: Double,
        safeAreaTop: Double,
        contentViewTopOffset: Double
    ) {
        if adjustedTopOffset < -0.001 {
            self = .stretched
        } else if maxHeaderShift <= 0 {
            self = adjustedTopOffset > 0.001 ? .pinned : .shrinking(isContentViewOverlappingSafeArea: false)
        } else if adjustedTopOffset >= maxHeaderShift {
            self = .pinned
        } else {
            let clampedOffset = max(0, adjustedTopOffset)
            let isOverlapping = clampedOffset >= (contentViewTopOffset - safeAreaTop)
            self = .shrinking(isContentViewOverlappingSafeArea: isOverlapping)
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
    public let adjustedTopOffset: Double
    public let headerEffectiveHeight: Double
    public let maxHeaderShift: Double
    public let topConstant: Double
    public let bottomConstant: Double

    public static func calculate(
        contentOffsetY: Double,
        adjustedContentInsetTop: Double,
        minimumHeaderHeight: Double,
        headerHeight: Double,
        safeAreaTop: Double,
        contentViewTopOffset: Double
    ) -> HeaderLayout {
        let headerEffectiveHeight = max(headerHeight, safeAreaTop + minimumHeaderHeight)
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
        case .stretched:
            topConstant = 0
            bottomConstant = headerEffectiveHeight - adjustedTopOffset
        case .shrinking:
            let headerShift = min(adjustedTopOffset, maxHeaderShift)
            topConstant = -headerShift
            bottomConstant = topConstant + headerEffectiveHeight
        case .pinned:
            topConstant = -maxHeaderShift
            bottomConstant = topConstant + headerEffectiveHeight
        }

        return HeaderLayout(
            state: state,
            adjustedTopOffset: adjustedTopOffset,
            headerEffectiveHeight: headerEffectiveHeight,
            maxHeaderShift: maxHeaderShift,
            topConstant: topConstant,
            bottomConstant: bottomConstant
        )
    }

    public static func initial(
        minimumHeaderHeight: Double,
        headerHeight: Double,
        safeAreaTop: Double
    ) -> (topConstant: Double, bottomConstant: Double) {
        let headerEffectiveHeight = max(headerHeight, safeAreaTop + minimumHeaderHeight)
        return (topConstant: 0, bottomConstant: headerEffectiveHeight)
    }
}

public struct FallbackScrollMetrics: Equatable, Hashable, Sendable {
    public let contentInsetTop: Double
    public let contentHeight: Double
    public let maxHeaderShift: Double

    public static func calculate(
        viewportHeight: Double,
        minimumHeaderHeight: Double,
        headerHeight: Double,
        safeAreaTop: Double
    ) -> FallbackScrollMetrics {
        let headerEffectiveHeight = max(headerHeight, safeAreaTop + minimumHeaderHeight)
        let maxHeaderShift = max(0, headerEffectiveHeight - (safeAreaTop + minimumHeaderHeight))
        let contentHeight = max(0, viewportHeight - (safeAreaTop + minimumHeaderHeight))
        return FallbackScrollMetrics(
            contentInsetTop: headerEffectiveHeight,
            contentHeight: contentHeight,
            maxHeaderShift: maxHeaderShift
        )
    }

    public func preservedOffsetY(
        previousOffsetY: Double,
        previousInsetTop: Double,
        isUserInteracting: Bool
    ) -> Double {
        let previousAdjustedTopOffset = previousInsetTop > 0
            ? previousOffsetY + previousInsetTop
            : 0
        let targetAdjustedTopOffset: Double
        if isUserInteracting {
            targetAdjustedTopOffset = previousAdjustedTopOffset
        } else {
            targetAdjustedTopOffset = min(max(0, previousAdjustedTopOffset), maxHeaderShift)
        }
        return targetAdjustedTopOffset - contentInsetTop
    }
}

/// Computes how non-scrollable content beneath the header absorbs the visible header height:
/// first via additional top safe-area inset up to the usable viewport height, and then via vertical translation for any overflow.
public struct NonScrollableLayout: Equatable, Hashable, Sendable {
    public let safeAreaExtraTop: Double
    public let overflowTranslationY: Double

    public static func calculate(
        headerBottomConstant: Double,
        viewportHeight: Double,
        minimumHeaderHeight: Double,
        safeAreaTop: Double,
        safeAreaBottom: Double
    ) -> NonScrollableLayout {
        let desiredExtraTop = max(0, headerBottomConstant - safeAreaTop - minimumHeaderHeight)
        let maxUsableTop = max(0, viewportHeight - safeAreaTop - safeAreaBottom - minimumHeaderHeight)
        let safeAreaExtraTop = min(desiredExtraTop, maxUsableTop)
        let overflowTranslationY = max(0, desiredExtraTop - safeAreaExtraTop)
        return NonScrollableLayout(
            safeAreaExtraTop: safeAreaExtraTop,
            overflowTranslationY: overflowTranslationY
        )
    }

    public func rootTopAdditionalSafeAreaInset(minimumHeaderHeight: Double) -> Double {
        max(0, minimumHeaderHeight) + safeAreaExtraTop
    }
}
