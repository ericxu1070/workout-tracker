import ActivityKit
import Flutter
import Foundation

func dbg(_ s: String) { NSLog("DBG %@", s) }

@available(iOS 16.1, *)
final class LiveNotices {
  static let shared = LiveNotices()

  private var workout: LiveAttributes.ContentState?
  private lazy var rest = Activity<LiveAttributes>.activities
    .compactMap { $0.contentState.rest }.first
  private var last: Task<Void, Never>?

  func syncWorkout(
    title: String?, start: Date?, next: String?, log: LiveAttributes.SetButton? = nil,
    undo: LiveAttributes.SetButton? = nil
  ) {
    if let title, let start {
      workout = LiveAttributes.ContentState(
        title: title, start: start, next: next, log: log, undo: undo)
    } else {
      workout = nil
      rest = nil
    }
    showWorkout()
  }

  func startRest(end: Date, label: String) {
    let now = Date()
    rest = end > now ? LiveAttributes.Rest(label: label, start: now, end: end) : nil
    showWorkout()
  }

  func cancelRest(label: String?) {
    guard label == nil || rest?.label == label else { return }
    rest = nil
    showWorkout()
  }

  func syncCardio(name: String?, start: Date?) {
    var cardio: LiveAttributes.ContentState?
    if let name, let start { cardio = LiveAttributes.ContentState(title: name, start: start) }
    show(.cardio, cardio)
  }

  func tap(_ tap: String, on channel: FlutterMethodChannel?, within seconds: Double = 8) async {
    let saved = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
      dbg("tap \(tap) asked")
      DispatchQueue.main.async {
        dbg("tap \(tap) on main")
        var waiting = true
        func finish(_ saved: Bool) {
          guard waiting else { return }
          waiting = false
          done.resume(returning: saved)
        }
        guard let channel else { return finish(false) }
        channel.invokeMethod("tap", arguments: tap) { finish($0 == nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { finish(false) }
      }
    }
    dbg("tap \(tap) saved=\(saved), wants queue")
    let shown = Notices.queue.sync { () -> Task<Void, Never>? in
      dbg("tap \(tap) has queue")
      if !saved { lose() }
      dbg("tap \(tap) lose done")
      return last
    }
    await shown?.value
    dbg("tap \(tap) end")
  }

  private func lose() {
    guard var state = workout ?? Activity<LiveAttributes>.activities
      .first(where: { $0.attributes.kind == .workout })?.contentState
    else { return }
    state.rest = nil
    state.lost = true
    workout = state
    showWorkout()
  }

  private func showWorkout() {
    var state = workout
    if let rest, rest.end > Date() { state?.rest = rest }
    show(.workout, state)
  }

  private func show(_ kind: LiveAttributes.Kind, _ state: LiveAttributes.ContentState?) {
    let before = last
    last = Task {
      dbg("show \(kind) state=\(state != nil) waits before")
      await before?.value
      dbg("show reads activities")
      let all = Activity<LiveAttributes>.activities.filter { $0.attributes.kind == kind }
      dbg("show read activities")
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
}
