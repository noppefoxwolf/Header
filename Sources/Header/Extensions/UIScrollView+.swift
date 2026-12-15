import UIKit
import Combine

extension UIScrollView {
    func fixContentOffset(_ targetContentOffset: CGPoint) -> AnyCancellable {
        guard targetContentOffset.x.isFinite, targetContentOffset.y.isFinite else {
            return AnyCancellable {}
        }
        var isAdjusting = false
        return publisher(for: \.contentOffset)
            .sink { [weak self] contentOffset in
                guard let self, !isAdjusting else { return }
                let dx = abs(contentOffset.x - targetContentOffset.x)
                let dy = abs(contentOffset.y - targetContentOffset.y)
                if dx > 0.5 || dy > 0.5 {
                    isAdjusting = true
                    defer { isAdjusting = false }
                    self.contentOffset = targetContentOffset
                }
            }
    }
}
