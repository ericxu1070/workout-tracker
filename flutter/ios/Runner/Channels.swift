import Flutter
import Network
import UIKit
import WidgetKit

final class Channels {
  static let shared = Channels()

  private let network = NWPathMonitor()

  static func filesDir() throws -> URL {
    try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
  }

  static func answer(_ result: @escaping FlutterResult, _ work: @escaping () async throws -> String) {
    Task.detached {
      let value: Any
      do {
        value = try await work()
      } catch {
        value = FlutterError(
          code: (error as? PhotoError)?.code ?? "files", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(value) }
    }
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
        Notices.queue.async {
          Notices.shared.handle(call) { value in DispatchQueue.main.async { result(value) } }
        }
      }
    }
    Notices.shared.channel = alarms

    FlutterMethodChannel(name: "dev.gzclp.tracker/files", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if PhotoLibrary.shared.handle(call, result) { return }
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "filesDir":
          Channels.answer(result) { try Channels.filesDir().path }
        case "packageName":
          result(Bundle.main.bundleIdentifier)
        case "shrinkPhoto":
          guard let source = args["source"] as? String, let out = args["out"] as? String else {
            return result(Notices.bad(call))
          }
          Channels.answer(result) {
            try ShrinkPhoto.write(
              source: URL(fileURLWithPath: source), out: URL(fileURLWithPath: out),
              taken: args["taken"] as? String, offset: args["offset"] as? String)
            return out
          }
        case "saveTimelapse", "makeTimelapse":
          guard let photos = args["photos"] as? [String], let dates = args["dates"] as? [String],
            let slotMs = args["slotMs"] as? Int, let fade = args["fade"] as? Bool
          else { return result(Notices.bad(call)) }
          let urls = photos.map { URL(fileURLWithPath: $0) }
          let aligns = (args["aligns"] as? [Any] ?? photos.map { _ in NSNull() })
            .map { Timelapse.align($0 as? [Double]) }
          if call.method == "makeTimelapse" {
            return Channels.answer(result) {
              try await Timelapse.make(photos: urls, dates: dates, slotMs: slotMs, fade: fade, aligns: aligns).path
            }
          }
          guard let folder = args["folder"] as? String else { return result(Notices.bad(call)) }
          Channels.answer(result) {
            try await Timelapse.save(
              photos: urls, dates: dates, slotMs: slotMs, fade: fade, aligns: aligns, folder: folder)
          }
        default:
          result(FlutterMethodNotImplemented)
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
        let item: Any
        var made: URL?
        switch (call.method, call.arguments) {
        case ("text", let text as String):
          item = text
        case ("file", let args as [String: Any]):
          guard let path = args["path"] as? String else { return result(Notices.bad(call)) }
          let file = URL(fileURLWithPath: path)
          item = file
          if args["made"] as? Bool == true { made = file }
        default:
          return result(FlutterMethodNotImplemented)
        }
        guard let top = Channels.top() else {
          if let made { try? FileManager.default.removeItem(at: made) }
          return result(FlutterError(code: "no_window", message: nil, details: nil))
        }
        let sheet = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        if let made {
          sheet.completionWithItemsHandler = { [weak sheet] activity, done, _, _ in
            if activity == nil || done {
              try? FileManager.default.removeItem(at: made)
              return
            }
            // A cancelled activity goes back to the sheet, which still needs the file, or as Print does closes it for good.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
              if sheet?.presentingViewController == nil { try? FileManager.default.removeItem(at: made) }
            }
          }
        }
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

    FlutterMethodChannel(name: "dev.gzclp.tracker/app_icon", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        let icons: [String: String?] = ["iris": nil, "graphite": "AppIconBlue", "pine": "AppIconTeal"]
        guard call.method == "set", let tint = call.arguments as? String, let icon = icons[tint] else {
          return result(FlutterMethodNotImplemented)
        }
        AppIcon.shared.pick(icon) { error in
          result(error.map { FlutterError(code: "icon", message: $0.localizedDescription, details: nil) })
        }
      }

    FlutterMethodChannel(name: "dev.gzclp.tracker/widgets", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "passes", let list = call.arguments as? [[String: Any]] else {
          return result(FlutterMethodNotImplemented)
        }
        do {
          let passes = try JSONDecoder().decode(
            [SharedPass].self, from: JSONSerialization.data(withJSONObject: list))
          if passes != SharedPasses.read() {
            try SharedPasses.write(passes)
            WidgetCenter.shared.reloadAllTimelines()
          }
          result(nil)
        } catch {
          result(FlutterError(code: "files", message: error.localizedDescription, details: nil))
        }
      }

    FlutterMethodChannel(name: "dev.gzclp.tracker/google_sign_in", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in GoogleSignIn.shared.handle(call, result) }

    FlutterMethodChannel(name: "dev.gzclp.tracker/keychain", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in Keychain.handle(call, result) }

    FlutterMethodChannel(name: "dev.gzclp.tracker/barcode", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in BarcodeScanner.handle(call, result) }

    FlutterMethodChannel(
      name: "dev.gzclp.tracker/landmarks", binaryMessenger: messenger,
      codec: FlutterStandardMethodCodec.sharedInstance(),
      taskQueue: messenger.makeBackgroundTaskQueue?()
    ).setMethodCallHandler(Landmarks.handle)

    let available = FlutterMethodChannel(name: "dev.gzclp.tracker/network", binaryMessenger: messenger)
    network.pathUpdateHandler = { path in
      guard path.status == .satisfied else { return }
      DispatchQueue.main.async { available.invokeMethod("available", arguments: nil) }
    }
    network.start(queue: DispatchQueue(label: "dev.gzclp.tracker.network"))
  }
}

/// One icon change at a time. iOS cancels any other until its message about the last one is gone and the app is active again, so a pick made meanwhile waits for that.
final class AppIcon {
  static let shared = AppIcon(
    shown: { UIApplication.shared.alternateIconName },
    change: { UIApplication.shared.setAlternateIconName($0, completionHandler: $1) },
    whenActive: { work in
      if UIApplication.shared.applicationState == .active { return work() }
      var seen: NSObjectProtocol?
      seen = NotificationCenter.default.addObserver(
        forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
      ) { _ in
        NotificationCenter.default.removeObserver(seen!)
        work()
      }
    })

  private let shown: () -> String?
  private let change: (String?, @escaping (Error?) -> Void) -> Void
  private let whenActive: (@escaping () -> Void) -> Void
  private var picked: String?
  private var changing = false

  init(
    shown: @escaping () -> String?, change: @escaping (String?, @escaping (Error?) -> Void) -> Void,
    whenActive: @escaping (@escaping () -> Void) -> Void
  ) {
    self.shown = shown
    self.change = change
    self.whenActive = whenActive
  }

  func pick(_ icon: String?, _ done: @escaping (Error?) -> Void) {
    picked = icon
    guard !changing, shown() != icon else { return done(nil) }
    set(icon, done)
  }

  private func set(_ icon: String?, _ done: @escaping (Error?) -> Void) {
    changing = true
    change(icon) { error in
      DispatchQueue.main.async {
        self.whenActive {
          self.changing = false
          guard error == nil, self.picked != icon else { return done(error) }
          self.set(self.picked, done)
        }
      }
    }
  }
}
