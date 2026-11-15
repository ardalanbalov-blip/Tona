// Kopierad från Misoki: Misoki/Core/Audio/InterruptionResume.swift @ 2c4107c7
import Foundation

/// How the sound comes back after a call, Siri or an alarm (not yet tested
/// on a device). Pure rules, tested without a session; `SoundSession` and its
/// sleep timer use them.
enum InterruptionResume {
    /// Seconds before the second and the third try when the sound could not
    /// start again after an interruption. Never more than three tries.
    static let retryDelays: [TimeInterval] = [0.5, 2.0]

    /// The wait before the next try after try `attempt` (0 is the first)
    /// failed; nil after the last one.
    static func retryDelay(after attempt: Int) -> TimeInterval? {
        retryDelays.indices.contains(attempt) ? retryDelays[attempt] : nil
    }

    /// The sleep timer keeps its end time when the sound stops or starts for
    /// one of these: a restart's stop, a wait for the headphones or for a call
    /// to end, and the start that resumes by itself after them. Every other
    /// start arms the timer from now and every other stop clears it.
    static func keepsTimer(running: Bool, restarting: Bool, resumedByItself: Bool,
                           waitingForHeadphones: Bool, awaitingInterruptionResume: Bool) -> Bool {
        (!running && restarting) || (running ? resumedByItself : (waitingForHeadphones || awaitingInterruptionResume))
    }
}
