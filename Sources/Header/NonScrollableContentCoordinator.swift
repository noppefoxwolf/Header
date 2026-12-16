internal import HeaderCore
import UIKit

/// Manages safe-area inset injection and overflow translation for non-scrollable content view controllers
/// during fallback scrolling and mixed scrollable/non-scrollable page transitions.
@MainActor
final class NonScrollableContentCoordinator {
    private struct WeakViewController {
        weak var value: UIViewController?
    }

    private weak var rootViewController: UIViewController?
    private weak var activeViewController: UIViewController?
    private var pendingViewControllers: [WeakViewController] = []
    private var injectedTopInsets: [ObjectIdentifier: (vc: WeakViewController, appliedTop: CGFloat)] = [:]

    init(rootViewController: UIViewController) {
        self.rootViewController = rootViewController
    }

    func setPendingViewControllers(_ viewControllers: [UIViewController]) {
        pendingViewControllers = viewControllers.map { WeakViewController(value: $0) }
    }

    func clearPendingViewControllers() {
        pendingViewControllers.removeAll(keepingCapacity: true)
    }

    func setActiveViewController(_ viewController: UIViewController?) {
        activeViewController = viewController
    }

    func usesRootSafeAreaOverride(isFallbackActive: Bool) -> Bool {
        guard isFallbackActive, let rootViewController else { return false }
        return activeViewController == nil || activeViewController === rootViewController
    }

    func rootTopInsetOverride(
        isFallbackActive: Bool,
        headerBottomConstant: CGFloat,
        viewportHeight: CGFloat,
        minimumHeaderHeight: CGFloat,
        safeAreaTop: CGFloat,
        safeAreaBottom: CGFloat
    ) -> CGFloat? {
        guard usesRootSafeAreaOverride(isFallbackActive: isFallbackActive) else {
            return nil
        }
        let layout = NonScrollableLayout.calculate(
            headerBottomConstant: Double(headerBottomConstant),
            viewportHeight: Double(viewportHeight),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            safeAreaTop: Double(safeAreaTop),
            safeAreaBottom: Double(safeAreaBottom)
        )
        return CGFloat(layout.rootTopAdditionalSafeAreaInset(minimumHeaderHeight: Double(minimumHeaderHeight)))
    }

    func applyLayout(
        isFallbackActive: Bool,
        headerBottomConstant: CGFloat,
        viewportHeight: CGFloat,
        minimumHeaderHeight: CGFloat,
        safeAreaTop: CGFloat,
        safeAreaBottom: CGFloat,
        onRootSafeAreaNeedsRefresh: () -> Void
    ) {
        guard let rootViewController else { return }
        let layout = NonScrollableLayout.calculate(
            headerBottomConstant: Double(headerBottomConstant),
            viewportHeight: Double(viewportHeight),
            minimumHeaderHeight: Double(minimumHeaderHeight),
            safeAreaTop: Double(safeAreaTop),
            safeAreaBottom: Double(safeAreaBottom)
        )
        let safeAreaExtraTop = CGFloat(layout.safeAreaExtraTop)
        let overflowTranslationY = CGFloat(layout.overflowTranslationY)

        var targetChildVCs: [ObjectIdentifier: UIViewController] = [:]
        for weakVC in pendingViewControllers {
            if let vc = weakVC.value, vc !== rootViewController {
                targetChildVCs[ObjectIdentifier(vc)] = vc
            }
        }
        if isFallbackActive,
           let activeVC = activeViewController,
           activeVC !== rootViewController {
            targetChildVCs[ObjectIdentifier(activeVC)] = activeVC
        }

        // Remove previously injected top insets from child view controllers that are no longer active or pending.
        for id in Array(injectedTopInsets.keys) where targetChildVCs[id] == nil {
            if let entry = injectedTopInsets.removeValue(forKey: id),
               let vc = entry.vc.value,
               entry.appliedTop > 0 {
                var insets = vc.additionalSafeAreaInsets
                insets.top = max(0, insets.top - entry.appliedTop)
                vc.additionalSafeAreaInsets = insets
            }
        }

        // Apply delta top safe-area insets to active or pending non-root child view controllers.
        for (id, vc) in targetChildVCs {
            let currentApplied = injectedTopInsets[id]?.appliedTop ?? 0
            let delta = safeAreaExtraTop - currentApplied
            if abs(delta) > 0.5 {
                var insets = vc.additionalSafeAreaInsets
                insets.top = max(0, insets.top + delta)
                vc.additionalSafeAreaInsets = insets
                injectedTopInsets[id] = (WeakViewController(value: vc), safeAreaExtraTop)
            }
        }

        if usesRootSafeAreaOverride(isFallbackActive: isFallbackActive) {
            onRootSafeAreaNeedsRefresh()
        }

        let targetTranslationY: CGFloat = isFallbackActive ? overflowTranslationY : 0
        if abs(rootViewController.view.transform.ty - targetTranslationY) > 0.5 ||
           (targetTranslationY == 0 && !rootViewController.view.transform.isIdentity) {
            rootViewController.view.transform = targetTranslationY == 0
                ? .identity
                : CGAffineTransform(translationX: 0, y: targetTranslationY)
        }
    }
}
