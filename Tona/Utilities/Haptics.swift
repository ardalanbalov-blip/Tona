// Kopierad (utdrag) från Misoki: Misoki/Utilities/Haptics.swift @ 2c4107c7
import UIKit

/// Taptic Engine feedback: a confirmation, a warning and a plain tap.
enum Haptics {
    @MainActor
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    @MainActor
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    @MainActor
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}
