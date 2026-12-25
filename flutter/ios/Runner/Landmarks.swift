import Flutter
import Vision

/// Apple Vision's body pose and face detectors for `lib/account/landmarks.dart`: `find` reads the photo at `path` and answers each
/// landmark, or with `face` the eyes, as `[x, y, confidence]`, from 0 to 1 across and down the photo upright; empty when it shows no one.
enum Landmarks {
  private static let joints: [(String, VNHumanBodyPoseObservation.JointName)] = [
    ("leftEar", .leftEar), ("rightEar", .rightEar),
    ("leftShoulder", .leftShoulder), ("rightShoulder", .rightShoulder),
    ("leftHip", .leftHip), ("rightHip", .rightHip),
    ("leftAnkle", .leftAnkle), ("rightAnkle", .rightAnkle),
  ]

  /// Blocks while it reads, so it runs off the main thread. Given a file, Vision turns the photo upright by its EXIF itself.
  static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "find", let args = call.arguments as? [String: Any],
      let path = args["path"] as? String
    else { return result(FlutterMethodNotImplemented) }
    do {
      let photo = VNImageRequestHandler(url: URL(fileURLWithPath: path), options: [:])
      result(try args["face"] as? Bool == true ? eyes(photo) : body(photo))
    } catch {
      result(FlutterError(code: "landmarks", message: error.localizedDescription, details: nil))
    }
  }

  /// The tallest body's joints; one Vision did not find has no confidence.
  private static func body(_ photo: VNImageRequestHandler) throws -> [String: [Double]] {
    let request = VNDetectHumanBodyPoseRequest()
    try photo.perform([request])
    let bodies = try (request.results ?? []).map { one in
      try one.recognizedPoints(.all).filter { $0.value.confidence > 0 }
    }
    func height(_ points: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint]) -> CGFloat {
      let ys = points.values.map(\.y)
      return (ys.max() ?? 0) - (ys.min() ?? 0)
    }
    guard let points = bodies.max(by: { height($0) < height($1) }) else { return [:] }
    var found: [String: [Double]] = [:]
    for (name, joint) in joints {
      if let p = points[joint] { found[name] = at(p.location, p.confidence) }
    }
    return found
  }

  /// The largest face's eyes. Vision names them as the photo shows them, the app by the person's own left and right.
  private static func eyes(_ photo: VNImageRequestHandler) throws -> [String: [Double]] {
    let request = VNDetectFaceLandmarksRequest()
    try photo.perform([request])
    guard
      let face = request.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }),
      let marks = face.landmarks
    else { return [:] }
    var found: [String: [Double]] = [:]
    for (name, eye) in [("leftEye", marks.rightEye), ("rightEye", marks.leftEye)] {
      guard let outline = eye?.pointsInImage(imageSize: CGSize(width: 1, height: 1)),
        !outline.isEmpty
      else { continue }
      let n = CGFloat(outline.count)
      let middle = CGPoint(
        x: outline.reduce(0) { $0 + $1.x } / n, y: outline.reduce(0) { $0 + $1.y } / n)
      found[name] = at(middle, face.confidence)
    }
    return found
  }

  /// Vision measures the upright photo from its bottom left.
  private static func at(_ p: CGPoint, _ sure: Float) -> [Double] {
    [Double(p.x), 1 - Double(p.y), Double(sure)]
  }
}
