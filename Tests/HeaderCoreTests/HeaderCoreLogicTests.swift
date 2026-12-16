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
    func headerLayoutInitialRespectsMinimumSafeAreaFloor() {
        let normal = HeaderLayout.initial(
            minimumHeaderHeight: 44,
            headerHeight: 364,
            safeAreaTop: 59
        )
        #expect(normal.topConstant == 0)
        #expect(normal.bottomConstant == 364)

        let compact = HeaderLayout.initial(
            minimumHeaderHeight: 44,
            headerHeight: 44,
            safeAreaTop: 59
        )
        #expect(compact.topConstant == 0)
        #expect(compact.bottomConstant == 103)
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
                safeAreaTop: 59,
                minimumHeaderHeight: 44
            ) == 44
        )
        #expect(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: 0,
                safeAreaTop: 59,
                minimumHeaderHeight: 0
            ) == 0
        )
        #expect(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: 364,
                safeAreaTop: 59,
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
    func pendingOffsetSyncForActiveScrollViewHandlesFallbackOverflowTranslation() {
        let normal = PendingOffsetSync.forActiveScrollView(
            currentOffsetY: -250,
            minimumHeaderHeight: 44,
            safeAreaTop: 59,
            fallbackOverflowTranslationY: 0
        )
        #expect(normal == .matchCurrent(offsetY: -250))

        let overflowing = PendingOffsetSync.forActiveScrollView(
            currentOffsetY: -1400,
            minimumHeaderHeight: 44,
            safeAreaTop: 59,
            fallbackOverflowTranslationY: 320
        )
        #expect(overflowing == .matchCurrent(offsetY: -103))
    }

    @Test
    func pendingOffsetSyncForFallbackToExternalTransitionSkipsOnlyRestingInitialAttachment() {
        let restingInitial = PendingOffsetSync.forFallbackToExternalTransition(
            fallbackOffsetY: -364,
            fallbackInsetTop: 364,
            allowsInitialExternalAttachment: true,
            minimumHeaderHeight: 44,
            safeAreaTop: 59
        )
        #expect(restingInitial == nil)

        let scrolledInitial = PendingOffsetSync.forFallbackToExternalTransition(
            fallbackOffsetY: -200,
            fallbackInsetTop: 364,
            allowsInitialExternalAttachment: true,
            minimumHeaderHeight: 44,
            safeAreaTop: 59
        )
        #expect(scrolledInitial == .matchCurrent(offsetY: -200))

        let restingPageSwitch = PendingOffsetSync.forFallbackToExternalTransition(
            fallbackOffsetY: -364,
            fallbackInsetTop: 364,
            allowsInitialExternalAttachment: false,
            minimumHeaderHeight: 44,
            safeAreaTop: 59
        )
        #expect(restingPageSwitch == .matchCurrent(offsetY: -364))

        let pinnedPageSwitch = PendingOffsetSync.forFallbackToExternalTransition(
            fallbackOffsetY: -93,
            fallbackInsetTop: 364,
            allowsInitialExternalAttachment: false,
            minimumHeaderHeight: 34,
            safeAreaTop: 59
        )
        #expect(pinnedPageSwitch == .clamp(minimumOffsetY: -93))
    }

    @Test
    func fallbackScrollMetricsMatchExactTallHeaderCollapseRange() {
        let metrics = FallbackScrollMetrics.calculate(
            viewportHeight: 844,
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
    }

    @Test
    func nonScrollableLayoutSplitsSafeAreaAndOverflowTranslation() {
        // Normal header fits within usable viewport height -> absorbed entirely by safeAreaExtraTop.
        let normal = NonScrollableLayout.calculate(
            headerBottomConstant: 364,
            viewportHeight: 844,
            minimumHeaderHeight: 44,
            safeAreaTop: 59,
            safeAreaBottom: 34
        )
        #expect(normal.safeAreaExtraTop == 261)
        #expect(normal.overflowTranslationY == 0)
        #expect(normal.rootTopAdditionalSafeAreaInset(minimumHeaderHeight: 44) == 305)

        // Tall header exceeds usable viewport height (844 - 59 - 34 - 34 = 717) -> overflow spills into translation.
        let tall = NonScrollableLayout.calculate(
            headerBottomConstant: 1400,
            viewportHeight: 844,
            minimumHeaderHeight: 34,
            safeAreaTop: 59,
            safeAreaBottom: 34
        )
        #expect(tall.safeAreaExtraTop == 717)
        #expect(tall.overflowTranslationY == 590)
        #expect(tall.rootTopAdditionalSafeAreaInset(minimumHeaderHeight: 34) == 751)

        // Pinned header -> neither extra safe area nor overflow translation.
        let pinned = NonScrollableLayout.calculate(
            headerBottomConstant: 93,
            viewportHeight: 844,
            minimumHeaderHeight: 34,
            safeAreaTop: 59,
            safeAreaBottom: 34
        )
        #expect(pinned.safeAreaExtraTop == 0)
        #expect(pinned.overflowTranslationY == 0)
        #expect(pinned.rootTopAdditionalSafeAreaInset(minimumHeaderHeight: -10) == 0)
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
