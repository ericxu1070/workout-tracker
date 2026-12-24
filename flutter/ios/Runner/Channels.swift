import Flutter
import Network
import UIKit

final class Channels {
  static let shared = Channels()

  private let network = NWPathMonitor()
  private let notices = DispatchQueue(label: "dev.gzclp.tracker.notices")

  static func filesDir() throws -> URL {
    try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
  }

  static func top() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var shown = (windows.first(where: { $0.isKeyWindow }) ?? windows.first)?.rootViewController
    while let above = shown?.presentedViewController {
      shown = above
    }
    return shown
  }

  func register(_ messenger: FlutterBinaryMessenger) {
    let alarms = FlutterMethodChannel(name: "dev.gzclp.tracker/alarms", binaryMessenger: messenger)
    alarms.setMethodCallHandler { call, result in
      switch call.method {
      case "openNotificationSettings", "takeAction":
        Notices.shared.handle(call, result)
      default:
        self.notices.async {
          Notices.shared.handle(call) { value in DispatchQueue.main.async { result(value) } }
        }
      }
    }
    Notices.shared.channel = alarms

    FlutterMethodChannel(name: "dev.gzclp.tracker/files", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "filesDir" else { return result(FlutterMethodNotImplemented) }
        do {
          let path = try Channels.filesDir().path
          result(path)
        } catch {
          result(FlutterError(code: "files", message: error.localizedDescription, details: nil))
        }
      }

    FlutterMethodChannel(name: "dev.gzclp.tracker/legacy_prefs", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "read" {
          result(nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }

    FlutterMethodChannel(name: "dev.gzclp.tracker/share", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "text", let text = call.arguments as? String else {
          return result(FlutterMethodNotImplemented)
        }
        guard let top = Channels.top() else {
          return result(FlutterError(code: "no_window", message: nil, details: nil))
        }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
          popover.sourceView = top.view
          popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
          popover.permittedArrowDirections = []
        }
        top.present(sheet, animated: true)
        result(nil)
      }

    FlutterMethodChannel(name: "dev.gzclp.tracker/links", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "open", let text = call.arguments as? String,
          text.hasPrefix("https://"), let url = URL(string: text)
        else { return result(FlutterMethodNotImplemented) }
        UIApplication.shared.open(url) { opened in result(opened) }
      }

    FlutterMethodChannel(name: "dev.gzclp.tracker/screen", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in Screen.shared.handle(call, result) }

    FlutterMethodChannel(name: "dev.gzclp.tracker/barcode", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in BarcodeScanner.handle(call, result) }

    let available = FlutterMethodChannel(name: "dev.gzclp.tracker/network", binaryMessenger: messenger)
    network.pathUpdateHandler = { path in
      guard path.status == .satisfied else { return }
      DispatchQueue.main.async { available.invokeMethod("available", arguments: nil) }
    }
    network.start(queue: DispatchQueue(label: "dev.gzclp.tracker.network"))
  }
}
