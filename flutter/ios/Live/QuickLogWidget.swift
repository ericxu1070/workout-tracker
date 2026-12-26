import SwiftUI
import WidgetKit

private struct Quick {
  static let weight = Quick(title: "Log weight", icon: "scalemass.fill", action: "LOG_WEIGHT")
  static let food = Quick(title: "Log food", icon: "fork.knife", action: "LOG_FOOD")
  static let water = Quick(
    title: "+ cup", icon: "drop.fill", action: "LOG_WATER", spoken: "Log a cup of water")
  static let pass = Quick(title: "Gym pass", icon: "barcode", action: "OPEN_PASS")

  let title: String
  let icon: String
  let action: String
  var spoken: String?

  var link: URL { AppLink.url(action) }

  var lockScreen: some WidgetConfiguration {
    StaticConfiguration(kind: action, provider: Still()) { _ in
      ZStack {
        AccessoryWidgetBackground()
        Image(systemName: icon).font(.system(size: 24, weight: .semibold)).widgetAccentable()
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(spoken ?? title)
      .widgetURL(link)
      .widgetBackground(.clear)
    }
    .configurationDisplayName(spoken ?? title)
    .supportedFamilies([.accessoryCircular])
  }
}

struct LogWeightWidget: Widget {
  var body: some WidgetConfiguration { Quick.weight.lockScreen }
}

struct LogFoodWidget: Widget {
  var body: some WidgetConfiguration { Quick.food.lockScreen }
}

struct LogWaterWidget: Widget {
  var body: some WidgetConfiguration { Quick.water.lockScreen }
}

struct GymPassWidget: Widget {
  var body: some WidgetConfiguration { Quick.pass.lockScreen }
}

struct QuickLogWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "QuickLog", provider: Still()) { _ in
      QuickLogView()
    }
    .configurationDisplayName("Quick log")
    .description("Log weight, Log food, a cup of water and Gym pass")
    .supportedFamilies([.systemMedium])
    .contentMarginsDisabled()
  }
}

struct Still: TimelineProvider {
  struct Entry: TimelineEntry { let date = Date() }

  func placeholder(in context: Context) -> Entry { Entry() }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry()) }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    completion(Timeline(entries: [Entry()], policy: .never))
  }
}

struct WidgetShade {
  let bg: Color
  let tile: Color
  let fg: Color
  let accent: Color

  init(_ scheme: ColorScheme) {
    let dark = scheme == .dark
    bg = dark ? WidgetShade.rgb(0x181819) : WidgetShade.rgb(0xF0F0F1)
    tile = dark ? WidgetShade.rgb(0x272729) : WidgetShade.rgb(0xFDFDFE)
    fg = dark ? WidgetShade.rgb(0xDEDEE0) : WidgetShade.rgb(0x1F1F21)
    accent = dark ? WidgetShade.rgb(0xB39FFF) : WidgetShade.rgb(0x6647C0)
  }

  private static func rgb(_ hex: Int) -> Color {
    Color(
      red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}

extension View {
  @ViewBuilder func widgetBackground(_ color: Color) -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(color, for: .widget)
    } else {
      background(color)
    }
  }
}

private struct QuickLogView: View {
  @Environment(\.widgetRenderingMode) private var mode
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let shade = WidgetShade(scheme)
    HStack(spacing: 8) {
      ForEach([Quick.weight, .food, .water, .pass], id: \.action) { quick in
        Link(destination: quick.link) {
          VStack(spacing: 8) {
            Image(systemName: quick.icon)
              .font(.system(size: 28, weight: .semibold))
              .foregroundColor(shade.accent)
              .widgetAccentable()
              .frame(height: 32)
              .accessibilityHidden(true)
            Text(quick.title)
              .font(.subheadline.weight(.semibold))
              .foregroundColor(shade.fg)
              .lineLimit(1)
              .minimumScaleFactor(0.6)
              .accessibilityLabel(quick.spoken ?? quick.title)
          }
          .padding(4)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(ContainerRelativeShape().fill(shade.tile.opacity(mode == .fullColor ? 1 : 0.15)))
        }
      }
    }
    .padding(8)
    .widgetBackground(shade.bg)
  }
}
