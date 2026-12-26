import Flutter
import Photos
import PhotosUI
import UniformTypeIdentifiers

/// The gallery of `flutter/lib/food/gallery.dart` in the Photos library: `Pictures/<root>/<a>/<b>` is the
/// album "<a>: <b>" in the folder "<root>", and a photo's name is its resource's original file name.
final class PhotoLibrary: NSObject {
  static let shared = PhotoLibrary()

  private struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }

  private let work = DispatchQueue(label: "dev.gzclp.tracker.photos", attributes: .concurrent)
  private let library = PHPhotoLibrary.self
  private var picking: ((Any?) -> Void)?

  private var cache: URL {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("gallery")
  }
  private var stash: URL { FileManager.default.temporaryDirectory.appendingPathComponent("picked") }

  /// Answers [call] when it is one of the gallery's; false leaves it to the caller.
  func handle(_ call: FlutterMethodCall, _ reply: @escaping FlutterResult) -> Bool {
    let args = call.arguments as? [String: Any] ?? [:]
    func text(_ key: String) -> String { args[key] as? String ?? "" }
    let result: (Any?) -> Void = { value in DispatchQueue.main.async { reply(value) } }
    func run(_ body: @escaping () throws -> Any?) {
      work.async {
        do { result(try body()) } catch { result(Self.error(error)) }
      }
    }
    switch call.method {
    case "galleryAccess":
      result(access())
    case "askGalleryAccess":
      ask(settings: args["settings"] as? Bool ?? true, result)
    case "galleryList":
      run {
        try self.list(
          text("folder"), deep: args["deep"] as? Bool ?? false, known: args["known"] as? [String: String] ?? [:])
      }
    case "galleryInsert":
      run {
        try self.insert(
          URL(fileURLWithPath: text("source")), text("name"), text("folder"),
          Date(timeIntervalSince1970: ((args["takenMs"] as? NSNumber)?.doubleValue ?? 0) / 1000))
      }
    case "galleryFetch":
      fetch(text("uri"), result)
    case "galleryMove":
      run { try self.move(args["uris"] as? [String] ?? [], text("folder")) }
    case "galleryDelete":
      run { try self.delete(args["uris"] as? [String] ?? []) }
    case "pickPhotos":
      pick(result)
    case "linkOpen":
      run { !self.allowed || self.stashed(text("uri")) != nil || self.asset(text("uri")) != nil }
    case "linkHold":
      run { self.asset(text("uri")) != nil }
    case "linkCopy":
      copy(text("uri"), URL(fileURLWithPath: text("out")), result)
    case "linkRelease":
      result(nil)
    default:
      return false
    }
    return true
  }

  private static func error(_ error: Error) -> FlutterError {
    FlutterError(code: "photos", message: error.localizedDescription, details: nil)
  }

  var allowed: Bool { library.authorizationStatus(for: .readWrite) == .authorized }

  private func access() -> String {
    switch library.authorizationStatus(for: .readWrite) {
    case .authorized: return "full"
    case .limited: return "partial"
    case .notDetermined: return "unasked"
    default: return "none"
    }
  }

  private func ask(settings: Bool, _ result: @escaping (Any?) -> Void) {
    let status = library.authorizationStatus(for: .readWrite)
    if status == .notDetermined {
      return library.requestAuthorization(for: .readWrite) { _ in result(self.access()) }
    }
    if settings && status != .authorized, let url = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(url)
    }
    result(access())
  }

  // MARK: Albums

  /// The Photos folder and album that stand for a gallery path.
  private func place(_ path: String) throws -> (root: String, album: String) {
    let parts = path.split(separator: "/", maxSplits: 3).map(String.init)
    guard parts.count >= 3, parts[0] == "Pictures" else { throw Failure("No album for \(path)") }
    return (parts[1], parts[2...].joined(separator: ": "))
  }

  private func folders(_ root: String) -> [PHCollectionList] {
    var found: [PHCollectionList] = []
    PHCollectionList.fetchCollectionLists(with: .folder, subtype: .regularFolder, options: nil)
      .enumerateObjects { folder, _, _ in
        if folder.localizedTitle == root { found.append(folder) }
      }
    return found
  }

  private func albums(_ root: String) -> [PHAssetCollection] {
    var found: [PHAssetCollection] = []
    for folder in folders(root) {
      PHCollection.fetchCollections(in: folder, options: nil).enumerateObjects { child, _, _ in
        if let album = child as? PHAssetCollection { found.append(album) }
      }
    }
    return found
  }

  /// The album [title] of the folder [root], or else the one the app shows as the same group, compared as
  /// `PhotoAlbum._key` does in Dart.
  private func album(_ root: String, _ title: String) -> PHAssetCollection? {
    func group(_ title: String) -> [String]? {
      guard let at = title.range(of: ": ") else { return nil }
      let name = title[at.upperBound...]
        .replacingOccurrences(of: #"^[\s.]+"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: #"[\\/:*?"<>|\x00-\x1f]"#, with: "-", options: .regularExpression)
      return [String(title[..<at.lowerBound]), name.isEmpty ? "-" : name.lowercased()]
    }
    let all = albums(root)
    return all.first { $0.localizedTitle == title }
      ?? group(title).flatMap { same in all.first { group($0.localizedTitle ?? "") == same } }
  }

  /// Adds [assets] to the album [title] of the folder [root], making either when it is missing; only inside a change block.
  private func add(_ assets: [PHObject], _ root: String, _ title: String) {
    if let album = album(root, title) {
      PHAssetCollectionChangeRequest(for: album)?.addAssets(assets as NSArray)
      return
    }
    let album = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
    album.addAssets(assets as NSArray)
    let folder =
      folders(root).first.flatMap { PHCollectionListChangeRequest(for: $0) }
      ?? PHCollectionListChangeRequest.creationRequestForCollectionList(withTitle: root)
    folder.addChildCollections([album.placeholderForCreatedAssetCollection] as NSArray)
  }

  /// Adds [asset] to the album of [path] when the app has full access; only inside a change block.
  func shelve(_ asset: PHObject, _ path: String) {
    guard allowed, let (root, title) = try? place(path) else { return }
    add([asset], root, title)
  }

  private func list(_ path: String, deep: Bool, known: [String: String]) throws -> [[String: Any]] {
    guard allowed else { throw Failure("No access to Photos") }
    let (root, title) = try place(path)
    var items: [[String: Any]] = []
    var listed = Set<String>()
    for album in albums(root) {
      guard let name = album.localizedTitle else { continue }
      let folder: String
      if name == title {
        folder = path
      } else if deep && name.hasPrefix("\(title): ") {
        folder = "\(path)/\(name.dropFirst(title.count + 2))"
      } else {
        continue
      }
      let images = PHFetchOptions()
      images.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.image.rawValue)
      images.includeHiddenAssets = true
      PHAsset.fetchAssets(in: album, options: images).enumerateObjects { asset, _, _ in
        if listed.insert(self.uri(asset)).inserted, let item = self.item(asset, folder) { items.append(item) }
      }
    }
    for asset in assets(known.keys.filter { !listed.contains($0) }) {
      if let item = item(asset, known[uri(asset)] ?? path) { items.append(item) }
    }
    return items
  }

  // MARK: Photos

  private func uri(_ asset: PHAsset) -> String { "ph://\(asset.localIdentifier)" }

  private func asset(_ uri: String) -> PHAsset? { assets([uri]).first }

  private func assets(_ uris: [String]) -> [PHAsset] {
    let status = library.authorizationStatus(for: .readWrite)
    guard status == .authorized || status == .limited else { return [] }
    var found: [PHAsset] = []
    let hidden = PHFetchOptions()
    hidden.includeHiddenAssets = true
    PHAsset.fetchAssets(withLocalIdentifiers: uris.map { String($0.dropFirst(5)) }, options: hidden)
      .enumerateObjects { asset, _, _ in found.append(asset) }
    return found
  }

  private func original(_ asset: PHAsset) -> PHAssetResource? {
    PHAssetResource.assetResources(for: asset).first { $0.type == .photo }
  }

  private func home(_ asset: PHAsset) -> URL {
    cache.appendingPathComponent(asset.localIdentifier.replacingOccurrences(of: "/", with: "_"))
  }

  /// A photo as Dart reads it. Its readable copy sits in a folder named for the asset, so the copy's own name saves
  /// asking Photos, which is slow, and an album change leaves its path alone.
  private func item(_ asset: PHAsset, _ folder: String) -> [String: Any]? {
    let home = self.home(asset)
    guard
      let name = (try? FileManager.default.contentsOfDirectory(atPath: home.path))?.first
        ?? original(asset)?.originalFilename
    else { return nil }
    let path = home.appendingPathComponent(name).path
    let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size]) as? NSNumber
    return ["uri": uri(asset), "name": name, "folder": folder, "size": size ?? 0, "path": path, "owned": true]
  }

  /// A new asset holding [source]'s bytes, in its album from the same transaction, read back.
  private func insert(_ source: URL, _ name: String, _ folder: String, _ taken: Date) throws -> [String: Any] {
    guard allowed else { throw Failure("No access to Photos") }
    let (root, title) = try place(folder)
    var id: String?
    try library.shared().performChangesAndWait {
      let made = PHAssetCreationRequest.forAsset()
      let options = PHAssetResourceCreationOptions()
      options.originalFilename = name
      made.addResource(with: .photo, fileURL: source, options: options)
      made.creationDate = taken
      guard let asset = made.placeholderForCreatedAsset else { return }
      id = asset.localIdentifier
      self.add([asset], root, title)
    }
    guard let id = id, let asset = asset("ph://\(id)"), original(asset)?.originalFilename == name,
      let item = item(asset, folder)
    else { throw Failure("Photos changed \(name)") }
    return item
  }

  /// Exports [uri]'s original bytes from Photos, and from iCloud when only it has them, to the path its item names.
  private func fetch(_ uri: String, _ result: @escaping (Any?) -> Void) {
    work.async {
      guard let asset = self.asset(uri), let original = self.original(asset) else {
        return result(Self.error(Failure("Photos no longer has this photo")))
      }
      let part = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      let options = PHAssetResourceRequestOptions()
      options.isNetworkAccessAllowed = true
      PHAssetResourceManager.default().writeData(for: original, toFile: part, options: options) { error in
        defer { try? FileManager.default.removeItem(at: part) }
        do {
          if let error = error { throw error }
          let home = self.home(asset)
          try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
          let out = home.appendingPathComponent(original.originalFilename)
          try FileHandle(forReadingFrom: part).synchronize()
          guard rename(part.path, out.path) == 0 else { throw Failure("Cannot write \(out.lastPathComponent)") }
          result(out.path)
        } catch {
          result(Self.error(error))
        }
      }
    }
  }

  private func move(_ uris: [String], _ folder: String) throws -> Bool {
    guard allowed else { return false }
    let (root, title) = try place(folder)
    let moving = assets(uris)
    if moving.isEmpty { return true }
    try library.shared().performChangesAndWait {
      let to = self.album(root, title)
      for album in self.albums(root) where album != to {
        PHAssetCollectionChangeRequest(for: album)?.removeAssets(moving as NSArray)
      }
      self.add(moving, root, title)
    }
    return true
  }

  /// Deletes [uris] once the user agrees to the system's question; false when they do not.
  private func delete(_ uris: [String]) throws -> Bool {
    guard allowed else { return false }
    let going = assets(uris)
    if going.isEmpty { return true }
    do {
      try library.shared().performChangesAndWait { PHAssetChangeRequest.deleteAssets(going as NSArray) }
    } catch let error as PHPhotosError where error.code == .userCancelled {
      return false
    }
    going.forEach { try? FileManager.default.removeItem(at: home($0)) }
    return true
  }

  // MARK: Picked photos

  private func stashed(_ uri: String) -> URL? {
    let file = stash.appendingPathComponent(uri.replacingOccurrences(of: "/", with: "_"))
    return FileManager.default.fileExists(atPath: file.path) ? file : nil
  }

  private func pick(_ result: @escaping (Any?) -> Void) {
    guard picking == nil, let top = Channels.top() else {
      return result(Self.error(Failure("Cannot open the photo picker")))
    }
    var configuration = PHPickerConfiguration(photoLibrary: .shared())
    configuration.filter = .images
    configuration.selectionLimit = 0
    configuration.preferredAssetRepresentationMode = .current
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = self
    picking = result
    top.present(picker, animated: true)
    picker.presentationController?.delegate = self
  }

  /// Makes [out] a copy of [uri] as `ShrinkPhoto` writes it, with the photo's own EXIF time.
  private func copy(_ uri: String, _ out: URL, _ result: @escaping (Any?) -> Void) {
    func write(_ source: URL) {
      let part = out.appendingPathExtension("part")
      defer {
        try? FileManager.default.removeItem(at: part)
        try? FileManager.default.removeItem(at: source)
      }
      do {
        try ShrinkPhoto.write(source: source, out: part, taken: nil, offset: nil)
        guard rename(part.path, out.path) == 0 else { throw Failure("Cannot write \(out.lastPathComponent)") }
        result(out.path)
      } catch {
        result(Self.error(error))
      }
    }
    work.async {
      if let file = self.stashed(uri) { return write(file) }
      guard let asset = self.asset(uri) else { return result(Self.error(Failure("Cannot read the photo"))) }
      let options = PHImageRequestOptions()
      options.isNetworkAccessAllowed = true
      options.deliveryMode = .highQualityFormat
      PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
        self.work.async {
          let file = out.appendingPathExtension("raw")
          do {
            guard let data else { throw Failure("Cannot read the photo") }
            try data.write(to: file)
            write(file)
          } catch {
            try? FileManager.default.removeItem(at: file)
            result(Self.error(error))
          }
        }
      }
    }
  }
}

extension PhotoLibrary: PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    picking?([String]())
    picking = nil
  }

  /// Keeps each picked photo's file, which needs no access to Photos, for the `linkCopy` that follows.
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let done = picking else { return }
    picking = nil
    try? FileManager.default.removeItem(at: stash)
    try? FileManager.default.createDirectory(at: stash, withIntermediateDirectories: true)
    let all = DispatchGroup()
    var uris: [String] = []
    for (index, result) in results.enumerated() {
      let uri = result.assetIdentifier.map { "ph://\($0)" } ?? "picked://\(index)"
      let file = stash.appendingPathComponent(uri.replacingOccurrences(of: "/", with: "_"))
      uris.append(uri)
      all.enter()
      result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { from, _ in
        if let from = from { try? FileManager.default.copyItem(at: from, to: file) }
        all.leave()
      }
    }
    all.notify(queue: .main) { done(uris) }
  }
}
