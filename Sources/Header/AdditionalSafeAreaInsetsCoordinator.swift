import Combine
internal import HeaderCore
import UIKit

@MainActor
final class AdditionalSafeAreaInsetsCoordinator {
    private var contentSizeCancellables: [ObjectIdentifier: AnyCancellable] = [:]
    private var contentHeights: [ObjectIdentifier: CGFloat] = [:]
    private var currentBottomInsetValue: CGFloat = 0
    private weak var rootViewController: UIViewController?
    private let inset: () -> CGFloat
    private let headerViewHeight: () -> CGFloat
    private let minimumHeaderHeight: () -> CGFloat
    private let availableHeight: () -> CGFloat
    private let topInsetOverride: () -> CGFloat?

    var currentBottomInset: CGFloat {
        currentBottomInsetValue
    }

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
        contentSizeCancellables.values.forEach { $0.cancel() }
    }

    func updateObservedScrollViews(_ scrollViews: [UIScrollView]) {
        let identifiers = Set(scrollViews.map { ObjectIdentifier($0) })
        let removedIds = contentSizeCancellables.keys.filter { !identifiers.contains($0) }
        for id in removedIds {
            contentSizeCancellables[id]?.cancel()
            contentSizeCancellables.removeValue(forKey: id)
            contentHeights.removeValue(forKey: id)
        }

        for scrollView in scrollViews {
            let id = ObjectIdentifier(scrollView)
            if contentSizeCancellables[id] == nil {
                startObserving(scrollView)
            } else {
                contentHeights[id] = scrollView.contentSize.height
            }
        }

        recalculateBottomInset()
        applyInsets()
    }

    func refresh() {
        recalculateBottomInset()
        applyInsets()
    }

    private func startObserving(_ scrollView: UIScrollView) {
        let id = ObjectIdentifier(scrollView)
        contentHeights[id] = scrollView.contentSize.height
        contentSizeCancellables[id] = scrollView.publisher(for: \.contentSize)
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self, weak scrollView] contentSize in
                guard let self, scrollView != nil else { return }
                self.contentHeights[id] = contentSize.height
                if self.recalculateBottomInset() {
                    self.applyInsets()
                }
            }
    }

    @discardableResult
    private func recalculateBottomInset() -> Bool {
        let maxInset = CGFloat(
            InsetCalculation.bottomAdditionalSafeAreaInset(
                availableHeight: Double(availableHeight()),
                contentHeights: contentHeights.values.map(Double.init)
            )
        )
        guard maxInset != currentBottomInsetValue else { return false }
        currentBottomInsetValue = maxInset
        return true
    }

    private func applyInsets() {
        guard let rootViewController else { return }
        let topInset = topInsetOverride() ?? CGFloat(
            InsetCalculation.topAdditionalSafeAreaInset(
                headerHeight: Double(headerViewHeight()),
                inset: Double(inset()),
                minimumHeaderHeight: Double(minimumHeaderHeight())
            )
        )
        let bottomInset = currentBottomInsetValue
        var updatedInsets = rootViewController.additionalSafeAreaInsets
        if abs(updatedInsets.top - topInset) > 0.5 || abs(updatedInsets.bottom - bottomInset) > 0.5 {
            updatedInsets.top = topInset
            updatedInsets.bottom = bottomInset
            rootViewController.additionalSafeAreaInsets = updatedInsets
        }
    }
}
