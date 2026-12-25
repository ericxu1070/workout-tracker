import AVFoundation
import Photos
import UIKit

enum Timelapse {
  static let width = 720
  static let photoHeight = 960
  static let dateBand = 96
  static let height = photoHeight + dateBand
  static let fps = 30

  struct Frame {
    let under: Int
    let over: Int
    let alpha: Double

    var dated: Int { alpha < 0.5 ? under : over }
  }

  static func slotFrames(_ slotMs: Int) -> Int {
    max(1, Int((Double(slotMs * fps) / 1000).rounded()))
  }

  static func frame(_ frame: Int, _ slotFrames: Int, _ fade: Bool) -> Frame {
    let over = frame / slotFrames
    let into = Double(frame % slotFrames) / Double(slotFrames)
    return Frame(under: max(0, over - 1), over: over, alpha: over == 0 || !fade ? 1 : min(1, into * 2))
  }

  static func crop(_ width: Int, _ height: Int) -> CGRect {
    let w = min(width, height * Timelapse.width / photoHeight)
    let h = min(height, width * photoHeight / Timelapse.width)
    return CGRect(x: (width - w) / 2, y: (height - h) / 2, width: w, height: h)
  }

  static func align(_ parts: [Double]?) -> CGAffineTransform? {
    guard let parts, parts.count == 4 else { return nil }
    let (a, b, dx, dy) = (parts[0], parts[1], parts[2], parts[3])
    return CGAffineTransform(a: a, b: b, c: -b, d: a, tx: dx * Double(width), ty: dy * Double(width))
  }

  static func save(
    photos: [URL], dates: [String], slotMs: Int, fade: Bool, aligns: [CGAffineTransform?], folder: String
  ) async throws -> String {
    if !PhotoLibrary.shared.allowed {
      let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
      guard access == .authorized || access == .limited else {
        throw PhotoError("Photos is not allowed", code: "not_allowed")
      }
    }
    let out = try await make(photos: photos, dates: dates, slotMs: slotMs, fade: fade, aligns: aligns)
    defer { try? FileManager.default.removeItem(at: out) }
    var id: String?
    try await PHPhotoLibrary.shared().performChanges {
      guard
        let video = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: out)?
          .placeholderForCreatedAsset
      else { return }
      id = video.localIdentifier
      PhotoLibrary.shared.shelve(video, folder)
    }
    guard let id else { throw PhotoError("Could not save to Photos") }
    return id
  }

  static func make(
    photos: [URL], dates: [String], slotMs: Int, fade: Bool, aligns: [CGAffineTransform?]
  ) async throws -> URL {
    let out = FileManager.default.temporaryDirectory
      .appendingPathComponent("timelapse-\(Int(Date().timeIntervalSince1970 * 1000)).mp4")
    do {
      try await encode(photos: photos, dates: dates, slotMs: slotMs, fade: fade, aligns: aligns, out: out)
    } catch {
      try? FileManager.default.removeItem(at: out)
      throw error
    }
    return out
  }

  static func encode(
    photos: [URL], dates: [String], slotMs: Int, fade: Bool, aligns: [CGAffineTransform?], out: URL
  ) async throws {
    guard !photos.isEmpty, photos.count == dates.count, photos.count == aligns.count else {
      throw PhotoError("No photos to save")
    }
    let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoColorPropertiesKey: [
          AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
          AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
          AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: 6_000_000,
          AVVideoMaxKeyFrameIntervalKey: fps,
          AVVideoExpectedSourceFrameRateKey: fps,
        ],
      ])
    let buffers = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? PhotoError("Could not make the video") }
    writer.startSession(atSourceTime: .zero)
    let slot = slotFrames(slotMs)
    let total = photos.count * slot
    var held: [Int: UIImage] = [:]
    do {
      for next in 0..<total {
        while !input.isReadyForMoreMediaData {
          guard writer.status == .writing else { break }
          try await Task.sleep(nanoseconds: 5_000_000)
        }
        let shown = frame(next, slot, fade)
        held = held.filter { $0.key >= shown.under }
        for i in [shown.under, shown.over] where held[i] == nil {
          held[i] = try autoreleasepool { try decode(photos[i]) }
        }
        try autoreleasepool {
          let buffer = try draw(shown, held, dates, aligns, buffers.pixelBufferPool)
          let at = CMTime(value: CMTimeValue(next), timescale: CMTimeScale(fps))
          guard buffers.append(buffer, withPresentationTime: at) else {
            throw writer.error ?? PhotoError("Could not make the video")
          }
        }
      }
    } catch {
      writer.cancelWriting()
      throw error
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: CMTimeValue(total), timescale: CMTimeScale(fps)))
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? PhotoError("Could not make the video") }
  }

  private static func decode(_ photo: URL) throws -> UIImage {
    let name = photo.lastPathComponent
    guard let source = CGImageSourceCreateWithURL(photo as CFURL, nil),
      let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let w = about[kCGImagePropertyPixelWidth] as? Int, let h = about[kCGImagePropertyPixelHeight] as? Int
    else { throw PhotoError("Cannot read \(name)") }
    let longest = max(w, h) * min(2 * width, min(w, h)) / min(w, h)
    let upright = try ShrinkPhoto.decode(source, longest: longest, name: name)
    guard let cropped = upright.cropping(to: crop(upright.width, upright.height)) else {
      throw PhotoError("Cannot read \(name)")
    }
    return UIImage(cgImage: cropped)
  }

  private static func draw(
    _ frame: Frame, _ photos: [Int: UIImage], _ dates: [String], _ aligns: [CGAffineTransform?],
    _ pool: CVPixelBufferPool?
  ) throws -> CVPixelBuffer {
    var made: CVPixelBuffer?
    if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) }
    guard let buffer = made else { throw PhotoError("Could not make the video") }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard
      let canvas = CGContext(
        data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    else { throw PhotoError("Could not make the video") }
    canvas.translateBy(x: 0, y: CGFloat(height))
    canvas.scaleBy(x: 1, y: -1)
    canvas.interpolationQuality = .high
    UIGraphicsPushContext(canvas)
    defer { UIGraphicsPopContext() }
    canvas.setFillColor(UIColor.black.cgColor)
    canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let box = CGRect(x: 0, y: 0, width: width, height: photoHeight)
    func put(_ i: Int, _ alpha: Double) {
      canvas.saveGState()
      canvas.clip(to: box)
      if let align = aligns[i] { canvas.concatenate(align) }
      photos[i]?.draw(in: box, blendMode: .normal, alpha: alpha)
      canvas.restoreGState()
    }
    if frame.alpha < 1 { put(frame.under, 1) }
    put(frame.over, frame.alpha)
    let font = UIFont.boldSystemFont(ofSize: 44)
    let date = NSAttributedString(
      string: dates[frame.dated], attributes: [.font: font, .foregroundColor: UIColor.white])
    let baseline = CGFloat(height - dateBand / 2 + 16)
    date.draw(at: CGPoint(x: (CGFloat(width) - date.size().width) / 2, y: baseline - font.ascender))
    return buffer
  }
}
