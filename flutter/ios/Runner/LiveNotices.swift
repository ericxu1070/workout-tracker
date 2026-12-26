import ActivityKit
import Flutter
import Foundation

@available(iOS 16.1, *)
final class LiveNotices {
  static let shared = LiveNotices()

  private let onScreen: () async -> LiveAttributes.ContentState?
  private let show: (LiveAttributes.Kind, LiveAttributes.ContentState?) async -> Void
  private var workout: LiveAttributes.ContentState?
  private var rest: LiveAttributes.Rest?
  private var last: Task<Void, Never>?

  init(
    onScreen: @escaping () async -> LiveAttributes.ContentState? = LiveNotices.onScreen,
    show: @escaping (LiveAttributes.Kind, LiveAttributes.ContentState?) async -> Void =
      LiveNotices.show
  ) {
    self.onScreen = onScreen
    self.show = show
    then { [self] in rest = await onScreen()?.rest }
  }

  /// Runs [change] after the ones before it. Call it on the main thread, which never waits for iOS.
  private func then(_ change: @escaping () async -> Void) {
    let before = last
    last = Task {
      await before?.value
      await change()
    }
  }

  func syncWorkout(
    title: String?, start: Date?, next: String?, log: LiveAttributes.SetButton? = nil,
    undo: LiveAttributes.SetButton? = nil, colors: LiveAttributes.Colors? = nil
  ) {
    then { [self] in
      if let title, let start {
        workout = LiveAttributes.ContentState(
          title: title, start: start, next: next, log: log, undo: undo, colors: colors)
      } else {
        workout = nil
        rest = nil
      }
      await showWorkout()
    }
  }

  func startRest(end: Date, label: String) {
    let now = Date()
    then { [self] in
      rest = end > now ? LiveAttributes.Rest(label: label, start: now, end: end) : nil
      await showWorkout()
    }
  }

  func cancelRest(label: String?) {
    then { [self] in
      guard label == nil || rest?.label == label else { return }
      rest = nil
      await showWorkout()
    }
  }

  func syncCardio(name: String?, start: Date?, colors: LiveAttributes.Colors? = nil) {
    var cardio: LiveAttributes.ContentState?
    if let name, let start {
      cardio = LiveAttributes.ContentState(title: name, start: start, colors: colors)
    }
    then { [self, cardio] in await show(.cardio, cardio) }
  }

  func tap(_ tap: String, on channel: FlutterMethodChannel?, within seconds: Double = 8) async {
    let saved = await answer(within: seconds) { finish in
      guard let channel else { return finish(false) }
      channel.invokeMethod("tap", arguments: tap) { finish($0 == nil) }
    }
    _ = await answer(within: seconds) { [self] finish in
      if !saved { lose() }
      let shown = last
      Task {
        await shown?.value
        DispatchQueue.main.async { finish(true) }
      }
    }
  }

  /// What [ask] hands to its callback on the main thread, or false after [seconds].
  private func answer(
    within seconds: Double, _ ask: @escaping (@escaping (Bool) -> Void) -> Void
  ) async -> Bool {
    await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
      DispatchQueue.main.async {
        var waiting = true
        func finish(_ answer: Bool) {
          guard waiting else { return }
          waiting = false
          done.resume(returning: answer)
        }
        ask(finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { finish(false) }
      }
    }
  }

  private func lose() {
    then { [self] in
      var known = workout
      if known == nil { known = await onScreen() }
      guard var state = known else { return }
      state.rest = nil
      state.lost = true
      workout = state
      await showWorkout()
    }
  }

  private func showWorkout() async {
    var state = workout
    if let rest, rest.end > Date() { state?.rest = rest }
    await show(.workout, state)
  }

  /// The first read after a cold start can block for minutes: keep it off Swift's few task threads.
  private static func activities() async -> [Activity<LiveAttributes>] {
    await withCheckedContinuation { read in
      DispatchQueue.global().async { read.resume(returning: Activity<LiveAttributes>.activities) }
    }
  }

  private static func onScreen() async -> LiveAttributes.ContentState? {
    await activities().first { $0.attributes.kind == .workout }?.contentState
  }

  private static func show(_ kind: LiveAttributes.Kind, _ state: LiveAttributes.ContentState?) async {
    let all = await activities().filter { $0.attributes.kind == kind }
    let running = state == nil
      ? nil : all.first { $0.activityState != .ended && $0.activityState != .dismissed }
    for old in all where old.id != running?.id {
      await old.end(using: nil, dismissalPolicy: .immediate)
    }
    guard let state else { return }
    if #available(iOS 16.2, *) {
      let content = ActivityContent(state: state, staleDate: state.rest?.end)
      if let running {
        await running.update(content)
      } else {
        _ = try? Activity.request(attributes: LiveAttributes(kind: kind), content: content)
      }
    } else if let running {
      await running.update(using: state)
    } else {
      _ = try? Activity.request(attributes: LiveAttributes(kind: kind), contentState: state)
    }
  }
}
