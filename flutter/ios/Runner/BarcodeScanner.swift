import AVFoundation
import Flutter
import UIKit
import Vision
import VisionKit

enum BarcodeScanner {
  struct Format {
    let name: String?
    let metadata: AVMetadataObject.ObjectType
    let vision: VNBarcodeSymbology
  }

  static let pass = [
    Format(name: "code128", metadata: .code128, vision: .code128),
    Format(name: "code39", metadata: .code39, vision: .code39),
    Format(name: "ean13", metadata: .ean13, vision: .ean13),
    Format(name: "qr", metadata: .qr, vision: .qr),
    Format(name: "pdf417", metadata: .pdf417, vision: .pdf417),
  ]

  static let food = [
    Format(name: nil, metadata: .ean13, vision: .ean13),
    Format(name: nil, metadata: .ean8, vision: .ean8),
    Format(name: nil, metadata: .upce, vision: .upce),
  ]

  static func formats(_ names: Any?) -> [Format] {
    let wanted = names as? [String] ?? []
    let found = pass.filter { wanted.contains($0.name!) }
    return found.isEmpty ? food : found
  }

  /// iOS reads a UPC-A code as the EAN-13 one with a 0 before it. Food is logged under its UPC-A digits, as on Android.
  static func reply(_ text: String, _ format: Format) -> [String: Any?] {
    let upcA = format.name == nil && format.metadata == .ean13 && text.count == 13 && text.hasPrefix("0")
    return [
      "raw": upcA ? String(text.dropFirst()) : text,
      "upcE": format.metadata == .upce,
      "format": format.name,
    ]
  }

  static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "scan" else { return result(FlutterMethodNotImplemented) }
    let wanted = formats(call.arguments)
    AVCaptureDevice.requestAccess(for: .video) { allowed in
      DispatchQueue.main.async {
        guard allowed else { return result(cannotStart("The camera is not allowed")) }
        guard let top = Channels.top(), let page = ScannerPage(wanted, result) else {
          return result(cannotStart("No camera reads codes"))
        }
        let shell = UINavigationController(rootViewController: page)
        shell.modalPresentationStyle = .fullScreen
        if UIAccessibility.isReduceMotionEnabled { shell.modalTransitionStyle = .crossDissolve }
        top.present(shell, animated: true)
      }
    }
  }

  static func cannotStart(_ why: String) -> FlutterError {
    FlutterError(code: "cannot_start", message: why, details: nil)
  }
}

private final class ScannerPage: UIViewController {
  private let formats: [BarcodeScanner.Format]
  private let camera: UIViewController
  private var answer: FlutterResult?

  init?(_ formats: [BarcodeScanner.Format], _ answer: @escaping FlutterResult) {
    self.formats = formats
    self.answer = answer
    if #available(iOS 16.0, *), DataScannerViewController.isSupported,
      DataScannerViewController.isAvailable
    {
      camera = DataScannerViewController(
        recognizedDataTypes: [.barcode(symbologies: formats.map(\.vision))],
        recognizesMultipleItems: false, isHighlightingEnabled: true)
    } else {
      guard let codes = CodeCamera(formats.map(\.metadata)) else { return nil }
      camera = codes
    }
    super.init(nibName: nil, bundle: nil)
    if #available(iOS 16.0, *), let scanner = camera as? DataScannerViewController {
      scanner.delegate = self
    } else if let codes = camera as? CodeCamera {
      codes.output.setMetadataObjectsDelegate(self, queue: .main)
    }
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    title = "Scan barcode"
    view.backgroundColor = .black
    navigationItem.leftBarButtonItem = UIBarButtonItem(
      systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.finish(nil) })
    addChild(camera)
    camera.view.frame = view.bounds
    camera.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(camera.view)
    camera.didMove(toParent: self)
    NotificationCenter.default.addObserver(
      self, selector: #selector(start), name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    start()
  }

  @objc private func start() {
    guard #available(iOS 16.0, *), let scanner = camera as? DataScannerViewController,
      !scanner.isScanning
    else { return }
    do {
      try scanner.startScanning()
    } catch {
      finish(BarcodeScanner.cannotStart(error.localizedDescription))
    }
  }

  private func finish(_ value: Any?) {
    guard let answer else { return }
    self.answer = nil
    presentingViewController?.dismiss(animated: true) { answer(value) }
  }

  private func read(_ text: String?, _ same: (BarcodeScanner.Format) -> Bool) {
    guard let text, let format = formats.first(where: same) else { return }
    finish(BarcodeScanner.reply(text, format))
  }
}

@available(iOS 16.0, *)
extension ScannerPage: DataScannerViewControllerDelegate {
  func dataScanner(
    _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
    allItems: [RecognizedItem]
  ) {
    for case .barcode(let code) in addedItems {
      read(code.payloadStringValue) { $0.vision == code.observation.symbology }
    }
  }

  func dataScanner(
    _ dataScanner: DataScannerViewController,
    becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable
  ) {
    finish(BarcodeScanner.cannotStart(error.localizedDescription))
  }
}

extension ScannerPage: AVCaptureMetadataOutputObjectsDelegate {
  func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    for case let code as AVMetadataMachineReadableCodeObject in metadataObjects {
      read(code.stringValue) { $0.metadata == code.type }
    }
  }
}

private final class CodeCamera: UIViewController {
  let output = AVCaptureMetadataOutput()
  private let session = AVCaptureSession()
  private let queue = DispatchQueue(label: "dev.gzclp.tracker.barcode")
  private lazy var preview = AVCaptureVideoPreviewLayer(session: session)

  init?(_ types: [AVMetadataObject.ObjectType]) {
    guard let device = AVCaptureDevice.default(for: .video),
      let input = try? AVCaptureDeviceInput(device: device),
      session.canAddInput(input), session.canAddOutput(output)
    else { return nil }
    super.init(nibName: nil, bundle: nil)
    session.addInput(input)
    session.addOutput(output)
    output.metadataObjectTypes = types.filter(output.availableMetadataObjectTypes.contains)
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    preview.videoGravity = .resizeAspectFill
    view.layer.addSublayer(preview)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview.frame = view.bounds
    if let turn = view.window?.windowScene?.interfaceOrientation,
      let way = AVCaptureVideoOrientation(rawValue: turn.rawValue)
    {
      preview.connection?.videoOrientation = way
    }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    queue.async { [session] in session.startRunning() }
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    queue.async { [session] in session.stopRunning() }
  }
}
