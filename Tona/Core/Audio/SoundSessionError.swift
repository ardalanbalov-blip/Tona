import Foundation

/// Why `SoundSession` could not play. The texts are what the listener sees
/// (`SoundSession.message`).
enum SoundSessionError: LocalizedError, Equatable {
    case locked
    case microphonePermissionDenied
    case audioSession
    case engineStart
    case noSafeOutput
    case soundUnavailable

    /// The session's error for any error from the engine or the session.
    init(_ error: Error) {
        if let own = error as? SoundSessionError {
            self = own
            return
        }
        guard let audio = error as? TonaAudioError else {
            self = .engineStart
            return
        }
        switch audio {
        case .microphonePermissionDenied: self = .microphonePermissionDenied
        case .noSafeOutput: self = .noSafeOutput
        case .audioSession: self = .audioSession
        default: self = .engineStart
        }
    }

    /// The engine's cases use the same texts as `TonaAudioError` (one key each).
    var errorDescription: String? {
        switch self {
        case .locked:
            return String(localized: "Ljudet ingår i Tona Plus.")
        case .microphonePermissionDenied:
            return String(localized: "Tona får inte använda mikrofonen. Du kan tillåta den under Inställningar › Tona.")
        case .audioSession:
            return String(localized: "Ljudet kunde inte starta. Avsluta samtal eller appar som spelar in och försök igen.")
        case .engineStart:
            return String(localized: "Ljudet kunde inte starta. Försök igen om en stund.")
        case .noSafeOutput:
            return String(localized: "Anslut hörlurar, eller tillåt telefonens högtalare under Ljud.")
        case .soundUnavailable:
            return String(localized: "Ljudet kunde inte läsas. Välj ett annat ljud och försök igen.")
        }
    }
}
