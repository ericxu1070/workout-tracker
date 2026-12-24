import Foundation

enum AppLink {
  private static let scheme = "repsilon"

  static func url(_ action: String) -> URL {
    URL(string: "\(scheme):\(action.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)")!
  }

  static func action(_ url: URL) -> String? {
    url.scheme == scheme ? String(url.absoluteString.dropFirst(scheme.count + 1)).removingPercentEncoding : nil
  }
}
