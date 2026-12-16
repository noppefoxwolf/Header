import Combine
internal import HeaderCore
import UIKit

/// Coordinates `rootViewController.additionalSafeAreaInsets.top` alongside per-scroll-view top/bottom `contentInset`
/// compensation and resting-offset preservation.
@MainActor
final class AdditionalSafeAreaInsetsCoordinator {
    private struct ObservedScrollView {
        weak var scrollView: UIScrollView?
        var cancellables: Set<AnyCancellable>
        var appliedTopInset: CGFloat
        var appliedBottomInset: CGFloat
        var lastAdjustedTopInset: CGFloat
    }

    private var observedScrollViews: [ObjectIdentifier: ObservedScrollView] = [:]
    private weak var rootViewController: UIViewController?
    private let safeAreaTop: () -> CGFloat
    private let headerViewHeight: () -> CGFloat
    private let minimumHeaderHeight: () -> CGFloat
    private let availableHeight: () -> CGFloat
    private let topInsetOverride: () -> CGFloat?

    init(
        rootViewController: UIViewController,
        safeAreaTop: @escaping () -> CGFloat,
        headerViewHeight: @escaping () -> CGFloat,
        minimumHeaderHeight: @escaping () -> CGFloat,
        availableHeight: @escaping () -> CGFloat,
        topInsetOverride: @escaping () -> CGFloat? = { nil }
    ) {
        self.rootViewController = rootViewController
        self.safeAreaTop = safeAreaTop
        self.headerViewHeight = headerViewHeight
        self.minimumHeaderHeight = minimumHeaderHeight
        self.availableHeight = availableHeight
        self.topInsetOverride = topInsetOverride
    }

    @MainActor deinit {
        for id in Array(observedScrollViews.keys) {
            removeObservedScrollView(for: id)
        }
    }

    func updateObservedScrollViews(_ scrollViews: [UIScrollView]) {
        applyTopInset()

        let identifiers = Set(scrollViews.map { ObjectIdentifier($0) })
        let removedIds = observedScrollViews.keys.filter { !identifiers.contains($0) }
        for id in removedIds {
            removeObservedScrollView(for: id)
        }

        for scrollView in scrollViews {
            let id = ObjectIdentifier(scrollView)
            if observedScrollViews[id] == nil {
                startObserving(scrollView)
            }
            updateTopInset(for: scrollView, id: id)
            updateBottomInset(for: scrollView, id: id)
        }
    }

    func refresh() {
        applyTopInset()
        for (id, entry) in observedScrollViews {
            guard let scrollView = entry.scrollView else {
                removeObservedScrollView(for: id)
                continue
            }
            handleAdjustedContentInsetChange(for: scrollView, id: id)
            updateTopInset(for: scrollView, id: id)
            updateBottomInset(for: scrollView, id: id)
        }
    }

    private func startObserving(_ scrollView: UIScrollView) {
        let id = ObjectIdentifier(scrollView)
        var cancellables = Set<AnyCancellable>()
        scrollView.publisher(for: \.contentSize)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self, weak scrollView] _ in
                guard let self, let scrollView else { return }
                self.updateBottomInset(for: scrollView, id: id)
            }
            .store(in: &cancellables)
        observedScrollViews[id] = ObservedScrollView(
            scrollView: scrollView,
            cancellables: cancellables,
            appliedTopInset: 0,
            appliedBottomInset: 0,
            lastAdjustedTopInset: scrollView.adjustedContentInset.top
        )
    }

    private func handleAdjustedContentInsetChange(for scrollView: UIScrollView, id: ObjectIdentifier) {
        guard let previousAdjustedTop = observedScrollViews[id]?.lastAdjustedTopInset else { return }
        let newAdjustedTop = scrollView.adjustedContentInset.top
        observedScrollViews[id]?.lastAdjustedTopInset = newAdjustedTop
        guard newAdjustedTop > previousAdjustedTop + 0.5 else { return }
        guard !scrollView.isDragging, !scrollView.isDecelerating else { return }
        if abs(scrollView.contentOffset.y + previousAdjustedTop) <= 1.0 {
            let newOffsetY = -newAdjustedTop
            if newOffsetY.isFinite, scrollView.contentOffset.x.isFinite {
                scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: newOffsetY)
            }
        }
    }

    private func removeObservedScrollView(for id: ObjectIdentifier) {
        guard let entry = observedScrollViews.removeValue(forKey: id) else { return }
        entry.cancellables.forEach { $0.cancel() }
        if let scrollView = entry.scrollView {
            var updatedInset = scrollView.contentInset
            var changed = false
            if entry.appliedTopInset > 0 {
                updatedInset.top = max(0, updatedInset.top - entry.appliedTopInset)
                changed = true
            }
            if entry.appliedBottomInset > 0 {
                updatedInset.bottom = max(0, updatedInset.bottom - entry.appliedBottomInset)
                changed = true
            }
            if changed {
                scrollView.contentInset = updatedInset
            }
        }
    }

    private func updateTopInset(for scrollView: UIScrollView, id: ObjectIdentifier) {
        guard let currentApplied = observedScrollViews[id]?.appliedTopInset else { return }
        let fullTopInset = CGFloat(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: Double(headerViewHeight()),
                safeAreaTop: Double(safeAreaTop()),
                minimumHeaderHeight: Double(minimumHeaderHeight())
            )
        )
        let baseTopInset = topInsetOverride() ?? max(0, minimumHeaderHeight())
        let targetTopInset = max(0, fullTopInset - baseTopInset)
        let delta = targetTopInset - currentApplied
        guard abs(delta) > 0.5 else { return }

        let previousAdjustedTop = scrollView.adjustedContentInset.top
        let wasAtTop = abs(scrollView.contentOffset.y + previousAdjustedTop) <= 1.0
            || (currentApplied == 0 && abs(scrollView.contentOffset.y) <= 1.0)

        var updatedInset = scrollView.contentInset
        updatedInset.top = max(0, updatedInset.top + delta)
        scrollView.contentInset = updatedInset
        observedScrollViews[id]?.appliedTopInset = targetTopInset
        observedScrollViews[id]?.lastAdjustedTopInset = scrollView.adjustedContentInset.top

        if wasAtTop, delta > 0, !scrollView.isDragging, !scrollView.isDecelerating {
            let newOffsetY = -scrollView.adjustedContentInset.top
            if newOffsetY.isFinite, scrollView.contentOffset.x.isFinite {
                scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: newOffsetY)
            }
        }
    }

    private func updateBottomInset(for scrollView: UIScrollView, id: ObjectIdentifier) {
        guard let currentApplied = observedScrollViews[id]?.appliedBottomInset else { return }
        let targetBottomInset = CGFloat(
            InsetCalculation.bottomAdditionalSafeAreaInset(
                availableHeight: Double(availableHeight()),
                contentHeights: [Double(scrollView.contentSize.height)]
            )
        )
        let delta = targetBottomInset - currentApplied
        guard abs(delta) > 0.5 else { return }

        var updatedInset = scrollView.contentInset
        updatedInset.bottom = max(0, updatedInset.bottom + delta)
        scrollView.contentInset = updatedInset
        observedScrollViews[id]?.appliedBottomInset = targetBottomInset
    }

    private func applyTopInset() {
        guard let rootViewController else { return }
        let topInset = topInsetOverride() ?? max(0, minimumHeaderHeight())
        var updatedInsets = rootViewController.additionalSafeAreaInsets
        if abs(updatedInsets.top - topInset) > 0.5 {
            updatedInsets.top = topInset
            rootViewController.additionalSafeAreaInsets = updatedInsets
        }
    }
}
