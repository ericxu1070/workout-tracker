import Flutter
import Security
import UIKit

enum Keychain {
  private static let item: [CFString: Any] = [
    kSecClass: kSecClassGenericPassword, kSecAttrService: Bundle.main.bundleIdentifier!,
    kSecAttrAccount: "session", kSecAttrSynchronizable: false,
  ]

  @MainActor
  static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "read":
      Task { @MainActor in
        var (status, value) = read()
        if status == errSecInteractionNotAllowed {
          await unlocked()
          (status, value) = read()
        }
        result(status == errSecSuccess || status == errSecItemNotFound ? value : failure(status))
      }
    case "write":
      guard let text = call.arguments as? String else { return result(failure(errSecParam)) }
      let status = write(Data(text.utf8))
      result(status == errSecSuccess ? nil : failure(status))
    case "delete":
      let status = SecItemDelete(item as CFDictionary)
      result(status == errSecSuccess || status == errSecItemNotFound ? nil : failure(status))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func read() -> (OSStatus, String?) {
    var found: CFTypeRef?
    let status = SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found)
    return (status, (found as? Data).flatMap { String(data: $0, encoding: .utf8) })
  }

  private static func write(_ data: Data) -> OSStatus {
    let values: [CFString: Any] = [
      kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
    guard status == errSecItemNotFound else { return status }
    return SecItemAdd(item.merging(values) { $1 } as CFDictionary, nil)
  }

  @MainActor
  private static func unlocked() async {
    let unlocks = NotificationCenter.default.notifications(
      named: UIApplication.protectedDataDidBecomeAvailableNotification)
    if UIApplication.shared.isProtectedDataAvailable { return }
    for await _ in unlocks { return }
  }

  private static func failure(_ status: OSStatus) -> FlutterError {
    FlutterError(code: "keychain", message: "\(status)", details: nil)
  }
}
