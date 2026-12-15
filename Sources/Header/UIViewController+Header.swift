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
