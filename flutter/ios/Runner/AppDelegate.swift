import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = Notices.shared
    if #available(iOS 17.0, *) {
      TapSet.run = { await LiveNotices.shared.tap($0, on: Notices.shared.channel) }
    }
    return launched
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let app = engineBridge.applicationRegistrar
    Channels.shared.register(app.messenger())
    if #available(iOS 26.0, *) {
      app.register(GlassBar(app.messenger()), withId: "dev.gzclp.tracker/tab_bar")
    }
  }
}
