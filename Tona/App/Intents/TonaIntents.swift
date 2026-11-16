// Mönster från Misoki: Misoki/Features/Home/MisokiIntents.swift @ 2c4107c7
import AppIntents
import Foundation

// Siri, Shortcuts, Spotlight and the Action Button. Every intent runs in the
// app's process without opening the app: the sound session exists from launch
// (`TonaCommands`), so a start plays in the background. A start from the
// background plays without the microphone (`SoundSession` starts Följ
// rummet's meter only in the foreground). As LiveActivityIntents the starts
// may also begin the Live Activity in the background. Such a start can launch
// Tona in the background without any screen, so RootView's paywall lock never
// runs then: every start asks `AccessGate` first (the first run, then Tona
// Plus). A stop is always allowed. Unbuilt and not device-tested.

/// Starts the sound: Ditt ljud, or the mode asked for.
struct StartTonaIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Starta Tona"
    static let description: IntentDescription? = IntentDescription("Spelar Ditt ljud, eller läget du väljer, utan att öppna appen.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: LocalizedStringResource("Läge"), default: .yourSound)
    var mode: TonaModeOption

    @MainActor
    func perform() async throws -> some IntentResult {
        try await AccessGate.check()
        do {
            try TonaCommands.shared.start(mode.soundMode)
        } catch {
            throw TonaIntentRefusal(error)
        }
        return .result()
    }
}

/// Stops the sound with a short fade.
struct StopTonaIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Stoppa Tona"
    static let description: IntentDescription? = IntentDescription("Stoppar ljudet mjukt.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult {
        TonaCommands.shared.stop()
        return .result()
    }
}

/// One intent for the Action Button: stops whatever plays, else starts the mode.
struct ToggleTonaIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Starta eller stoppa Tona"
    static let description: IntentDescription? = IntentDescription("Stoppar ljudet om det spelar. Annars startar läget du väljer.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: LocalizedStringResource("Läge"), default: .yourSound)
    var mode: TonaModeOption

    @MainActor
    func perform() async throws -> some IntentResult {
        let commands = TonaCommands.shared
        // Only a start asks AccessGate, by toggleRunning's own rule: a mode
        // left paused after a call starts again, so it is checked too. A stop
        // is always allowed and never waits.
        let waiting = commands.session.mode.map { commands.waitsForStart($0) } ?? false
        if !TonaCommands.toggleStops(isRunning: commands.isRunning, waitsForStart: waiting) {
            try await AccessGate.check()
        }
        do {
            try commands.toggleRunning(mode.soundMode)
        } catch {
            throw TonaIntentRefusal(error)
        }
        return .result()
    }
}

/// Why Siri, Shortcuts or a control could not start the sound, said in
/// Tona's words instead of iOS's general error. The sound's own problems say
/// what the app says (`SoundSessionError.errorDescription`). `AccessGate`
/// decides the first two.
enum TonaIntentRefusal: Error, Equatable, CustomLocalizedStringResourceConvertible {
    /// The welcome pages and the first matching are not done yet: the
    /// listener first meets them, the microphone question and the advice
    /// about a comfortable level.
    case firstRunUnfinished
    /// No Tona Plus: no subscription, trial or code gives access now. The
    /// paywall is in the app, so the listener is sent there.
    case needsPlus
    case sound(SoundSessionError)

    init(_ error: Error) {
        if let own = error as? TonaIntentRefusal {
            self = own
        } else {
            self = .sound(SoundSessionError(error))
        }
    }

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .firstRunUnfinished:
            return LocalizedStringResource("Öppna Tona först och hitta din ton.")
        case .needsPlus:
            return LocalizedStringResource("Ljudet ingår i Tona Plus. Öppna Tona för att fortsätta.")
        case .sound(let error):
            // Already in the listener's language. Looked up as a key it gives
            // the same text or nothing, so it is shown as it is.
            return LocalizedStringResource(stringLiteral: error.errorDescription ?? String(localized: "Ljudet kunde inte starta. Försök igen om en stund."))
        }
    }
}
