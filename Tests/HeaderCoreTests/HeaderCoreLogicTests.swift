import Testing
import HeaderCore

@Suite
struct HeaderCoreLogicTests {

    @Test
    func scrollStateHandlesMaxHeaderShiftZero() {
        let initial = ScrollState(
            adjustedTopOffset: 0,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(initial == .shrinking(adjustedTopOffset: 0, isContentViewOverlappingSafeArea: false))

        let scrolled = ScrollState(
            adjustedTopOffset: 10,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(scrolled == .shrinking(adjustedTopOffset: 10, isContentViewOverlappingSafeArea: true))

        let stretched = ScrollState(
            adjustedTopOffset: -20,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(stretched == .stretched(adjustedTopOffset: -20))
    }

    @Test
    func scrollStateTransitionsAcrossStretchedShrinkingAndPinned() {
        let stretched = ScrollState(
            adjustedTopOffset: -10,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(stretched == .stretched(adjustedTopOffset: -10))

        let beforeOverlap = ScrollState(
            adjustedTopOffset: 0,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(beforeOverlap == .shrinking(adjustedTopOffset: 0, isContentViewOverlappingSafeArea: false))

        let overlapping = ScrollState(
            adjustedTopOffset: 70,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(overlapping == .shrinking(adjustedTopOffset: 70, isContentViewOverlappingSafeArea: true))

        let pinned = ScrollState(
            adjustedTopOffset: 200,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(pinned == .pinned)
    }

    @Test
    func headerLayoutCalculatesConstraintsForAllStates() {
        // headerHeight=364, safeAreaTop=59, inset=-59, minimumHeaderHeight=44
        // headerEffectiveHeight = max(364, 103) = 364, maxHeaderShift = 261
        let stretched = HeaderLayout.calculate(
            contentOffsetY: -394,
            adjustedContentInsetTop: 364,
            inset: -59,
            minimumHeaderHeight: 44,
            headerHeight: 364,
            safeAreaTop: 59,
            contentViewTopOffset: 120
        )
        #expect(stretched.state == .stretched(adjustedTopOffset: -30))
        #expect(stretched.topConstant == 0)
        #expect(stretched.bottomConstant == 394)

        let shrinking = HeaderLayout.calculate(
            contentOffsetY: -264,
            adjustedContentInsetTop: 364,
            inset: -59,
            minimumHeaderHeight: 44,
            headerHeight: 364,
            safeAreaTop: 59,
            contentViewTopOffset: 120
        )
        #expect(shrinking.state == .shrinking(adjustedTopOffset: 100, isContentViewOverlappingSafeArea: true))
        #expect(shrinking.topConstant == -100)
        #expect(shrinking.bottomConstant == 264)

        let pinned = HeaderLayout.calculate(
            contentOffsetY: 0,
            adjustedContentInsetTop: 364,
            inset: -59,
            minimumHeaderHeight: 44,
            headerHeight: 364,
            safeAreaTop: 59,
            contentViewTopOffset: 120
        )
        #expect(pinned.state == .pinned)
        #expect(pinned.topConstant == -261)
        #expect(pinned.bottomConstant == 103)
    }

    @Test
    func layoutMetricsDetectsComponentChangesEvenWhenTotalMatches() {
        let before = LayoutMetrics(width: 390, bannerHeight: 120, contentHeight: 100, paletteHeight: 44)
        let shifted = LayoutMetrics(width: 390, bannerHeight: 100, contentHeight: 120, paletteHeight: 44)
        let withinTolerance = LayoutMetrics(width: 390, bannerHeight: 120.3, contentHeight: 99.8, paletteHeight: 44)

        #expect(before.totalHeight == shifted.totalHeight)
        #expect(!before.isApproximatelyEqual(to: shifted))
        #expect(before.isApproximatelyEqual(to: withinTolerance))
    }

    @Test
    func insetCalculationClampsTopAndCompensatesShortContent() {
        #expect(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: 44,
                inset: -59,
                minimumHeaderHeight: 44
            ) == 44
        )
        #expect(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: 0,
                inset: -59,
                minimumHeaderHeight: 0
            ) == 0
        )
        #expect(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: 364,
                inset: -59,
                minimumHeaderHeight: 44
            ) == 305
        )

        #expect(
            InsetCalculation.bottomAdditionalSafeAreaInset(
                availableHeight: 600,
                contentHeights: [200, 500]
            ) == 400
        )
        #expect(
            InsetCalculation.bottomAdditionalSafeAreaInset(
                availableHeight: 600,
                contentHeights: [800]
            ) == 0
        )
    }

    @Test
    func modalAwareVerticalSafeAreaAdjustsForSheetOffset() {
        let fullScreen = InsetCalculation.modalAwareVerticalSafeArea(
            windowTopInset: 59,
            windowBottomInset: 34,
            viewMinYInWindow: 0,
            viewMaxYInWindow: 844,
            windowHeight: 844
        )
        #expect(fullScreen.top == 59)
        #expect(fullScreen.bottom == 34)

        let pageSheet = InsetCalculation.modalAwareVerticalSafeArea(
            windowTopInset: 59,
            windowBottomInset: 34,
            viewMinYInWindow: 64,
            viewMaxYInWindow: 844,
            windowHeight: 844
        )
        #expect(pageSheet.top == 0)
        #expect(pageSheet.bottom == 34)
    }

    @Test
    func pendingOffsetSyncMatchesStretchedAndClampsPinned() {
        let stretchedSync = PendingOffsetSync(
            currentOffsetY: -200,
            minimumHeaderHeight: 44,
            safeAreaTop: 50
        )
        #expect(stretchedSync == .matchCurrent(offsetY: -200))
        #expect(stretchedSync.targetOffsetY(forPendingOffsetY: 0) == -200)

        let pinnedSync = PendingOffsetSync(
            currentOffsetY: 100,
            minimumHeaderHeight: 44,
            safeAreaTop: 50
        )
        #expect(pinnedSync == .clamp(minimumOffsetY: -94))
        #expect(pinnedSync.targetOffsetY(forPendingOffsetY: -180) == -94)
        #expect(pinnedSync.targetOffsetY(forPendingOffsetY: 20) == nil)
    }
}
