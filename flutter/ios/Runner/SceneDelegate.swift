import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    Notices.shared.open(connectionOptions.urlContexts)
    if let picked = connectionOptions.shortcutItem { Notices.shared.tapped(picked.type) }
  }

  /// An entry of the app icon's menu (`UIApplicationShortcutItems`), picked while the app is open.
  override func windowScene(
    _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    Notices.shared.tapped(shortcutItem.type)
    completionHandler(true)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    Notices.shared.open(URLContexts)
  }
}
