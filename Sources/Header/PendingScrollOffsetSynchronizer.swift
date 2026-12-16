import Combine
internal import HeaderCore
import UIKit

@MainActor
final class PendingScrollOffsetSynchronizer {
    private static let maxResyncAttemptsPerScrollView = 3

    private var pendingContentOffsetCancellables = Set<AnyCancellable>()
    private var currentSynchronization: PendingOffsetSync?
    private var resyncAttempts: [ObjectIdentifier: Int] = [:]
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

        let synchronization = makeSynchronization(from: activeScrollView)
        currentSynchronization = synchronization
        resyncAttempts.removeAll(keepingCapacity: true)

        for pendingScrollView in pendingScrollViews where pendingScrollView !== activeScrollView {
            applySynchronization(synchronization, to: pendingScrollView)
        }
    }

    func startObservingPendingScrollOffsets(_ pendingScrollViews: [UIScrollView]) {
        stopObservingPendingScrollOffsets()
        let currentActive = activeScrollView()
        for pendingScrollView in pendingScrollViews where pendingScrollView !== currentActive {
            pendingScrollView.publisher(for: \.contentOffset)
                .dropFirst()
                .removeDuplicates()
                .sink { [weak self, weak pendingScrollView] _ in
                    guard let self, let pendingScrollView else { return }
                    guard !self.isSynchronizingPendingOffsets else { return }
                    let identifier = ObjectIdentifier(pendingScrollView)
                    let attempts = self.resyncAttempts[identifier, default: 0]
                    guard attempts < Self.maxResyncAttemptsPerScrollView else { return }
                    let synchronization: PendingOffsetSync
                    if let active = self.activeScrollView() {
                        synchronization = self.makeSynchronization(from: active)
                        self.currentSynchronization = synchronization
                    } else if let existing = self.currentSynchronization {
                        synchronization = existing
                    } else {
                        return
                    }
                    self.resyncAttempts[identifier] = attempts + 1
                    self.isSynchronizingPendingOffsets = true
                    defer { self.isSynchronizingPendingOffsets = false }
                    self.applySynchronization(synchronization, to: pendingScrollView)
                }
                .store(in: &pendingContentOffsetCancellables)
        }
    }

    func stopObservingPendingScrollOffsets() {
        pendingContentOffsetCancellables.forEach { $0.cancel() }
        pendingContentOffsetCancellables.removeAll(keepingCapacity: true)
        currentSynchronization = nil
        resyncAttempts.removeAll(keepingCapacity: true)
    }

    private func makeSynchronization(from activeScrollView: UIScrollView) -> PendingOffsetSync {
        PendingOffsetSync(
            currentOffsetY: Double(activeScrollView.contentOffset.y),
            minimumHeaderHeight: Double(minimumHeaderHeight()),
            safeAreaTop: Double(safeAreaTop())
        )
    }

    private func applySynchronization(_ synchronization: PendingOffsetSync, to scrollView: UIScrollView) {
        guard let targetOffsetY = synchronization.targetOffsetY(
            forPendingOffsetY: Double(scrollView.contentOffset.y)
        ), targetOffsetY.isFinite, scrollView.contentOffset.x.isFinite else {
            return
        }
        let targetY = CGFloat(targetOffsetY)
        if abs(scrollView.contentOffset.y - targetY) > 0.5 {
            scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: targetY)
        }
    }
}
