import Flutter
import Photos
import UserNotifications
import XCTest

@testable import Runner

final class RunnerTests: XCTestCase {
  func testEachWidgetTapIsHandedOverOnce() {
    let notices = Notices.shared
    while notices.takeAction() != nil {}
    notices.tapped("LOG_WATER")
    notices.tapped("LOG_WATER")
    XCTAssertEqual(notices.takeAction(), "dev.gzclp.tracker.LOG_WATER")
    XCTAssertEqual(notices.takeAction(), "dev.gzclp.tracker.LOG_WATER")
    XCTAssertNil(notices.takeAction())
  }

  func at(_ request: UNNotificationRequest) -> String {
    guard let c = (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents else {
      return "none"
    }
    return String(
      format: "%04ld-%02ld-%02ldT%02ld:%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0,
      c.minute ?? 0)
  }

  func testTheIconMenuHasTheActionsOfTheApp() throws {
    let items = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems") as? [[String: String]])
    XCTAssertEqual(
      items.map { $0["UIApplicationShortcutItemType"] }, ["LOG_WATER", "LOG_FOOD", "SCAN_FOOD", "START_WORKOUT"])
    XCTAssertEqual(
      items.map { $0["UIApplicationShortcutItemTitle"] }, ["Water", "Meal photo", "Scan barcode", "Start workout"])
    for item in items {
      XCTAssertNotNil(UIImage(named: try XCTUnwrap(item["UIApplicationShortcutItemIconFile"])))
    }
  }

  func testRestFiresAtItsEndWithItsLabel() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let request = Notices.restRequest(end: now.addingTimeInterval(90), label: "Squat set 2", now: now)
    XCTAssertEqual(request.identifier, "rest")
    XCTAssertEqual(request.content.title, "Rest over")
    XCTAssertEqual(request.content.body, "Start the next set.")
    XCTAssertEqual(request.content.userInfo["label"] as? String, "Squat set 2")
    XCTAssertEqual((request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval, 90)
  }

  func testRestAlreadyOverFiresAtOnce() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let request = Notices.restRequest(end: now.addingTimeInterval(-5), label: "Bench", now: now)
    XCTAssertEqual((request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval, 1)
  }

  func testReminderAtItsLocalClockTime() {
    let requests = Notices.reminderRequests(kind: "WEIGH_IN", times: ["2026-12-14T07:05"])
    XCTAssertEqual(requests.map(\.identifier), ["WEIGH_IN-0"])
    XCTAssertEqual(requests[0].content.title, "No weigh-in today")
    XCTAssertEqual(requests[0].content.body, "Weigh in before breakfast.")
    XCTAssertEqual(self.at(requests[0]), "2026-12-14T07:05")
  }

  func testRemindersKeepTheEarliestWithinTheBudget() {
    let times = (1...20).map { String(format: "2026-12-%02ldT21:30", $0) }
    let requests = Notices.reminderRequests(kind: "STRETCH", times: times)
    XCTAssertEqual(requests.map(\.identifier), Array(Notices.slots("STRETCH").prefix(7)))
    let fired = requests.map { self.at($0) }
    XCTAssertEqual(fired, Array(times.prefix(7)))
    XCTAssertEqual(Notices.budgets.count, 5)
    XCTAssertLessThanOrEqual(Notices.budgets.values.reduce(0, +) + 1, 64)
    XCTAssertLessThanOrEqual(Notices.budgets.values.max()!, Notices.slots("STRETCH").count)
  }

  func testMealTitleFollowsTheHour() {
    let requests = Notices.reminderRequests(
      kind: "MEAL", times: ["2026-12-14T08:20", "2026-12-14T12:50", "2026-12-14T19:10"])
    XCTAssertEqual(
      requests.map(\.content.title),
      ["No breakfast logged", "No lunch logged", "No dinner logged"])
  }

  func testWaterWaitsNinetyMinutesWithinADay() {
    let requests = Notices.reminderRequests(
      kind: "WATER",
      times: [
        "2026-12-14T10:00", "2026-12-14T10:30", "2026-12-14T11:30", "2026-12-14T12:00",
        "2026-12-15T10:00",
      ])
    let fired = requests.map { self.at($0) }
    XCTAssertEqual(fired, ["2026-12-14T10:00", "2026-12-14T11:30", "2026-12-15T10:00"])
  }

  @available(iOS 16.1, *)
  func testASetButtonNeedsItsWordsAndItsSet() {
    XCTAssertEqual(
      Notices.button(["label": "Undo set 1", "tap": "undo|1"]),
      LiveAttributes.SetButton(label: "Undo set 1", tap: "undo|1"))
    XCTAssertNil(Notices.button(["label": "Undo set 1"]))
    XCTAssertNil(Notices.button(nil))
  }

  @available(iOS 16.1, *)
  func testANoticeFromAnOlderVersionKeepsWorkingWithoutColors() async throws {
    struct Old: Codable {
      let title: String
      let start: Date
      var next: String?
      var rest: LiveAttributes.Rest?
      var log: LiveAttributes.SetButton?
      var undo: LiveAttributes.SetButton?
      var lost: Bool?
    }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let log = LiveAttributes.SetButton(label: "Log 5", tap: "log|1")
    let old = try JSONEncoder().encode(Old(title: "Workout A", start: start, next: "Squat", log: log))
    let state = try JSONDecoder().decode(LiveAttributes.ContentState.self, from: old)
    XCTAssertEqual(
      state, LiveAttributes.ContentState(title: "Workout A", start: start, next: "Squat", log: log))
    XCTAssertNil(state.colors)
  }

  @available(iOS 16.1, *)
  func testTheNoticeKeepsItsColorsThroughARestAndALostTap() async {
    let sent = ["bg": 0, "fg": 0xF5F5F7, "fg2": 0xA1A1A6, "accent": 0x2A94FF]
    let colors = Notices.colors(sent)
    XCTAssertEqual(
      colors, LiveAttributes.Colors(bg: 0, fg: 0xF5F5F7, fg2: 0xA1A1A6, accent: 0x2A94FF))
    XCTAssertNil(Notices.colors(["accent": 0x2A94FF]))
    XCTAssertNil(Notices.colors(nil))
    var shown: [LiveAttributes.ContentState?] = []
    let notices = LiveNotices(onScreen: { nil }, show: { _, state in shown.append(state) })
    await MainActor.run {
      notices.syncWorkout(title: "Workout A", start: Date(), next: nil, colors: colors)
      notices.startRest(end: Date().addingTimeInterval(60), label: "Squat set 1")
      notices.syncCardio(name: "Run", start: Date(), colors: colors)
    }
    await notices.tap("log|1", on: nil, within: 60)
    XCTAssertEqual(shown.map { $0?.colors }, [colors, colors, colors, colors])
    XCTAssertNotNil(shown[1]?.rest)
    XCTAssertEqual(shown.last??.lost, true)
  }

  @available(iOS 16.1, *)
  func testATapGoesToTheAppAndEndsWithNoAnswer() async {
    let app = Messenger()
    let channel = FlutterMethodChannel(name: "test", binaryMessenger: app)
    var shown: [LiveAttributes.ContentState?] = []
    let workout = LiveAttributes.ContentState(title: "Workout A", start: Date())
    let notices = LiveNotices(onScreen: { workout }, show: { _, state in shown.append(state) })
    app.answer = FlutterStandardMethodCodec.sharedInstance().encodeSuccessEnvelope(nil)
    await notices.tap("log|1", on: channel, within: 60)
    XCTAssertEqual(app.taps, ["log|1"])
    XCTAssertTrue(shown.isEmpty)
    app.answer = nil
    await notices.tap("log|2", on: channel, within: 0.1)
    XCTAssertEqual(app.taps, ["log|1", "log|2"])
    await notices.tap("log|3", on: nil, within: 60)
    XCTAssertEqual(shown.map { $0?.lost }, [true, true])
  }

  @available(iOS 16.1, *)
  func testATapEndsWhileIOSDoesNotAnswerAboutTheNotice() async {
    let (answers, iOS) = AsyncStream<Void>.makeStream()
    let ended = expectation(description: "the notice ended")
    let notices = LiveNotices(
      onScreen: {
        for await _ in answers {}
        return nil
      }, show: { _, state in if state == nil { ended.fulfill() } })
    let start = Date()
    await notices.tap("log|1", on: nil, within: 0.1)
    XCTAssertLessThan(Date().timeIntervalSince(start), 30)
    await MainActor.run { notices.syncWorkout(title: nil, start: nil, next: nil) }
    iOS.finish()
    await fulfillment(of: [ended], timeout: 30)
  }

  @available(iOS 16.1, *)
  func testATapEndsAndTheNoticeIsAnsweredWhileNotificationCallsHang() async {
    let hang = DispatchSemaphore(value: 0)
    Notices.queue.async { _ = hang.wait(timeout: .now() + 60) }
    defer { hang.signal() }
    let start = Date()
    let answered = expectation(description: "the notice is answered")
    await MainActor.run {
      Notices.shared.handle(FlutterMethodCall(methodName: "syncWorkout", arguments: nil)) { _ in
        answered.fulfill()
      }
    }
    await fulfillment(of: [answered], timeout: 30)
    var lost: [Bool?] = []
    let workout = LiveAttributes.ContentState(title: "Workout A", start: Date())
    let notices = LiveNotices(onScreen: { workout }, show: { _, state in lost.append(state?.lost) })
    await notices.tap("log|1", on: nil, within: 60)
    XCTAssertEqual(lost, [true])
    XCTAssertLessThan(Date().timeIntervalSince(start), 45)
  }

  func testAnIconPickedDuringAChangeIsSetOnceTheAppIsActive() async {
    var shown: String?
    var asked: [String?] = []
    var end: ((Error?) -> Void)?
    var active: (() -> Void)?
    let waits = expectation(description: "each change waits for the app to be active")
    waits.expectedFulfillmentCount = 2
    let icons = AppIcon(
      shown: { shown },
      change: { icon, done in
        asked.append(icon)
        shown = icon
        end = done
      },
      whenActive: { work in
        active = work
        waits.fulfill()
        if asked.count == 2 { work() }
      })
    let ended = expectation(description: "the first pick ends")
    icons.pick("AppIconTeal") { _ in ended.fulfill() }
    end?(nil)
    while active == nil { await Task.yield() }
    icons.pick("AppIconBlue") { _ in }
    icons.pick(nil) { _ in }
    XCTAssertEqual(asked, ["AppIconTeal"])
    active?()
    XCTAssertEqual(asked, ["AppIconTeal", nil])
    end?(nil)
    await fulfillment(of: [waits, ended], timeout: 5)
    icons.pick(nil) { _ in }
    XCTAssertEqual(asked.count, 2)
  }

  func testUnknownKindsAndBadTimesPostNothing() {
    XCTAssertTrue(Notices.reminderRequests(kind: "NAP", times: ["2026-12-14T10:00"]).isEmpty)
    XCTAssertTrue(Notices.reminderRequests(kind: "MEAL", times: ["tomorrow"]).isEmpty)
  }

  func testTheWeighInActionAndWhatCountsAsAllowed() {
    XCTAssertEqual(Notices.logWeight, "dev.gzclp.tracker.LOG_WEIGHT")
    XCTAssertTrue(Notices.allowed(.authorized))
    XCTAssertTrue(Notices.allowed(.provisional))
    XCTAssertFalse(Notices.allowed(.denied))
    XCTAssertFalse(Notices.allowed(.notDetermined))
  }

  func testFilesDirIsApplicationSupportAndExists() throws {
    let dir = try Channels.filesDir()
    XCTAssertTrue(dir.path.hasSuffix("/Library/Application Support"))
    var isDir: ObjCBool = false
    XCTAssertTrue(FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir))
    XCTAssertTrue(isDir.boolValue)
    let log = dir.appendingPathComponent("gzclp-log.jsonl.test")
    try Data("{}\n".utf8).write(to: log)
    XCTAssertEqual(try Data(contentsOf: log), Data("{}\n".utf8))
    try FileManager.default.removeItem(at: log)
  }

  /// Needs a photo and `simctl privacy <device> grant photos <bundle id>`.
  func testACopyTheDiskCutsShortLeavesNoFile() throws {
    try XCTSkipUnless(PhotoLibrary.shared.allowed, "no access to Photos")
    let photo = try XCTUnwrap(PHAsset.fetchAssets(with: .image, options: nil).firstObject)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    addTeardownBlock { try FileManager.default.removeItem(at: dir) }
    let out = dir.appendingPathComponent("a.jpg.copy.part")
    func copy() -> Any? {
      let done = expectation(description: "linkCopy")
      var answer: Any?
      let call = FlutterMethodCall(
        methodName: "linkCopy", arguments: ["uri": "ph://\(photo.localIdentifier)", "out": out.path])
      XCTAssertTrue(
        PhotoLibrary.shared.handle(call) {
          answer = $0
          done.fulfill()
        })
      wait(for: [done], timeout: 30)
      return answer
    }

    var limit = rlimit()
    XCTAssertEqual(getrlimit(RLIMIT_FSIZE, &limit), 0)
    let before = limit
    let handler = signal(SIGXFSZ, SIG_IGN)
    limit.rlim_cur = 50_000
    XCTAssertEqual(setrlimit(RLIMIT_FSIZE, &limit), 0)
    let failed = copy()
    limit = before
    XCTAssertEqual(setrlimit(RLIMIT_FSIZE, &limit), 0)
    signal(SIGXFSZ, handler)
    XCTAssertTrue(failed is FlutterError)
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])

    XCTAssertEqual(copy() as? String, out.path)
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["a.jpg.copy.part"])
  }

  @available(iOS 26.0, *)
  func testOnlyTheAccountTabOffersOpenSettings() throws {
    try turnOnAccessibility()
    let messenger = Messenger()
    let args: [String: Any] = [
      "tabs": ["Home", "Progress", "", "Exercises", "Account"], "selected": 0,
      "holdSeconds": 0.4, "holdLabel": "Open settings",
    ]
    let frame = CGRect(x: 0, y: 0, width: 402, height: 120)
    let shown = GlassBar(messenger).create(withFrame: frame, viewIdentifier: 1, arguments: args)
    let window = UIWindow(frame: frame)
    window.addSubview(shown.view())
    window.isHidden = false
    window.layoutIfNeeded()

    func offers(_ view: UIView) -> [UIView] {
      if view.accessibilityElementsHidden { return [] }
      return (view.accessibilityCustomActions?.isEmpty == false ? [view] : [])
        + view.subviews.flatMap(offers)
    }
    let tab = try XCTUnwrap(offers(window).first)
    XCTAssertEqual(offers(window).count, 1)
    wait(
      for: [
        expectation(
          for: NSPredicate { _, _ in tab.accessibilityLabel == "Account" }, evaluatedWith: nil)
      ], timeout: 10)
    XCTAssertTrue(tab.isAccessibilityElement)
    let action = try XCTUnwrap(tab.accessibilityCustomActions?.first)
    XCTAssertEqual(action.name, "Open settings")
    XCTAssertEqual(action.actionHandler?(action), true)
    XCTAssertEqual(messenger.sent, ["hold"])
  }

  /// Until it is on, iOS 27.1 says that no tab is an element.
  private func turnOnAccessibility() throws {
    let library = try XCTUnwrap(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
    let get = try XCTUnwrap(dlsym(library, "_AXSApplicationAccessibilityEnabled"))
    let set = try XCTUnwrap(dlsym(library, "_AXSApplicationAccessibilitySetEnabled"))
    let isOn = unsafeBitCast(get, to: (@convention(c) () -> Int32).self)
    let turn = unsafeBitCast(set, to: (@convention(c) (Int32) -> Void).self)
    let before = isOn()
    turn(1)
    addTeardownBlock { turn(before) }
  }

  @available(iOS 26.0, *)
  func testATabHeldAsThePageLeftIsItsOwnSizeWhenThePageReturns() {
    let args: [String: Any] = ["tabs": ["Home", "Progress", "", "Exercises", "Account"]]
    let frame = CGRect(x: 0, y: 0, width: 402, height: 120)
    let bar = GlassBar(Messenger())
      .create(withFrame: frame, viewIdentifier: 1, arguments: args).view()
    let window = UIWindow(frame: frame)
    window.addSubview(bar)
    window.isHidden = false
    window.layoutIfNeeded()
    func tabs(_ view: UIView) -> [UIView] {
      view is UIControl ? [view] : view.subviews.flatMap(tabs)
    }
    XCTAssertFalse(tabs(bar).isEmpty)
    tabs(bar).forEach { $0.transform = CGAffineTransform(scaleX: 1.16, y: 1.16) }

    bar.removeFromSuperview()
    window.addSubview(bar)

    XCTAssertTrue(tabs(bar).allSatisfy { $0.transform.isIdentity })
  }
}

private final class Messenger: NSObject, FlutterBinaryMessenger {
  var answer: Data?
  var sent: [String] = []
  var taps: [String] = []

  func send(onChannel channel: String, message: Data?) {
    send(onChannel: channel, message: message, binaryReply: nil)
  }

  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {
    let call = FlutterStandardMethodCodec.sharedInstance().decodeMethodCall(message!)
    sent.append(call.method)
    if let tap = call.arguments as? String { taps.append(tap) }
    if let answer { callback?(answer) }
  }

  func setMessageHandlerOnChannel(
    _ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?
  ) -> FlutterBinaryMessengerConnection { 0 }

  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}
