import ActivityKit
import AppIntents
import Foundation

@available(iOS 16.1, *)
struct LiveAttributes: ActivityAttributes {
  enum Kind: String, Codable {
    case workout = "OPEN_WORKOUT"
    case cardio = "STOP_CARDIO"
  }

  struct Rest: Codable, Hashable {
    let label: String
    let start: Date
    let end: Date
  }

  struct SetButton: Codable, Hashable {
    let label: String
    let tap: String
  }

  struct ContentState: Codable, Hashable {
    let title: String
    let start: Date
    var next: String?
    var rest: Rest?
    var log: SetButton?
    var undo: SetButton?
    var lost: Bool?
  }

  let kind: Kind
}

@available(iOS 17.0, *)
struct TapSet: LiveActivityIntent {
  static let title: LocalizedStringResource = "Log set"
  static let isDiscoverable = false
  static var run: ((String) async -> Void)?

  @Parameter(title: "Set") var tap: String

  init() {}

  init(_ tap: String) { self.tap = tap }

  func perform() async throws -> some IntentResult {
    await Self.run?(tap)
    return .result()
  }
}
