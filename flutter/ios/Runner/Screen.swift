import Flutter
import UIKit

final class Screen {
  static let shared = Screen()

  private var bright = false
  private var kept = false
  private var before: CGFloat?

  private init() {
    let center = NotificationCenter.default
    center.addObserver(
      forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.light(active: false) }
    center.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.light(active: true) }
  }

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let on = call.arguments as? Bool == true
    switch call.method {
    case "bright":
      bright = on
      light(active: UIApplication.shared.applicationState == .active)
    case "keepOn":
      kept = on
    default:
      return result(FlutterMethodNotImplemented)
    }
    UIApplication.shared.isIdleTimerDisabled = bright || kept
    result(nil)
  }

  private func light(active: Bool) {
    if bright && active {
      guard before == nil else { return }
      before = UIScreen.main.brightness
      UIScreen.main.brightness = 1
    } else if let old = before {
      before = nil
      UIScreen.main.brightness = old
    }
  }
}
