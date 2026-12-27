import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct PhotoError: LocalizedError {
  let errorDescription: String?
  let code: String

  init(_ text: String, code: String = "files") {
    errorDescription = text
    self.code = code
  }
}

enum ShrinkPhoto {
  static let long = 1440
  static let quality = 0.82

  static func write(source: URL, out: URL, taken: String?, offset: String?) throws {
    guard let photo = CGImageSourceCreateWithURL(source as CFURL, nil),
      let about = CGImageSourceCopyPropertiesAtIndex(photo, 0, nil) as? [CFString: Any],
      let width = about[kCGImagePropertyPixelWidth] as? Int,
      let height = about[kCGImagePropertyPixelHeight] as? Int
    else { throw PhotoError("Cannot read \(source.lastPathComponent)") }
    let jpeg = CGImageSourceGetType(photo) as String? == UTType.jpeg.identifier
    if max(width, height) <= long && jpeg {
      if let taken {
        try stamp(photo, out, taken, offset)
      } else {
        try Data(contentsOf: source).write(to: out)
      }
      return
    }
    let upright = try decode(photo, longest: long, name: source.lastPathComponent)
    let exif = about[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
    let exifTimes =
      taken.map { times($0, offset) }
      ?? exif.filter { $0.key == kCGImagePropertyExifDateTimeOriginal || $0.key == kCGImagePropertyExifOffsetTimeOriginal }
    var properties: [CFString: Any] = [
      kCGImageDestinationLossyCompressionQuality: quality,
      kCGImagePropertyOrientation: 1,
      kCGImagePropertyExifDictionary: exifTimes,
    ]
    if let taken {
      properties[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFDateTime: taken]
    }
    guard let file = CGImageDestinationCreateWithURL(out as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw PhotoError("Cannot write \(out.lastPathComponent)") }
    CGImageDestinationAddImage(file, upright, properties as CFDictionary)
    guard CGImageDestinationFinalize(file) else { throw PhotoError("Cannot write \(out.lastPathComponent)") }
  }

  static func decode(_ photo: CGImageSource, longest: Int, name: String) throws -> CGImage {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: longest,
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(photo, 0, options as CFDictionary) else {
      throw PhotoError("Cannot read \(name)")
    }
    return image
  }

  private static func times(_ taken: String, _ offset: String?) -> [CFString: Any] {
    var times: [CFString: Any] = [
      kCGImagePropertyExifDateTimeOriginal: taken,
      kCGImagePropertyExifDateTimeDigitized: taken,
    ]
    if let offset {
      times[kCGImagePropertyExifOffsetTime] = offset
      times[kCGImagePropertyExifOffsetTimeOriginal] = offset
      times[kCGImagePropertyExifOffsetTimeDigitized] = offset
    }
    return times
  }

  private static func stamp(_ photo: CGImageSource, _ out: URL, _ taken: String, _ offset: String?) throws {
    let tags = CGImageMetadataCreateMutable()
    for (key, value) in times(taken, offset) {
      CGImageMetadataSetValueMatchingImageProperty(tags, kCGImagePropertyExifDictionary, key, value as CFTypeRef)
    }
    CGImageMetadataSetValueMatchingImageProperty(
      tags, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFDateTime, taken as CFString)
    let options: [CFString: Any] = [kCGImageDestinationMetadata: tags, kCGImageDestinationMergeMetadata: true]
    guard let file = CGImageDestinationCreateWithURL(out as CFURL, UTType.jpeg.identifier as CFString, 1, nil),
      CGImageDestinationCopyImageSource(file, photo, options as CFDictionary, nil)
    else { throw PhotoError("Cannot write \(out.lastPathComponent)") }
  }
}
