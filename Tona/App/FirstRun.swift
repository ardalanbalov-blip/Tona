import Foundation

/// Whether the first run is over: the welcome pages and the first matching, saved or skipped, which ends with
/// Ditt ljud. A Bool in UserDefaults, read and written with `@AppStorage(FirstRun.key)`; absent until then, so
/// RootView shows the first run again if Tona is closed before it ends.
enum FirstRun {
    static let key = "tona.firstrun.done"
}
