// Mönster från Misoki: Misoki/Core/Audio/MaskV5/MaskV5Controller.swift @ 2c4107c7
import Foundation

/// Why `TonaAudioEngine.start` could not play. The person sees
/// `errorDescription`; `code` and `detail` are for the log only and never hold
/// audio, a file name or anything personal.
enum TonaAudioError: LocalizedError, Equatable {
    /// Tona may not use the microphone (the engine itself then plays without
    /// the room meter; a caller that needs the microphone uses this case).
    case microphonePermissionDenied
    /// No headphones, and the phone's speaker is not allowed (or the output is
    /// one Tona never plays through: the earpiece, AirPlay).
    case noSafeOutput
    /// iOS refused the audio session. `code` is "domain:code" of its error.
    case audioSession(code: String?)
    /// The graph could not be built; the detail is technical, for the log.
    case audioGraph(String)
    /// The engine did not start. `code` is "domain:code" of iOS's error.
    case engineStart(code: String?)

    /// Where a start was when an untyped error came, for `classify`.
    enum Stage {
        case audioSession
        case audioGraph
        case engineStart
    }

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            return String(localized: "Tona får inte använda mikrofonen. Du kan tillåta den under Inställningar › Tona.")
        case .noSafeOutput:
            return String(localized: "Anslut hörlurar, eller tillåt telefonens högtalare under Ljud.")
        case .audioSession:
            return String(localized: "Ljudet kunde inte starta. Avsluta samtal eller appar som spelar in och försök igen.")
        case .audioGraph:
            return String(localized: "Ljudet kunde inte starta på den här ljudutgången. Försök igen.")
        case .engineStart:
            return String(localized: "Ljudet kunde inte starta. Försök igen om en stund.")
        }
    }

    /// A short name for the log.
    var tag: String {
        switch self {
        case .microphonePermissionDenied: return "microphone_permission_denied"
        case .noSafeOutput: return "no_safe_output"
        case .audioSession: return "audio_session"
        case .audioGraph: return "audio_graph"
        case .engineStart: return "engine_start"
        }
    }

    /// The system error behind the failure, nil for Tona's own.
    var code: String? {
        switch self {
        case .audioSession(let code), .engineStart(let code):
            return code
        case .microphonePermissionDenied, .noSafeOutput, .audioGraph:
            return nil
        }
    }

    /// Tona's own technical reason (formats, nodes), for the log only.
    var detail: String? {
        if case .audioGraph(let detail) = self, !detail.isEmpty { return detail }
        return nil
    }

    /// One line for the log: the tag, then the code and the detail if any.
    var technicalDescription: String {
        var text = "audio failure: " + tag
        if let code { text += " (" + code + ")" }
        if let detail { text += ": " + detail }
        return text
    }

    /// "domain:code" of an error iOS gave.
    static func systemCode(_ error: Error) -> String {
        let ns = error as NSError
        return ns.domain + ":" + String(ns.code)
    }

    /// A typed error as it is; any other error by the stage it came in.
    static func classify(_ error: Error, stage: Stage) -> TonaAudioError {
        if let typed = error as? TonaAudioError { return typed }
        let code = systemCode(error)
        switch stage {
        case .audioSession: return .audioSession(code: code)
        case .audioGraph: return .audioGraph(code)
        case .engineStart: return .engineStart(code: code)
        }
    }
}
