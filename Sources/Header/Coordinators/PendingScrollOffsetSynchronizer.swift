import Combine
import HeaderCore
import UIKit

@MainActor
final class PendingScrollOffsetSynchronizer {
    private struct WeakScrollViewBox {
        weak var scrollView: UIScrollView?
    }

    private var pendingContentOffsetCancellables = Set<AnyCancellable>()
    private var pendingContentOffsetFixCancellables = Set<AnyCancellable>()
    private var isSynchronizingPendingOffsets = false

    private let activeScrollView: () -> UIScrollView?
    private let minimumHeaderHeight: () -> CGFloat
    private let safeAreaTop: () -> CGFloat

    init(
        activeScrollView: @escaping () -> UIScrollView?,
        minimumHeaderHeight: @escaping () -> CGFloat,
        safeAreaTop: @escaping () -> CGFloat
    ) {
        self.activeScrollView = activeScrollView
        self.minimumHeaderHeight = minimumHeaderHeight
        self.safeAreaTop = safeAreaTop
    }

    func synchronizePendingScrollOffsets(_ pendingScrollViews: [UIScrollView]) {
        guard let activeScrollView = activeScrollView() else { return }
        isSynchronizingPendingOffsets = true
        defer { isSynchronizingPendingOffsets = false }
        resetPendingContentOffsetFixes()

        let synchronization = PendingOffsetSync(
            currentOffsetY: Double(activeScrollView.contentOffset.y),
            minimumHeaderHeight: Double(minimumHeaderHeight()),
            safeAreaTop: Double(safeAreaTop())
        )

        for pendingScrollView in pendingScrollViews {
            guard let targetOffsetY = synchronization.targetOffsetY(
                forPendingOffsetY: Double(pendingScrollView.contentOffset.y)
            ) else {
                continue
            }
            let targetContentOffset = CGPoint(
                x: pendingScrollView.contentOffset.x,
                y: CGFloat(targetOffsetY)
            )
            pendingContentOffsetFixCancellables.insert(
                pendingScrollView.fixContentOffset(targetContentOffset)
            )
        }
    }

    func startObservingPendingScrollOffsets(_ pendingScrollViews: [UIScrollView]) {
        stopObservingPendingScrollOffsets()
        let weakBoxes = pendingScrollViews.map { WeakScrollViewBox(scrollView: $0) }
        for pendingScrollView in pendingScrollViews {
            pendingScrollView.publisher(for: \.contentOffset)
                .dropFirst()
                .removeDuplicates()
                .sink { [weak self, weak pendingScrollView] _ in
                    guard let self, pendingScrollView != nil else { return }
                    guard !self.isSynchronizingPendingOffsets else { return }
                    let liveScrollViews = weakBoxes.compactMap(\.scrollView)
                    guard !liveScrollViews.isEmpty else { return }
                    self.synchronizePendingScrollOffsets(liveScrollViews)
                }
                .store(in: &pendingContentOffsetCancellables)
        }
    }

    func stopObservingPendingScrollOffsets() {
        pendingContentOffsetCancellables.forEach { $0.cancel() }
        pendingContentOffsetCancellables.removeAll(keepingCapacity: true)
        resetPendingContentOffsetFixes()
    }

    private func resetPendingContentOffsetFixes() {
        pendingContentOffsetFixCancellables.forEach { $0.cancel() }
        pendingContentOffsetFixCancellables.removeAll(keepingCapacity: true)
    }
}
