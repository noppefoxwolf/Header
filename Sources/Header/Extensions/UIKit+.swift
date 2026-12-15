public import UIKit

extension UIViewController {
    public var headerViewController: HeaderViewController? {
        var current = parent
        while let controller = current {
            if let headerViewController = controller as? HeaderViewController {
                return headerViewController
            }
            current = controller.parent
        }
        return nil
    }
}

extension UIScrollView {
    public func willMove(to headerViewController: HeaderViewController) {
        headerViewController.willTransition(to: [self])
    }
    
    public func didMove(to headerViewController: HeaderViewController) {
        headerViewController.didFinishTransition(to: self)
    }

    public func didCancelMove(to headerViewController: HeaderViewController) {
        headerViewController.didCancelTransition()
    }
}

extension Sequence where Element == UIScrollView {
    public func willMove(to headerViewController: HeaderViewController) {
        headerViewController.willTransition(to: Array(self))
    }
}
