import ActivityKit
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

  struct ContentState: Codable, Hashable {
    let title: String
    let start: Date
    var next: String?
    var rest: Rest?
  }

  static let scheme = "repsilon"

  let kind: Kind
}
