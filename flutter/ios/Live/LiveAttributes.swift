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

  /// The app's dark palette for the picked color, each 0xRRGGBB (`Palettes` in `theme.dart`).
  struct Colors: Codable, Hashable {
    let bg: Int
    let fg: Int
    let fg2: Int
    let accent: Int

    /// For a notice an older version of the app started, whose data has no colors.
    static let iris = Colors(bg: 0x181819, fg: 0xDEDEE0, fg2: 0xB1B1B3, accent: 0xB39FFF)
  }

  struct ContentState: Codable, Hashable {
    let title: String
    let start: Date
    var next: String?
    var rest: Rest?
    var log: SetButton?
    var undo: SetButton?
    var lost: Bool?
    var colors: Colors?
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
