import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 17.0, *)
struct PassChoice: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Gym pass"
  static let defaultQuery = PassQuery()

  let id: String
  let gym: String

  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(gym)") }
}

@available(iOS 17.0, *)
struct PassQuery: EntityQuery {
  func entities(for ids: [String]) async throws -> [PassChoice] {
    try await suggestedEntities().filter { ids.contains($0.id) }
  }

  func suggestedEntities() async throws -> [PassChoice] {
    (SharedPasses.read() ?? []).map { PassChoice(id: $0.id, gym: $0.gym) }
  }

  func defaultResult() async -> PassChoice? { try? await suggestedEntities().first }
}

@available(iOS 17.0, *)
struct PickPass: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Gym pass"

  @Parameter(title: "Gym pass") var pass: PassChoice?
}

@available(iOS 17.0, *)
struct PassProvider: AppIntentTimelineProvider {
  struct Entry: TimelineEntry {
    let date = Date()
    let pass: SharedPass?
  }

  func placeholder(in context: Context) -> Entry { Entry(pass: nil) }

  func snapshot(for pick: PickPass, in context: Context) async -> Entry {
    let all = SharedPasses.read() ?? []
    return Entry(pass: all.first { $0.id == pick.pass?.id } ?? all.first)
  }

  func timeline(for pick: PickPass, in context: Context) async -> Timeline<Entry> {
    Timeline(entries: [await snapshot(for: pick, in: context)], policy: .never)
  }
}

@available(iOS 17.0, *)
struct PassNameWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "PassName", intent: PickPass.self, provider: PassProvider()) { entry in
      PassName(pass: entry.pass)
    }
    .configurationDisplayName("Gym pass")
    .description("Opens your gym pass full screen, bright")
    .supportedFamilies([.systemSmall])
  }
}

@available(iOS 17.0, *)
struct PassBarcodeWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "PassBarcode", intent: PickPass.self, provider: PassProvider()) { entry in
      PassBarcode(pass: entry.pass)
    }
    .configurationDisplayName("Gym pass barcode")
    .description("Your gym pass barcode, ready for the scanner")
    .supportedFamilies([.systemMedium, .systemSmall])
    .contentMarginsDisabled()
  }
}

extension SharedPass {
  fileprivate static func link(_ pass: SharedPass?) -> URL {
    AppLink.url(pass.map { "OPEN_PASS:\($0.id)" } ?? "OPEN_PASS")
  }

  fileprivate func image(in size: CGSize, scale: CGFloat) -> UIImage? {
    guard cols > 0, rows > 0, bits.utf8.count == cols * rows else { return nil }
    let bars = cell == 0
    let quiet = bars ? 10 : 4
    let across = cols + 2 * quiet
    let down = rows * cell + 2 * quiet
    let (width, height) = (Int(size.width * scale), Int(size.height * scale))
    let module = min(width / across, bars ? Int.max : height / down)
    guard CGFloat(module) >= scale, height > 0 else { return nil }
    let pixels = CGSize(width: across * module, height: bars ? min(height, across * module / 2) : down * module)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let drawn = UIGraphicsImageRenderer(size: pixels, format: format).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: pixels))
      UIColor.black.setFill()
      for (i, bit) in bits.utf8.enumerated() where bit == UInt8(ascii: "1") {
        context.fill(
          CGRect(
            x: (quiet + i % cols) * module, y: bars ? 0 : (quiet + i / cols * cell) * module,
            width: module, height: bars ? Int(pixels.height) : cell * module))
      }
    }
    return drawn.cgImage.map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
  }
}

@available(iOS 17.0, *)
private struct PassName: View {
  @Environment(\.colorScheme) private var scheme
  let pass: SharedPass?

  var body: some View {
    let shade = WidgetShade(scheme)
    VStack(alignment: .leading, spacing: 8) {
      Image(systemName: "barcode")
        .font(.system(size: 28, weight: .semibold))
        .foregroundStyle(shade.accent)
        .widgetAccentable()
        .accessibilityHidden(true)
      Spacer(minLength: 0)
      Text(pass?.gym ?? (SharedPasses.read() == nil ? "Gym pass" : "Add your gym pass"))
        .font(.headline)
        .foregroundStyle(shade.fg)
        .lineLimit(3)
        .minimumScaleFactor(0.7)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .widgetURL(SharedPass.link(pass))
    .widgetBackground(shade.bg)
  }
}

@available(iOS 17.0, *)
private struct PassBarcode: View {
  @Environment(\.displayScale) private var scale
  @Environment(\.widgetRenderingMode) private var mode
  @Environment(\.showsWidgetContainerBackground) private var onHomeScreen
  let pass: SharedPass?

  var body: some View {
    GeometryReader { box in
      if onHomeScreen || mode == .accented, let pass, let bars = pass.image(
        in: CGSize(width: box.size.width - 16, height: box.size.height - 48), scale: scale)
      {
        VStack(spacing: 4) {
          Text(pass.gym)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: 20)
          Bars(image: bars)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .privacySensitive()
            .accessibilityLabel("\(pass.gym) barcode")
        }
        .padding(.horizontal, 16)
        .frame(width: box.size.width, height: box.size.height)
        .widgetURL(SharedPass.link(pass))
        .widgetBackground(.white)
      } else {
        PassName(pass: pass).padding(16)
      }
    }
  }
}

@available(iOS 17.0, *)
private struct Bars: View {
  let image: UIImage

  var body: some View {
    if #available(iOS 18.0, *) {
      Image(uiImage: image).widgetAccentedRenderingMode(.fullColor).fixedSize()
    } else {
      Image(uiImage: image).fixedSize()
    }
  }
}
