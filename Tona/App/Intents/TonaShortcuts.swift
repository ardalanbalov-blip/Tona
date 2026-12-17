// Mönster från Misoki: Misoki/Features/Home/MisokiIntents.swift @ 2c4107c7
import AppIntents

/// The phrases Siri and Spotlight know without setup. Every phrase names the
/// app (`\(.applicationName)`); their translations are in
/// Resources/AppShortcuts.xcstrings (Scripts/test_app_shortcuts.py checks
/// both). At most ten App Shortcuts. The phrases keep to plain words without
/// å, ä and ö, which the localization audit would take for app text.
struct TonaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTonaIntent(),
                    phrases: ["Starta \(.applicationName)",
                              "Spela \(.applicationName)",
                              "Starta \(\.$mode) i \(.applicationName)",
                              "Spela \(\.$mode) i \(.applicationName)"],
                    shortTitle: LocalizedStringResource("Starta"),
                    systemImageName: "play.fill")
        AppShortcut(intent: StopTonaIntent(),
                    phrases: ["Stoppa \(.applicationName)",
                              "Pausa \(.applicationName)"],
                    shortTitle: LocalizedStringResource("Stoppa"),
                    systemImageName: "stop.fill")
    }
}
