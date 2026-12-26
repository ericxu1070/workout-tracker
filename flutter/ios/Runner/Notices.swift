import Flutter
import UIKit
import UserNotifications

final class Notices: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Notices()
  /// Calls to iOS that can block for minutes after a cold start: nothing may wait for this queue.
  static let queue = DispatchQueue(label: "dev.gzclp.tracker.notices")
  static let rest = "rest"
  static let budgets = ["WEIGH_IN": 7, "MEAL": 21, "STRETCH": 7, "WATER": 20, "WORKOUT": 7]
  static let waterGapMin = 90
  static let logWeight = "dev.gzclp.tracker.LOG_WEIGHT"
  static let openWorkout = "dev.gzclp.tracker.OPEN_WORKOUT"

  var channel: FlutterMethodChannel?
  private var actions: [String] = []

  static func restRequest(end: Date, label: String, now: Date = Date()) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    content.title = "Rest over"
    content.body = "Start the next set."
    content.sound = .default
    content.userInfo = ["label": label]
    let trigger = UNTimeIntervalNotificationTrigger(
      timeInterval: max(1, end.timeIntervalSince(now)), repeats: false)
    return UNNotificationRequest(identifier: rest, content: content, trigger: trigger)
  }

  static func slots(_ kind: String) -> [String] {
    (0..<21).map { "\(kind)-\($0)" }
  }

  static func components(_ time: String) -> DateComponents? {
    let parts = time.split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
    guard parts.count == 5 else { return nil }
    return DateComponents(
      year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4])
  }

  static func text(kind: String, hour: Int) -> (title: String, body: String)? {
    switch kind {
    case "WEIGH_IN":
      return ("No weigh-in today", "Weigh in before breakfast.")
    case "MEAL":
      let meal = (4...10).contains(hour) ? "breakfast" : (11...15).contains(hour) ? "lunch" : "dinner"
      return ("No \(meal) logged", "Take a photo before you eat.")
    case "STRETCH":
      return ("No stretch today", "Start a stretch routine.")
    case "WATER":
      return ("Over 500 ml behind on water", "Drink a cup and log it.")
    case "WORKOUT":
      return ("Workout today", "Start today's workout.")
    default:
      return nil
    }
  }

  static func minutes(_ at: DateComponents) -> Int {
    (at.hour ?? 0) * 60 + (at.minute ?? 0)
  }

  static func reminderRequests(kind: String, times: [String]) -> [UNNotificationRequest] {
    var requests: [UNNotificationRequest] = []
    var last: DateComponents?
    let budget = budgets[kind] ?? 0
    for time in times where requests.count < budget {
      guard let at = components(time), let words = text(kind: kind, hour: at.hour ?? 0) else {
        continue
      }
      if kind == "WATER", let l = last, l.year == at.year, l.month == at.month, l.day == at.day,
        (0..<waterGapMin).contains(minutes(at) - minutes(l))
      {
        continue
      }
      last = at
      let content = UNMutableNotificationContent()
      content.title = words.title
      content.body = words.body
      content.sound = .default
      let trigger = UNCalendarNotificationTrigger(dateMatching: at, repeats: false)
      requests.append(
        UNNotificationRequest(
          identifier: "\(kind)-\(requests.count)", content: content, trigger: trigger))
    }
    return requests
  }

  /// Runs [call] on `queue`. iOS suspends the app soon after a tap on the lock screen, so this
  /// holds it awake until [call] is through, for as long as iOS allows (about 30 seconds).
  private func ask(_ call: @escaping () -> Void) {
    var awake = UIBackgroundTaskIdentifier.invalid
    func release() {
      UIApplication.shared.endBackgroundTask(awake)
      awake = .invalid
    }
    awake = UIApplication.shared.beginBackgroundTask(withName: "notices", expirationHandler: release)
    Notices.queue.async {
      call()
      DispatchQueue.main.async(execute: release)
    }
  }

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let center = UNUserNotificationCenter.current()
    switch call.method {
    case "startRest":
      guard let end = args["end"] as? NSNumber, let label = args["label"] as? String else {
        return result(Notices.bad(call))
      }
      ask {
        center.add(
          Notices.restRequest(end: Notices.date(end), label: label),
          withCompletionHandler: nil)
      }
      if #available(iOS 16.1, *) {
        LiveNotices.shared.startRest(end: Notices.date(end), label: label)
      }
      result(nil)
    case "cancelRest":
      let label = args["label"] as? String
      if #available(iOS 16.1, *) { LiveNotices.shared.cancelRest(label: label) }
      ask {
        let done = DispatchSemaphore(value: 0)
        center.getPendingNotificationRequests { requests in
          let armed = requests.first(where: { $0.identifier == Notices.rest })?.content.userInfo["label"] as? String
          if label == nil || armed == label {
            center.removePendingNotificationRequests(withIdentifiers: [Notices.rest])
            center.removeDeliveredNotifications(withIdentifiers: [Notices.rest])
          }
          result(nil)
          done.signal()
        }
        done.wait()
      }
    case "scheduleReminder":
      guard let kind = args["kind"] as? String, Notices.budgets[kind] != nil,
        let times = args["times"] as? [String]
      else { return result(Notices.bad(call)) }
      ask {
        center.removePendingNotificationRequests(withIdentifiers: Notices.slots(kind))
        for request in Notices.reminderRequests(kind: kind, times: times) {
          center.add(request, withCompletionHandler: nil)
        }
      }
      result(nil)
    case "dismissReminder":
      guard let kind = args["kind"] as? String else { return result(Notices.bad(call)) }
      ask {
        center.removeDeliveredNotifications(withIdentifiers: Notices.slots(kind))
      }
      result(nil)
    case "syncWorkout":
      if args["title"] == nil {
        ask {
          center.removePendingNotificationRequests(withIdentifiers: [Notices.rest])
          center.removeDeliveredNotifications(withIdentifiers: [Notices.rest])
        }
      }
      if #available(iOS 16.1, *) {
        LiveNotices.shared.syncWorkout(
          title: args["title"] as? String, start: (args["start"] as? NSNumber).map(Notices.date),
          next: args["next"] as? String, log: Notices.button(args["log"]),
          undo: Notices.button(args["undo"]), colors: Notices.colors(args["colors"]))
      }
      result(nil)
    case "syncCardio":
      if #available(iOS 16.1, *) {
        LiveNotices.shared.syncCardio(
          name: args["name"] as? String, start: (args["start"] as? NSNumber).map(Notices.date),
          colors: Notices.colors(args["colors"]))
      }
      result(nil)
    case "syncQuickLog":
      result(nil)
    case "notificationsAllowed":
      ask {
        center.getNotificationSettings { settings in
          result(Notices.allowed(settings.authorizationStatus))
        }
      }
    case "requestNotifications":
      ask {
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in result(granted) }
      }
    case "openNotificationSettings":
      let name: String
      if #available(iOS 16.0, *) {
        name = UIApplication.openNotificationSettingsURLString
      } else {
        name = UIApplication.openSettingsURLString
      }
      if let url = URL(string: name) {
        UIApplication.shared.open(url)
      }
      result(nil)
    case "takeAction":
      result(takeAction())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @available(iOS 16.1, *)
  static func button(_ sent: Any?) -> LiveAttributes.SetButton? {
    guard let sent = sent as? [String: String], let label = sent["label"], let tap = sent["tap"]
    else { return nil }
    return LiveAttributes.SetButton(label: label, tap: tap)
  }

  @available(iOS 16.1, *)
  static func colors(_ sent: Any?) -> LiveAttributes.Colors? {
    guard let sent = sent as? [String: Int], let bg = sent["bg"], let fg = sent["fg"],
      let fg2 = sent["fg2"], let accent = sent["accent"]
    else { return nil }
    return LiveAttributes.Colors(bg: bg, fg: fg, fg2: fg2, accent: accent)
  }

  static func date(_ millis: NSNumber) -> Date {
    Date(timeIntervalSince1970: millis.doubleValue / 1000)
  }

  func open(_ links: Set<UIOpenURLContext>) {
    links.compactMap { AppLink.action($0.url) }.forEach(tapped)
  }

  func takeAction() -> String? { actions.isEmpty ? nil : actions.removeFirst() }

  func tapped(_ name: String) {
    let parts = name.split(separator: ":", maxSplits: 1).map(String.init)
    if parts.count == 2 { UserDefaults.standard.set(parts[1], forKey: "repsilon_pass.last") }
    add("dev.gzclp.tracker.\(parts[0])")
  }

  private func add(_ action: String) {
    actions.append(action)
    channel?.invokeMethod("action", arguments: nil)
  }

  static func allowed(_ status: UNAuthorizationStatus) -> Bool {
    status == .authorized || status == .provisional || status == .ephemeral
  }

  static func bad(_ call: FlutterMethodCall) -> FlutterError {
    FlutterError(code: "bad_args", message: call.method, details: nil)
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let id = response.notification.request.identifier
    DispatchQueue.main.async {
      if id == Notices.rest {
        self.add(Notices.openWorkout)
      } else if id.hasPrefix("WEIGH_IN-") {
        self.add(Notices.logWeight)
      }
      completionHandler()
    }
  }
}
