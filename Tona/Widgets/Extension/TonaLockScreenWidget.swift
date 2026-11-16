// Mönster från Misoki: Misoki/Widgets/Extension/MisokiLockScreenWidget.swift @ 2c4107c7
import SwiftUI
import WidgetKit

/// The lock-screen widget: whether Tona plays and in which mode, with the
/// time left when a timer runs. A tap opens the app. Unbuilt and not
/// device-tested.
struct TonaLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TonaWidgetState.lockScreenKind, provider: TonaLockScreenProvider()) { entry in
            TonaLockScreenView(entry: entry)
        }
        .configurationDisplayName("Tona")
        .description("Visar om Tona spelar och i vilket läge.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

/// Top level, not nested: inside the provider a bare `Entry` names
/// TimelineProvider's associated type.
struct TonaLockScreenEntry: TimelineEntry {
    let date: Date
    let state: TonaWidgetState
}

/// One entry from the shared state, and with a timer a second one at its end
/// that shows stopped: the sound has stopped then, also when iOS suspended or
/// ended the app before it could say so. The app reloads the timeline
/// whenever what it shows changes (TonaWidgetState.publish), so it never
/// refreshes on its own; the countdown text runs without updates.
struct TonaLockScreenProvider: TimelineProvider {
    /// What the widget gallery shows: Ditt ljud playing.
    private var sample: TonaWidgetState {
        TonaWidgetState(running: true, modeID: TonaModeOption.yourSound.rawValue,
                        modeTitle: String(localized: "Ditt ljud"), modeSymbol: TonaModeOption.yourSound.symbol)
    }

    func placeholder(in context: Context) -> TonaLockScreenEntry {
        TonaLockScreenEntry(date: Date(), state: sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (TonaLockScreenEntry) -> Void) {
        let now = Date()
        completion(TonaLockScreenEntry(date: now, state: context.isPreview ? sample : TonaWidgetState.load().showing(at: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TonaLockScreenEntry>) -> Void) {
        let now = Date()
        let state = TonaWidgetState.load().showing(at: now)
        var entries = [TonaLockScreenEntry(date: now, state: state)]
        if state.running, let end = state.countdown?.upperBound {
            entries.append(TonaLockScreenEntry(date: end, state: state.showing(at: end)))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct TonaLockScreenView: View {
    let entry: TonaLockScreenEntry
    /// Not private: a private stored property would make the memberwise
    /// init(entry:) private too.
    @Environment(\.widgetFamily) var family

    private var state: TonaWidgetState { entry.state }

    private var symbol: String {
        state.running ? (state.modeSymbol ?? TonaModeOption.yourSound.symbol) : "waveform.slash"
    }

    /// The mode's title while it plays, else Spelar inte.
    private var statusLine: String {
        guard state.running else { return String(localized: "Spelar inte") }
        return state.modeTitle ?? String(localized: "Spelar")
    }

    var body: some View {
        content.containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: symbol)
                    .font(.title2)
                    .widgetAccentable()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Tona"))
            .accessibilityValue(statusLine)
        default:
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Tona")
                    .font(.headline)
                    .widgetAccentable()
                Text(statusLine)
                    .lineLimit(1)
                if state.running, let range = state.countdown {
                    HStack(spacing: 3) {
                        Image(systemName: "timer")
                            .accessibilityHidden(true)
                        Text(timerInterval: range, countsDown: true, showsHours: false)
                            .monospacedDigit()
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Tid kvar"))
                    .accessibilityValue(Text(timerInterval: range, countsDown: true, showsHours: false))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
