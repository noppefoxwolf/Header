import Combine
internal import HeaderCore
import UIKit

@MainActor
final class PendingScrollOffsetSynchronizer {
    private var pendingContentOffsetCancellables = Set<AnyCancellable>()
    private var targetOffsets: [ObjectIdentifier: CGFloat] = [:]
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

    @MainActor deinit {
        stopObservingPendingScrollOffsets()
    }

    func synchronizePendingScrollOffsets(_ pendingScrollViews: [UIScrollView]) {
        guard let activeScrollView = activeScrollView() else { return }
        isSynchronizingPendingOffsets = true
        defer { isSynchronizingPendingOffsets = false }

        targetOffsets.removeAll(keepingCapacity: true)

        let synchronization = PendingOffsetSync(
            currentOffsetY: Double(activeScrollView.contentOffset.y),
            minimumHeaderHeight: Double(minimumHeaderHeight()),
            safeAreaTop: Double(safeAreaTop())
        )

        for pendingScrollView in pendingScrollViews {
            guard let targetOffsetY = synchronization.targetOffsetY(
                forPendingOffsetY: Double(pendingScrollView.contentOffset.y)
            ), targetOffsetY.isFinite else {
                continue
            }
            let targetY = CGFloat(targetOffsetY)
            targetOffsets[ObjectIdentifier(pendingScrollView)] = targetY
            applyTargetOffsetIfNeeded(targetY, to: pendingScrollView)
        }
    }

    func startObservingPendingScrollOffsets(_ pendingScrollViews: [UIScrollView]) {
        stopObservingPendingScrollOffsets()
        for pendingScrollView in pendingScrollViews {
            let id = ObjectIdentifier(pendingScrollView)
            pendingScrollView.publisher(for: \.contentOffset)
                .dropFirst()
                .removeDuplicates()
                .sink { [weak self, weak pendingScrollView] _ in
                    guard let self, let pendingScrollView else { return }
                    guard !self.isSynchronizingPendingOffsets else { return }
                    guard let targetY = self.targetOffsets[id] else { return }
                    self.isSynchronizingPendingOffsets = true
                    defer { self.isSynchronizingPendingOffsets = false }
                    self.applyTargetOffsetIfNeeded(targetY, to: pendingScrollView)
                }
                .store(in: &pendingContentOffsetCancellables)
        }
    }

    func stopObservingPendingScrollOffsets() {
        pendingContentOffsetCancellables.forEach { $0.cancel() }
        pendingContentOffsetCancellables.removeAll(keepingCapacity: true)
        targetOffsets.removeAll(keepingCapacity: true)
    }

    private func applyTargetOffsetIfNeeded(_ targetY: CGFloat, to scrollView: UIScrollView) {
        guard targetY.isFinite, scrollView.contentOffset.x.isFinite else { return }
        if abs(scrollView.contentOffset.y - targetY) > 0.5 {
            scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: targetY)
        }
    }
}
