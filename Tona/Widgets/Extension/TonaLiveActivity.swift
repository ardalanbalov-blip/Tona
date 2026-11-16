// Mönster från Misoki: Misoki/Widgets/Extension/MisokiLiveActivity.swift @ 2c4107c7
import ActivityKit
import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// The Live Activity while Tona plays. Lock screen: the mode, the time left
/// when a timer runs (Somna, Det tjuter nu), Pausad while a call or removed
/// headphones pause the sound, and Stoppa. Dynamic Island: compact the mode's
/// symbol and the countdown, expanded the same as the lock screen. The app
/// starts, updates and ends it (TonaLiveActivityController); the countdown
/// runs on its own. Stale means the app stopped updating it, for example
/// because it was closed: it then says Stoppad and offers only Stoppa.
/// Unbuilt and not device-tested.
struct TonaLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TonaActivityAttributes.self) { context in
            TonaActivityLockScreenView(state: context.state, stale: context.isStale)
                .activitySystemActionForegroundColor(TonaActivityStyle.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(context.state.modeTitle)
                    } icon: {
                        Image(systemName: context.state.modeSymbol)
                    }
                    .font(.headline)
                    .foregroundStyle(TonaActivityStyle.islandAccent)
                    .lineLimit(1)
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TonaActivityStatus(state: context.state, stale: context.isStale,
                                       countdownWidth: TonaActivityStatus.islandCountdownWidth)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        // A timer text takes all the width it is offered (R7):
                        // the countdown gets a fixed width with its digits at
                        // the trailing edge, so every status sits flush right.
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Spacer(minLength: 0)
                        TonaActivityStopButton(tint: TonaActivityStyle.islandAccent)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.modeSymbol)
                    .foregroundStyle(TonaActivityStyle.islandAccent)
                    .accessibilityLabel(context.state.modeTitle)
            } compactTrailing: {
                TonaActivityCompactStatus(state: context.state, stale: context.isStale)
            } minimal: {
                Image(systemName: context.state.modeSymbol)
                    .foregroundStyle(TonaActivityStyle.islandAccent)
                    .accessibilityLabel(context.state.modeTitle)
            }
            .keylineTint(TonaActivityStyle.islandAccent)
        }
    }
}

/// Tona's accent, the deep blue-green of the app's palette (TonaPalette
/// accent #1F6F6B light, #6FBFB4 dark): both variants on the lock screen, the
/// dark one on the Dynamic Island's black. The extension does not compile the
/// app's design system, which uses app-only API.
enum TonaActivityStyle {
    private static let lightAccent = UIColor(red: 31.0 / 255.0, green: 111.0 / 255.0, blue: 107.0 / 255.0, alpha: 1)
    private static let darkAccent = UIColor(red: 111.0 / 255.0, green: 191.0 / 255.0, blue: 180.0 / 255.0, alpha: 1)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? TonaActivityStyle.darkAccent : TonaActivityStyle.lightAccent
    })
    static let islandAccent = Color(uiColor: darkAccent)
}

struct TonaActivityLockScreenView: View {
    let state: TonaActivityAttributes.ContentState
    /// The app stopped updating it: the sound is no longer known to play.
    var stale = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: state.modeSymbol)
                .font(.title2.weight(.medium))
                .foregroundStyle(TonaActivityStyle.accent)
                .frame(width: 44, height: 44)
                .background(Circle().fill(TonaActivityStyle.accent.opacity(0.14)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.modeTitle)
                    .font(.headline)
                    .lineLimit(1)
                TonaActivityStatus(state: state, stale: stale)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            TonaActivityStopButton(tint: TonaActivityStyle.accent)
        }
        .padding(16)
    }
}

/// Stoppad (stale), Pausad, the time left, or Spelar.
struct TonaActivityStatus: View {
    /// The countdown's width in the expanded Dynamic Island ("59:59" in
    /// .headline, which may shrink to 0.7 there).
    static let islandCountdownWidth: CGFloat = 56

    let state: TonaActivityAttributes.ContentState
    var stale = false
    /// A fixed width for the countdown; nil (the lock screen) lets it take
    /// the width it is offered, with the digits at the leading edge.
    var countdownWidth: CGFloat? = nil

    var body: some View {
        if stale {
            Text("Stoppad")
        } else if state.paused {
            Text("Pausad")
        } else if let range = state.countdown {
            HStack(spacing: 4) {
                Image(systemName: "timer")
                    .accessibilityHidden(true)
                Text(timerInterval: range, countsDown: true, showsHours: false)
                    .monospacedDigit()
                    .frame(width: countdownWidth)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Tid kvar"))
            .accessibilityValue(Text(timerInterval: range, countsDown: true, showsHours: false))
        } else {
            Text("Spelar")
        }
    }
}

/// The Dynamic Island's compact trailing: the countdown in a fixed width (a
/// timer text would take the whole island, R7), else a symbol.
struct TonaActivityCompactStatus: View {
    let state: TonaActivityAttributes.ContentState
    var stale = false

    var body: some View {
        if stale {
            Image(systemName: "stop.fill")
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("Stoppad"))
        } else if state.paused {
            Image(systemName: "pause.fill")
                .foregroundStyle(TonaActivityStyle.islandAccent)
                .accessibilityLabel(Text("Pausad"))
        } else if let range = state.countdown {
            Text(timerInterval: range, countsDown: true, showsHours: false)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 50, alignment: .trailing)
                .foregroundStyle(TonaActivityStyle.islandAccent)
                .accessibilityLabel(Text("Tid kvar"))
                .accessibilityValue(Text(timerInterval: range, countsDown: true, showsHours: false))
        } else {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundStyle(TonaActivityStyle.islandAccent)
                .accessibilityLabel(Text("Spelar"))
        }
    }
}

/// Stoppa, through StopFromActivityIntent in the app's process.
struct TonaActivityStopButton: View {
    let tint: Color

    var body: some View {
        Button(intent: StopFromActivityIntent()) {
            Image(systemName: "stop.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Stoppa"))
    }
}
