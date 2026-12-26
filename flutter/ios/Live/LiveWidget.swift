import AppIntents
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
    LogWaterWidget()
    GymPassWidget()
    if #available(iOS 17.0, *) {
      PassNameWidget()
      PassBarcodeWidget()
    }
  }
}

@available(iOS 16.1, *)
private struct Shade {
  let bg: Color
  let fg: Color
  let fg2: Color
  let accent: Color

  init(_ colors: LiveAttributes.Colors) {
    bg = WidgetShade.rgb(colors.bg)
    fg = WidgetShade.rgb(colors.fg)
    fg2 = WidgetShade.rgb(colors.fg2)
    accent = WidgetShade.rgb(colors.accent)
  }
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
        SetButtons(context)
      }
      .padding(16)
      .activityBackgroundTint(context.shade.bg)
      .activitySystemActionForegroundColor(context.shade.fg)
      .widgetURL(context.link)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { Title(context).padding(.leading, 8) }
        DynamicIslandExpandedRegion(.trailing) { Elapsed(context).padding(.trailing, 8) }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 8) {
            Next(context)
            SetButtons(context)
          }
          .padding(.horizontal, 8)
        }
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

  fileprivate var shade: Shade { Shade(state.colors ?? .iris) }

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
      .foregroundColor(context.shade.accent)
      .accessibilityLabel(context.state.title)
  }
}

@available(iOS 16.1, *)
private struct Title: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    Text(context.state.title).font(.headline).foregroundColor(context.shade.fg).lineLimit(1)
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
      .foregroundColor(context.attributes.kind == .workout ? context.shade.fg2 : context.shade.accent)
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
        Text(context.state.next ?? "").font(.subheadline).foregroundColor(context.shade.fg)
          .lineLimit(2).minimumScaleFactor(0.7)
        Spacer()
        if context.over {
          Text("Rest over").font(.title3.weight(.semibold)).foregroundColor(context.shade.accent)
        } else if let rest = context.state.rest {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Rest").font(.subheadline).foregroundColor(context.shade.fg2)
            Countdown(rest, context.shade.accent).font(.title2.weight(.semibold))
              .frame(width: 72, alignment: .trailing)
          }
        }
      }
    }
  }
}

@available(iOS 16.1, *)
private struct SetButtons: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    if context.state.lost == true {
      Link(destination: context.link) { label("Not saved: open workout", context.shade.accent) }
    } else if #available(iOS 17.0, *), context.state.log != nil || context.state.undo != nil {
      HStack(spacing: 8) {
        if let log = context.state.log {
          Button(intent: TapSet(log.tap)) { label(log.label, context.shade.accent) }
        }
        if let undo = context.state.undo {
          Button(intent: TapSet(undo.tap)) { label(undo.label, context.shade.fg) }
            .frame(maxWidth: context.state.log == nil ? .infinity : 104)
        }
      }
      .buttonStyle(.plain)
    }
  }

  private func label(_ text: String, _ color: Color) -> some View {
    Text(text).font(.subheadline.weight(.semibold)).foregroundColor(color)
      .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
      .padding(.horizontal, 8)
      .frame(maxWidth: .infinity, minHeight: 44)
      .background(context.shade.fg.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
  }
}

@available(iOS 16.1, *)
private struct Clock: View {
  let context: ActivityViewContext<LiveAttributes>

  init(_ context: ActivityViewContext<LiveAttributes>) { self.context = context }

  var body: some View {
    if context.over {
      Text("Rest over").font(.caption2.weight(.semibold)).foregroundColor(context.shade.accent)
        .lineLimit(1).minimumScaleFactor(0.5)
    } else if let rest = context.state.rest {
      Countdown(rest, context.shade.accent)
    } else {
      Text(context.state.start, style: .timer)
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .foregroundColor(context.shade.fg)
    }
  }
}

@available(iOS 16.1, *)
private struct Countdown: View {
  let rest: LiveAttributes.Rest
  let color: Color

  init(_ rest: LiveAttributes.Rest, _ color: Color) {
    self.rest = rest
    self.color = color
  }

  var body: some View {
    Text(timerInterval: rest.start...rest.end, countsDown: true)
      .monospacedDigit()
      .multilineTextAlignment(.trailing)
      .foregroundColor(color)
  }
}
