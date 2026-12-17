import Foundation

/// Tona's links out of the app. Tona has no website yet: the terms are Apple's
/// standard licence agreement for apps (the same link as in the App Store
/// description), and the privacy text is the in-app Integritet page. The
/// published privacy policy gets its link here (`privacyPolicy`) once the
/// owner has a URL: a release blocker in `AppStore/release_checklist.md`,
/// section 0.
enum TonaLinks {
    /// Apple's standard EULA (Licensed Application End User License Agreement).
    static let terms: URL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}
