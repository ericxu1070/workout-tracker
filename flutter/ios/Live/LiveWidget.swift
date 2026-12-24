import SwiftUI
import WidgetKit

@main
struct LiveWidgets: WidgetBundle {
  var body: some Widget {
    if #available(iOS 16.1, *) {
      LiveWidget()
    }
    QuickLogWidget()
    LogWeightWidget()
    LogFoodWidget()
    GymPassWidget()
    if #available(iOS 17.0, *) {
      PassNameWidget()
      PassBarcodeWidget()
    }
  }
}

private enum Shade {
  static let bg = Color(red: 0x11 / 255, green: 0x18 / 255, blue: 0x25 / 255)
  static let fg = Color(red: 0xD3 / 255, green: 0xDF / 255, blue: 0xF3 / 255)
  static let fg2 = Color(red: 0xA4 / 255, green: 0xB2 / 255, blue: 0xC8 / 255)
  static let accent = Color(red: 0x71 / 255, green: 0xAA / 255, blue: 0xFF / 255)
}

@available(iOS 16.1, *)
struct LiveWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveAttributes.self) { context in
      VStack(spacing: 8) {
        HStack {
          Title(context)
          Spacer()
          Elapsed(context)
        }
        Next(context)
      }
      .padding(16)
      .activityBackgroundTint(Shade.bg)
      .activitySystemActionForegroundColor(Shade.fg)
      .widgetURL(context.link)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { Title(context).padding(.leading, 8) }
        DynamicIslandExpandedRegion(.trailing) { Elapsed(context).padding(.trailing, 8) }
        DynamicIslandExpandedRegion(.bottom) { Next(context).padding(.horizontal, 8) }
      } compactLeading: {
        Mark(context)
      } compactTrailing: {
        Clock(context).frame(maxWidth: 56)
      } minimal: {
        Mark(context)
      }
      .widgetURL(context.link)
    }
  }
}

@available(iOS 16.1, *)
extension ActivityViewContext<LiveAttributes> {
  fileprivate var link: URL { AppLink.url(attributes.kind.rawValue) }

  fileprivate var over: Bool {
    guard #available(iOS 16.2, *) else { return false }
    return state.rest != nil && isStale
  }
}

@available(iOS 16.1, *)
private struct Mark: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    Image(systemName: context.attributes.kind == .workout ? "dumbbell.fill" : "figure.run")
      .foregroundColor(Shade.accent)
      .accessibilityLabel(context.state.title)
  }
}

@available(iOS 16.1, *)
private struct Title: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    Text(context.state.title).font(.headline).foregroundColor(Shade.fg).lineLimit(1)
  }
}

@available(iOS 16.1, *)
private struct Elapsed: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    Text(context.state.start, style: .timer)
      .font(context.attributes.kind == .workout ? .subheadline : .title2.weight(.semibold))
      .monospacedDigit()
      .foregroundColor(context.attributes.kind == .workout ? Shade.fg2 : Shade.accent)
      .multilineTextAlignment(.trailing)
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .frame(maxWidth: 160, alignment: .trailing)
  }
}

@available(iOS 16.1, *)
private struct Next: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    if context.attributes.kind == .workout {
      HStack(alignment: .firstTextBaseline) {
        Text(context.state.next ?? "").font(.subheadline).foregroundColor(Shade.fg)
          .lineLimit(3).minimumScaleFactor(0.7)
        Spacer()
        if context.over {
          Text("Rest over").font(.title3.weight(.semibold)).foregroundColor(Shade.accent)
        } else if let rest = context.state.rest {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Rest").font(.subheadline).foregroundColor(Shade.fg2)
            Countdown(rest).font(.title2.weight(.semibold)).frame(width: 72, alignment: .trailing)
          }
        }
      }
    }
  }
}

@available(iOS 16.1, *)
private struct Clock: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    if context.over {
      Text("Rest over").font(.caption2.weight(.semibold)).foregroundColor(Shade.accent)
    } else if let rest = context.state.rest {
      Countdown(rest)
    } else {
      Text(context.state.start, style: .timer)
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .foregroundColor(Shade.fg)
    }
  }
}

@available(iOS 16.1, *)
private struct Countdown: View {
  let rest: LiveAttributes.Rest

  init(_ rest: LiveAttributes.Rest) { self.rest = rest }

  var body: some View {
    Text(timerInterval: rest.start...rest.end, countsDown: true)
      .monospacedDigit()
      .multilineTextAlignment(.trailing)
      .foregroundColor(Shade.accent)
  }
}
