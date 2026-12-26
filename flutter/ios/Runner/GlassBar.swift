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

/// Keeps VoiceOver off its disabled item, the gap for the Track button, and
/// gives its last item [lastAction].
private final class GapTabBar: UITabBar {
  var lastAction: UIAccessibilityCustomAction?

  override func layoutSubviews() {
    super.layoutSubviews()
    skip(self)
    if let lastAction { last.forEach { $0.accessibilityCustomActions = [lastAction] } }
  }

  /// A page that opens under a held tab takes the bar away before UIKit ends
  /// the tabs' pressed scale.
  override func didMoveToWindow() {
    super.didMoveToWindow()
    tabs(self).forEach { $0.transform = .identity }
  }

  /// UIKit stacks two copies of each tab, and VoiceOver reads only one of them.
  private var last: [UIView] {
    let all = tabs(self)
    let end = all.map(x).max() ?? 0
    return all.filter { abs(x($0) - end) < 1 }
  }

  private func x(_ view: UIView) -> CGFloat { view.convert(view.bounds, to: self).midX }

  private func tabs(_ view: UIView) -> [UIView] {
    view is UIControl ? [view] : view.subviews.flatMap(tabs)
  }

  func lastHolds(_ point: CGPoint) -> Bool {
    last.contains { $0.convert($0.bounds, to: self).contains(point) }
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
private final class GlassBarView: NSObject, FlutterPlatformView, UITabBarDelegate,
  UIGestureRecognizerDelegate
{
  private let box: UIView
  private let bar = GapTabBar()
  private let channel: FlutterMethodChannel
  private var selected = 0
  private var holding = false

  init(_ frame: CGRect, _ args: [String: Any], _ channel: FlutterMethodChannel) {
    box = UIView(frame: frame)
    self.channel = channel
    super.init()
    bar.traitOverrides.horizontalSizeClass = .compact
    bar.traitOverrides.verticalSizeClass = .regular
    bar.delegate = self
    bar.items = (args["tabs"] as? [String] ?? []).enumerated().map { i, name in
      guard name.isEmpty else {
        return UITabBarItem(title: name, image: UIImage(named: "Tab\(name)"), tag: i)
      }
      let item = UITabBarItem(title: nil, image: nil, tag: i)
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
    if let name = args["holdLabel"] as? String {
      let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
      press.minimumPressDuration = args["holdSeconds"] as? Double ?? 0.5
      press.delegate = self
      bar.addGestureRecognizer(press)
      bar.lastAction = UIAccessibilityCustomAction(name: name) { [weak self] _ in
        self?.channel.invokeMethod("hold", arguments: nil)
        return true
      }
    }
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

  func gestureRecognizer(_ press: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    bar.lastHolds(touch.location(in: bar))
  }

  func gestureRecognizer(
    _ press: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
  ) -> Bool { true }

  @objc private func pressed(_ press: UILongPressGestureRecognizer) {
    switch press.state {
    case .began:
      holding = true
      channel.invokeMethod("hold", arguments: nil)
    case .ended, .cancelled, .failed:
      DispatchQueue.main.async { self.holding = false }
    default: break
    }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    guard item.isEnabled, !holding else { return DispatchQueue.main.async(execute: select) }
    selected = item.tag
    channel.invokeMethod("select", arguments: item.tag)
  }
}
