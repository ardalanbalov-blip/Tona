// Mönster från Misoki: Misoki/Features/Home/MisokiIntents.swift @ 2c4107c7
import AppIntents
import Foundation

/// The four modes as Shortcuts, Siri and the controls name them. Compiled
/// into the app and the widget extension, so it may not use any app-only
/// type outside `#if !TONA_WIDGET_EXTENSION`. The raw values are
/// `SoundMode`'s. Display representations are literals, as the App Intents
/// metadata extractor requires.
enum TonaModeOption: String, AppEnum, CaseIterable {
    case yourSound, ringingNow, sleep, focus

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Läge"))
    static let caseDisplayRepresentations: [TonaModeOption: DisplayRepresentation] = [
        .yourSound: DisplayRepresentation(title: LocalizedStringResource("Ditt ljud")),
        .ringingNow: DisplayRepresentation(title: LocalizedStringResource("Det tjuter nu")),
        .sleep: DisplayRepresentation(title: LocalizedStringResource("Somna")),
        .focus: DisplayRepresentation(title: LocalizedStringResource("Fokus")),
    ]

    /// The mode's SF Symbol, the same as `SoundMode.symbol` (checked by
    /// TonaWidgetStateTests), for the extension, which cannot see SoundMode.
    var symbol: String {
        switch self {
        case .yourSound: return "waveform"
        case .ringingNow: return "bolt.heart"
        case .sleep: return "moon.zzz"
        case .focus: return "scope"
        }
    }
}

#if !TONA_WIDGET_EXTENSION
extension TonaModeOption {
    init(_ mode: SoundMode) {
        switch mode {
        case .yourSound: self = .yourSound
        case .ringingNow: self = .ringingNow
        case .sleep: self = .sleep
        case .focus: self = .focus
        }
    }

    var soundMode: SoundMode {
        switch self {
        case .yourSound: return .yourSound
        case .ringingNow: return .ringingNow
        case .sleep: return .sleep
        case .focus: return .focus
        }
    }
}
#endif
