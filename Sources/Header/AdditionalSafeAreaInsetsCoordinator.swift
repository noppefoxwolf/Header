import Combine
internal import HeaderCore
import UIKit

@MainActor
final class AdditionalSafeAreaInsetsCoordinator {
    private struct ObservedScrollView {
        weak var scrollView: UIScrollView?
        var cancellable: AnyCancellable
        var appliedBottomInset: CGFloat
    }

    private var observedScrollViews: [ObjectIdentifier: ObservedScrollView] = [:]
    private weak var rootViewController: UIViewController?
    private let inset: () -> CGFloat
    private let headerViewHeight: () -> CGFloat
    private let minimumHeaderHeight: () -> CGFloat
    private let availableHeight: () -> CGFloat
    private let topInsetOverride: () -> CGFloat?

    init(
        rootViewController: UIViewController,
        inset: @escaping () -> CGFloat,
        headerViewHeight: @escaping () -> CGFloat,
        minimumHeaderHeight: @escaping () -> CGFloat,
        availableHeight: @escaping () -> CGFloat,
        topInsetOverride: @escaping () -> CGFloat? = { nil }
    ) {
        self.rootViewController = rootViewController
        self.inset = inset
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
            updateBottomInset(for: scrollView, id: id)
        }

        applyTopInset()
    }

    func refresh() {
        for (id, entry) in observedScrollViews {
            guard let scrollView = entry.scrollView else {
                removeObservedScrollView(for: id)
                continue
            }
            updateBottomInset(for: scrollView, id: id)
        }
        applyTopInset()
    }

    private func startObserving(_ scrollView: UIScrollView) {
        let id = ObjectIdentifier(scrollView)
        let cancellable = scrollView.publisher(for: \.contentSize)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self, weak scrollView] _ in
                guard let self, let scrollView else { return }
                self.updateBottomInset(for: scrollView, id: id)
            }
        observedScrollViews[id] = ObservedScrollView(
            scrollView: scrollView,
            cancellable: cancellable,
            appliedBottomInset: 0
        )
    }

    private func removeObservedScrollView(for id: ObjectIdentifier) {
        guard let entry = observedScrollViews.removeValue(forKey: id) else { return }
        entry.cancellable.cancel()
        if let scrollView = entry.scrollView, entry.appliedBottomInset > 0 {
            var updatedInset = scrollView.contentInset
            updatedInset.bottom = max(0, updatedInset.bottom - entry.appliedBottomInset)
            scrollView.contentInset = updatedInset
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
        let topInset = topInsetOverride() ?? CGFloat(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: Double(headerViewHeight()),
                inset: Double(inset()),
                minimumHeaderHeight: Double(minimumHeaderHeight())
            )
        )
        var updatedInsets = rootViewController.additionalSafeAreaInsets
        if abs(updatedInsets.top - topInset) > 0.5 {
            updatedInsets.top = topInset
            rootViewController.additionalSafeAreaInsets = updatedInsets
        }
    }
}
