// Mönster från Misoki: Misoki/Widgets/Extension/MisokiControl.swift @ 2c4107c7
import AppIntents
import SwiftUI
import WidgetKit

/// Ditt ljud on or off from Control Center, the lock screen or the Action
/// Button. On while Ditt ljud plays (paused by a call counts). A tap runs
/// SetTonaRunningIntent in the app's process, which starts or stops the sound
/// without opening the app. Unbuilt and not device-tested.
struct TonaYourSoundControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: TonaWidgetState.controlKind,
                                   provider: TonaControlProvider(mode: .yourSound)) { running in
            ControlWidgetToggle("Ditt ljud", isOn: running, action: SetTonaRunningIntent(mode: .yourSound)) { isOn in
                Label(isOn ? String(localized: "Spelar") : String(localized: "Av"),
                      systemImage: TonaModeOption.yourSound.symbol)
            }
        }
        .displayName("Ditt ljud")
        .description("Startar och stoppar Ditt ljud.")
    }
}

/// Det tjuter nu with one tap, also from the lock screen (the spec's mode
/// table): ten minutes of the stronger band, the same way as on Hem.
struct TonaRingingNowControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: TonaWidgetState.ringingNowControlKind,
                                   provider: TonaControlProvider(mode: .ringingNow)) { running in
            ControlWidgetToggle("Det tjuter nu", isOn: running, action: SetTonaRunningIntent(mode: .ringingNow)) { isOn in
                Label(isOn ? String(localized: "Spelar") : String(localized: "Av"),
                      systemImage: TonaModeOption.ringingNow.symbol)
            }
        }
        .displayName("Det tjuter nu")
        .description("Startar och stoppar Det tjuter nu. Ljudet spelar i tio minuter.")
    }
}

/// Whether `mode` plays, as the app last wrote it (TonaWidgetState); off once
/// its timer has run out, also when the app could not write the stop.
struct TonaControlProvider: ControlValueProvider {
    let mode: TonaModeOption

    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        TonaWidgetState.load().showing(at: Date()).isRunning(mode)
    }
}
