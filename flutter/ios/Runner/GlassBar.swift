import Flutter
import UIKit

/// The system's own tab bar, whose Liquid Glass bends the Flutter page under it.
@available(iOS 26.0, *)
final class GlassBar: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(_ messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments: Any?) -> FlutterPlatformView {
    GlassBarView(
      frame, arguments as? [String: Any] ?? [:],
      FlutterMethodChannel(name: "dev.gzclp.tracker/tab_bar/\(id)", binaryMessenger: messenger))
  }
}

/// Keeps VoiceOver off its disabled item, the gap for the Track button.
private final class GapTabBar: UITabBar {
  override func layoutSubviews() {
    super.layoutSubviews()
    skip(self)
  }

  private func skip(_ view: UIView) {
    if let control = view as? UIControl, !control.isEnabled {
      control.isAccessibilityElement = false
      control.accessibilityElementsHidden = true
    } else {
      view.subviews.forEach(skip)
    }
  }
}

@available(iOS 26.0, *)
private final class GlassBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let box: UIView
  private let bar = GapTabBar()
  private let channel: FlutterMethodChannel
  private var selected = 0

  init(_ frame: CGRect, _ args: [String: Any], _ channel: FlutterMethodChannel) {
    box = UIView(frame: frame)
    self.channel = channel
    super.init()
    bar.traitOverrides.horizontalSizeClass = .compact
    bar.traitOverrides.verticalSizeClass = .regular
    bar.delegate = self
    let gap = args["gap"] as? Double ?? 0
    bar.items = (args["tabs"] as? [String] ?? []).enumerated().map { i, name in
      guard name.isEmpty else {
        return UITabBarItem(title: name, image: UIImage(named: "Tab\(name)"), tag: i)
      }
      let blank = UIGraphicsImageRenderer(size: CGSize(width: gap, height: 1)).image { _ in }
      let item = UITabBarItem(title: nil, image: blank, tag: i)
      item.isEnabled = false
      return item
    }
    box.addSubview(bar)
    bar.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      bar.topAnchor.constraint(equalTo: box.topAnchor, constant: args["top"] as? Double ?? 0),
      bar.leadingAnchor.constraint(equalTo: box.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: box.trailingAnchor),
    ])
    show(args)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.show(call.arguments as? [String: Any] ?? [:])
      result(nil)
    }
  }

  func view() -> UIView { box }

  private func show(_ args: [String: Any]) {
    selected = args["selected"] as? Int ?? 0
    bar.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    if let argb = args["fg"] as? Int {
      bar.tintColor = UIColor(
        red: Double(argb >> 16 & 255) / 255, green: Double(argb >> 8 & 255) / 255,
        blue: Double(argb & 255) / 255, alpha: 1)
    }
    select()
  }

  private func select() {
    if let item = bar.items?[selected], bar.selectedItem !== item { bar.selectedItem = item }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    guard item.isEnabled else { return DispatchQueue.main.async(execute: select) }
    selected = item.tag
    channel.invokeMethod("select", arguments: item.tag)
  }
}
