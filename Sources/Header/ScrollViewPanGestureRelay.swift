import UIKit

@MainActor
final class ScrollViewPanGestureRelay {
    private weak var panGestureProxy: UIPanGestureRecognizer?
    private weak var originalScrollView: UIScrollView?

    @MainActor deinit {
        restorePanGestureProxy()
    }

    func updatePanGestureProxy(for scrollView: UIScrollView, in containerView: UIView) {
        // Allow dragging from the header by attaching the scroll view's pan gesture to the container.
        if let panGestureProxy, panGestureProxy !== scrollView.panGestureRecognizer {
            restorePanGestureProxy()
        }
        let panGestureRecognizer = scrollView.panGestureRecognizer
        if panGestureRecognizer.view !== containerView {
            containerView.addGestureRecognizer(panGestureRecognizer)
        }
        panGestureProxy = panGestureRecognizer
        originalScrollView = scrollView
    }

    func cleanupOrphanedPanGestureIfNeeded() {
        if panGestureProxy != nil, originalScrollView == nil {
            restorePanGestureProxy()
        }
    }

    func restorePanGestureProxy() {
        guard let panGestureProxy else { return }
        if let originalScrollView {
            if panGestureProxy.view !== originalScrollView {
                panGestureProxy.view?.removeGestureRecognizer(panGestureProxy)
                originalScrollView.addGestureRecognizer(panGestureProxy)
            }
        } else {
            panGestureProxy.view?.removeGestureRecognizer(panGestureProxy)
        }
        self.panGestureProxy = nil
        self.originalScrollView = nil
    }
}
