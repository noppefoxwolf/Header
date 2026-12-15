import UIKit
import Combine

extension UIScrollView {
    func fixContentOffset(_ targetContentOffset: CGPoint) -> AnyCancellable {
        publisher(for: \.contentOffset)
            .sink { [weak self] contentOffset in
                guard let self else { return }
                let dx = abs(contentOffset.x - targetContentOffset.x)
                let dy = abs(contentOffset.y - targetContentOffset.y)
                if dx > 0.5 || dy > 0.5 {
                    self.contentOffset = targetContentOffset
                }
            }
    }
}
