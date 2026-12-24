import Foundation

struct SharedPass: Codable, Equatable {
  let id: String
  let gym: String
  let cols: Int
  let rows: Int
  let cell: Int
  let bits: String
}

enum SharedPasses {
  private static var file: URL? {
    let app = Bundle.main.bundleIdentifier!.replacingOccurrences(of: ".live", with: "")
    return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.\(app)")?
      .appendingPathComponent("passes.json")
  }

  static func read() -> [SharedPass]? {
    guard let file, let data = try? Data(contentsOf: file) else { return nil }
    return try? JSONDecoder().decode([SharedPass].self, from: data)
  }

  static func write(_ passes: [SharedPass]) throws {
    guard let file else { return }
    try JSONEncoder().encode(passes).write(to: file, options: .atomic)
  }
}
