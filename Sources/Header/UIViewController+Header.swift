public import UIKit

extension UIViewController {
    /// The nearest ancestor ``HeaderViewController`` in the view controller hierarchy, if any.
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
