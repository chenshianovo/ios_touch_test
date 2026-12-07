import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let controller = TouchViewController()
        let window = TouchWindow(windowScene: windowScene)
        window.isMultipleTouchEnabled = true
        window.inspector = controller
        window.rootViewController = controller
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        (window as? TouchWindow)?.inspector?.pauseRecording()
    }
}

final class TouchWindow: UIWindow {
    weak var inspector: TouchViewController?

    override func sendEvent(_ event: UIEvent) {
        if event.type == .touches {
            inspector?.record(event, in: self)
        }
        super.sendEvent(event)
    }
}
