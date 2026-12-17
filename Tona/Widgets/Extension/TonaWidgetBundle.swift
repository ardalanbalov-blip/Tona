// Mönster från Misoki: Misoki/Widgets/Extension/MisokiWidgetBundle.swift @ 2c4107c7
import SwiftUI
import WidgetKit

/// The widget extension: two controls, Ditt ljud and Det tjuter nu (Control
/// Center, the lock screen and the Action Button), the lock-screen widget,
/// and the Live Activity with the Dynamic Island while Tona plays. The only
/// `@main` of the extension; Widgets/Shared has none. Unbuilt and not
/// device-tested.
@main
struct TonaWidgetBundle: WidgetBundle {
    var body: some Widget {
        TonaYourSoundControl()
        TonaRingingNowControl()
        TonaLockScreenWidget()
        TonaLiveActivity()
    }
}
