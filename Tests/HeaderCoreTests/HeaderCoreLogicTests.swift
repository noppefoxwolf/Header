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
        #expect(initial == .shrinking(isContentViewOverlappingSafeArea: false))

        let scrolled = ScrollState(
            adjustedTopOffset: 10,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(scrolled == .pinned)
        #expect(scrolled.isContentViewOverlappingSafeArea == true)

        let stretched = ScrollState(
            adjustedTopOffset: -20,
            maxHeaderShift: 0,
            safeAreaTop: 59,
            contentViewTopOffset: 0
        )
        #expect(stretched == .stretched)
    }

    @Test
    func scrollStateTransitionsAcrossStretchedShrinkingAndPinned() {
        let stretched = ScrollState(
            adjustedTopOffset: -10,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(stretched == .stretched)

        let beforeOverlap = ScrollState(
            adjustedTopOffset: 0,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(beforeOverlap == .shrinking(isContentViewOverlappingSafeArea: false))

        let overlapping = ScrollState(
            adjustedTopOffset: 70,
            maxHeaderShift: 200,
            safeAreaTop: 50,
            contentViewTopOffset: 120
        )
        #expect(overlapping == .shrinking(isContentViewOverlappingSafeArea: true))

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
        let stretched = HeaderLayout.calculate(
            contentOffsetY: -394,
            adjustedContentInsetTop: 364,
            inset: -59,
            minimumHeaderHeight: 44,
            headerHeight: 364,
            safeAreaTop: 59,
            contentViewTopOffset: 120
        )
        #expect(stretched.state == .stretched)
        #expect(stretched.adjustedTopOffset == -30)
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
        #expect(shrinking.state == .shrinking(isContentViewOverlappingSafeArea: true))
        #expect(shrinking.adjustedTopOffset == 100)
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

    @Test
    func fallbackScrollMetricsMatchExactTallHeaderCollapseRange() {
        let metrics = FallbackScrollMetrics.calculate(
            viewportHeight: 844,
            inset: -59,
            minimumHeaderHeight: 34,
            headerHeight: 1400,
            safeAreaTop: 59
        )
        #expect(metrics.contentInsetTop == 1400)
        #expect(metrics.contentHeight == 751)
        #expect(metrics.maxHeaderShift == 1307)

        // At resting offset (-1400), adjustedTopOffset == 0; at max offset (contentHeight - viewportHeight = -93), adjustedTopOffset == maxHeaderShift.
        let minOffsetY = -metrics.contentInsetTop
        let maxOffsetY = metrics.contentHeight - 844
        #expect(minOffsetY + metrics.contentInsetTop == 0)
        #expect(maxOffsetY + metrics.contentInsetTop == metrics.maxHeaderShift)
    }

    @Test
    func fallbackScrollMetricsPreservesScrollProgressAcrossHeightChanges() {
        let updated = FallbackScrollMetrics.calculate(
            viewportHeight: 844,
            inset: -59,
            minimumHeaderHeight: 34,
            headerHeight: 1200,
            safeAreaTop: 59
        )
        // Initial setup (previousInsetTop == 0) starts at resting offset (-1200).
        #expect(updated.preservedOffsetY(previousOffsetY: 0, previousInsetTop: 0, isUserInteracting: false) == -1200)

        // Previously scrolled 500pt down on a 1400pt header (offsetY = -900, insetTop = 1400) -> preserves 500pt progress (-700 on 1200pt header).
        #expect(updated.preservedOffsetY(previousOffsetY: -900, previousInsetTop: 1400, isUserInteracting: false) == -700)

        // Previously scrolled past the new maxHeaderShift -> clamps to pinned offset (-93).
        #expect(updated.preservedOffsetY(previousOffsetY: -93, previousInsetTop: 1400, isUserInteracting: false) == -93)

        // Tall header exceeding the viewport keeps top additional safe area at minimumHeaderHeight and translates downward.
        let tallTopInset = FallbackScrollMetrics.nonScrollableTopAdditionalSafeAreaInset(
            headerHeight: 1400,
            inset: -59,
            minimumHeaderHeight: 34,
            safeAreaTop: 59,
            viewportHeight: 844,
            safeAreaBottom: 34
        )
        #expect(tallTopInset == 34)
        #expect(FallbackScrollMetrics.nonScrollableContentTranslationY(headerBottomConstant: 1400, topAdditionalSafeAreaInset: tallTopInset, safeAreaTop: 59) == 1307)
        #expect(FallbackScrollMetrics.nonScrollableContentTranslationY(headerBottomConstant: 500, topAdditionalSafeAreaInset: tallTopInset, safeAreaTop: 59) == 407)
        #expect(FallbackScrollMetrics.nonScrollableContentTranslationY(headerBottomConstant: 93, topAdditionalSafeAreaInset: tallTopInset, safeAreaTop: 59) == 0)

        // Normal header fitting within the viewport keeps the same top additional safe area as scrollable tabs (avoiding safe-area jumps on mixed-tab transitions).
        let normalTopInset = FallbackScrollMetrics.nonScrollableTopAdditionalSafeAreaInset(
            headerHeight: 364,
            inset: -59,
            minimumHeaderHeight: 34,
            safeAreaTop: 59,
            viewportHeight: 844,
            safeAreaBottom: 34
        )
        #expect(normalTopInset == 305)
        #expect(FallbackScrollMetrics.nonScrollableContentTranslationY(headerBottomConstant: 364, topAdditionalSafeAreaInset: normalTopInset, safeAreaTop: 59) == 0)
        #expect(FallbackScrollMetrics.nonScrollableContentTranslationY(headerBottomConstant: 93, topAdditionalSafeAreaInset: normalTopInset, safeAreaTop: 59) == -271)
    }

    @Test
    func scrollStateIsContentViewOverlappingSafeAreaMatchesCollapsedStates() {
        #expect(ScrollState.stretched.isContentViewOverlappingSafeArea == false)
        #expect(ScrollState.shrinking(isContentViewOverlappingSafeArea: false).isContentViewOverlappingSafeArea == false)
        #expect(ScrollState.shrinking(isContentViewOverlappingSafeArea: true).isContentViewOverlappingSafeArea == true)
        #expect(ScrollState.pinned.isContentViewOverlappingSafeArea == true)
    }

    @Test
    func fallbackScrollMetricsPreservesNegativeOffsetWhileUserIsInteracting() {
        let metrics = FallbackScrollMetrics.calculate(
            viewportHeight: 844,
            inset: -59,
            minimumHeaderHeight: 34,
            headerHeight: 300,
            safeAreaTop: 59
        )
        // Stretched by 40pt (adjustedTopOffset = -40) is preserved during active interaction, clamped to 0 otherwise.
        #expect(metrics.preservedOffsetY(previousOffsetY: -340, previousInsetTop: 300, isUserInteracting: true) == -340)
        #expect(metrics.preservedOffsetY(previousOffsetY: -340, previousInsetTop: 300, isUserInteracting: false) == -300)
        // Bottom over-scroll past maxHeaderShift (207 -> offset -93) is also preserved during active interaction, clamped otherwise.
        #expect(metrics.preservedOffsetY(previousOffsetY: -50, previousInsetTop: 300, isUserInteracting: true) == -50)
        #expect(metrics.preservedOffsetY(previousOffsetY: -50, previousInsetTop: 300, isUserInteracting: false) == -93)
    }
}
