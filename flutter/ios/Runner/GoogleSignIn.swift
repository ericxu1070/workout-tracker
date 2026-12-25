import AuthenticationServices
import CryptoKit
import Flutter

@MainActor
final class GoogleSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
  static let shared = GoogleSignIn()

  private struct Failure: Error {
    let code: String
    var message: String?
  }

  private var session: ASWebAuthenticationSession?

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "request":
      Task {
        do {
          result(try await request(call.arguments as? String ?? ""))
        } catch let e as Failure {
          result(FlutterError(code: e.code, message: e.message, details: nil))
        } catch {
          result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
        }
      }
    case "forget":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func request(_ clientId: String) async throws -> [String: String] {
    let suffix = ".apps.googleusercontent.com"
    guard clientId.range(of: "^[0-9a-z-]+\\.apps\\.googleusercontent\\.com$", options: .regularExpression) != nil
    else { throw Failure(code: "failed", message: "Not an iOS client id") }
    let scheme = "com.googleusercontent.apps.\(clientId.dropLast(suffix.count))"
    let redirect = "\(scheme):/oauthredirect"
    let nonce = try Self.random()
    let state = try Self.random()
    let verifier = try Self.random()

    let ask = Self.query([
      "client_id": clientId, "redirect_uri": redirect, "response_type": "code",
      "scope": "openid email profile", "prompt": "select_account", "state": state,
      "nonce": Self.sha256(nonce).map { String(format: "%02x", $0) }.joined(),
      "code_challenge": Self.base64url(Self.sha256(verifier)), "code_challenge_method": "S256",
    ])
    let page = Self.google("https://accounts.google.com/o/oauth2/v2/auth", standIn: "auth")
    let answer = try await signInPage(URL(string: "\(page)?\(ask)")!, scheme: scheme)
    guard answer.absoluteString.hasPrefix("\(redirect)?") else {
      throw Failure(code: "failed", message: "The answer came to another address")
    }
    let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func item(_ name: String) -> String? { items.first { $0.name == name }?.value }
    guard item("state") == state else { throw Failure(code: "failed", message: "The state does not match") }
    if item("error") == "access_denied" { throw Failure(code: "cancelled") }
    guard let code = item("code") else { throw Failure(code: "failed", message: item("error")) }

    let form = Self.query([
      "client_id": clientId, "code": code, "code_verifier": verifier,
      "grant_type": "authorization_code", "redirect_uri": redirect,
    ])
    return ["idToken": try await idToken(form), "nonce": nonce]
  }

  private func signInPage(_ page: URL, scheme: String) async throws -> URL {
    defer { session = nil }
    return try await withCheckedThrowingContinuation { continuation in
      var waiting: CheckedContinuation<URL, Error>? = continuation
      func finish(_ answer: Result<URL, Error>) {
        waiting?.resume(with: answer)
        waiting = nil
      }
      let session = ASWebAuthenticationSession(url: page, callbackURLScheme: scheme) { answer, error in
        if let answer {
          finish(.success(answer))
        } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
          finish(.failure(Failure(code: "cancelled")))
        } else {
          finish(.failure(Failure(code: "failed", message: error?.localizedDescription)))
        }
      }
      session.presentationContextProvider = self
      session.prefersEphemeralWebBrowserSession = true
      self.session = session
      if !session.start() {
        finish(.failure(Failure(code: "failed", message: "The sign-in page did not open")))
      }
    }
  }

  private func idToken(_ form: String) async throws -> String {
    var post = URLRequest(
      url: URL(string: Self.google("https://oauth2.googleapis.com/token", standIn: "token"))!, timeoutInterval: 30)
    post.httpMethod = "POST"
    post.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    post.httpBody = Data(form.utf8)
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession(configuration: .ephemeral).data(for: post)
    } catch {
      throw Failure(code: "offline", message: error.localizedDescription)
    }
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      let body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let token = body["id_token"] as? String
    else { throw Failure(code: "failed", message: "Google sent no ID token") }
    return token
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    Channels.top()?.view.window ?? ASPresentationAnchor()
  }

  private static func google(_ live: String, standIn path: String) -> String {
    #if DEBUG
      if let base = ProcessInfo.processInfo.environment["GOOGLE_STAND_IN"] { return "\(base)/\(path)" }
    #endif
    return live
  }

  private static func query(_ fields: [String: String]) -> String {
    var parts = URLComponents()
    parts.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
    return parts.percentEncodedQuery!.replacingOccurrences(of: "+", with: "%2B")
  }

  private static func random() throws -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
      throw Failure(code: "failed", message: "No random bytes")
    }
    return base64url(bytes)
  }

  private static func sha256(_ text: String) -> [UInt8] { Array(SHA256.hash(data: Data(text.utf8))) }

  private static func base64url(_ bytes: [UInt8]) -> String {
    Data(bytes).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }
}
