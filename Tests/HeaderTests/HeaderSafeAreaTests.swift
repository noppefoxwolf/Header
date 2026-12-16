import SwiftUI
import Testing
import UIKit
@testable import Header

@Suite
@MainActor
struct HeaderSafeAreaTests {

    @Test
    func horizontalSafeAreaUsesViewSafeAreaInsets() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 768))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        let baseInsets = window.safeAreaInsets
        headerVC.additionalSafeAreaInsets = UIEdgeInsets(top: 44, left: 64, bottom: 0, right: 32)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.layoutAttributes.safeAreaPadding.top == baseInsets.top)
        #expect(headerVC.layoutAttributes.safeAreaPadding.leading == baseInsets.left + 64)
        #expect(headerVC.layoutAttributes.safeAreaPadding.trailing == baseInsets.right + 32)

        headerVC.additionalSafeAreaInsets = .zero
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.layoutAttributes.safeAreaPadding.leading == baseInsets.left)
        #expect(headerVC.layoutAttributes.safeAreaPadding.trailing == baseInsets.right)
    }

    @Test
    func horizontalSafeAreaRespectsRightToLeftLayoutDirection() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1024, height: 768))
        window.rootViewController = headerVC
        window.makeKeyAndVisible()

        let baseInsets = window.safeAreaInsets
        headerVC.view.semanticContentAttribute = .forceRightToLeft
        headerVC.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 80)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.layoutAttributes.safeAreaPadding.leading == baseInsets.right + 80)
        #expect(headerVC.layoutAttributes.safeAreaPadding.trailing == baseInsets.left + 20)
    }

    @Test
    func modalSheetOffsetEliminatesTopSafeAreaPadding() {
        let rootVC = UIViewController()
        let headerVC = HeaderViewController(rootViewController: rootVC)

        let containerVC = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = containerVC
        window.makeKeyAndVisible()

        // Embed headerVC shifted down inside the window (simulating a pageSheet / formSheet modal).
        containerVC.addChild(headerVC)
        headerVC.view.frame = CGRect(x: 0, y: 80, width: 390, height: 764)
        containerVC.view.addSubview(headerVC.view)
        headerVC.didMove(toParent: containerVC)
        headerVC.view.setNeedsLayout()
        headerVC.view.layoutIfNeeded()

        #expect(headerVC.layoutAttributes.safeAreaPadding.top == 0)
    }
}
