// Mönster från Misoki: Misoki/Features/Home/HomeRootView.swift @ 2c4107c7
import SwiftUI
import UIKit

/// The app's root. The first run shows the welcome pages, then the first matching, which ends with Ditt ljud.
/// After it come the tabs Hem, Ljud, Dagbok and Mer under Tona's full-width tab bar. Each tab has its own
/// NavigationStack and stays made once it has been chosen, so it keeps its place when another tab is chosen.
///
/// Without Tona Plus the paywall covers the tabs and their tab bar (an overlay, as in Misoki), from the end of the
/// first run: the listener has heard Ditt ljud before it shows, and the first run itself is never locked. While it
/// is up the sound is locked (`TonaCommands.setLocked`), and anything that starts anyway is stopped.
struct RootView: View {
    @Environment(\.tona) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(TonaPlusStore.self) private var plus
    @Environment(SoundSession.self) private var session
    @AppStorage(FirstRun.key) private var firstRunDone = false
    /// Where the first run is. Not saved: closed before it ends, Tona starts it again from the welcome pages.
    @State private var firstRunStep = FirstRunStep.welcome
    @State private var selectedTab = RootTab.home.rawValue
    /// The tabs chosen at least once: their pages stay made (`tabPage`).
    @State private var visitedTabs: Set<Int> = [RootTab.home.rawValue]
    /// The keyboard is up: the tab bar hides behind it, as the system's does.
    @State private var keyboardShown = false

    init() {}

    var body: some View {
        Group {
            if firstRunDone {
                tabs
            } else {
                firstRun
            }
        }
        // Under the paywall nothing takes a touch and VoiceOver reads nothing.
        .allowsHitTesting(!showsPaywall)
        .accessibilityHidden(showsPaywall)
        // Over the tabs and their tab bar; it cannot be closed.
        .overlay {
            if showsPaywall {
                PaywallView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: showsPaywall)
        .onChange(of: showsPaywall, initial: true) { _, locked in
            TonaCommands.shared.setLocked(locked)
            // A note being written on Dagbok: the keyboard goes with the screen beneath.
            if locked {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
        // Safety net: nothing may play while the paywall is up. The subscription is known only after the first
        // entitlement check, and sound started before it (or by anything else) stops once the paywall shows.
        .onChange(of: session.status) { _, status in
            if showsPaywall, status != .stopped { TonaCommands.shared.stop() }
        }
        .task(id: scenePhase) {
            // Renewals, expiry and codes redeemed outside the app.
            if scenePhase == .active { await plus.refresh() }
        }
        // TestFlight or App Store from Apple's signed app transaction (no prompt); until it answers, and on any
        // error, the receipt check.
        .task { await ListeningBuildFeatures.resolveEnvironment() }
    }

    /// The paywall: the first run is over (`firstRunDone`) and there is no Tona Plus (`plus.needsPaywall`, false
    /// until the first entitlement check has answered, so a subscriber never sees it flash).
    private var showsPaywall: Bool { firstRunDone && plus.needsPaywall }

    // MARK: First run

    private enum FirstRunStep {
        case welcome, matching
    }

    @ViewBuilder private var firstRun: some View {
        switch firstRunStep {
        case .welcome:
            OnboardingView(onFinish: {
                withAnimation(.easeInOut(duration: 0.3)) { firstRunStep = .matching }
            })
        case .matching:
            MatchingFlowView(isFirstRun: true, onFinish: {
                // Ditt ljud has played. The tabs follow; without Tona Plus the paywall covers them (`showsPaywall`).
                withAnimation(.easeInOut(duration: 0.3)) { firstRunDone = true }
            })
        }
    }

    // MARK: Tabs

    /// The raw values are ids, not positions: the existing tabs keep theirs, and the bar shows the tabs in
    /// `tabItems` order (Hem, Ljud, Dagbok, Mer).
    private enum RootTab: Int {
        case home = 0, sounds = 1, more = 2, diary = 3
    }

    private static let tabItems: [TonaTabBar.Item] = [
        .init(id: RootTab.home.rawValue, title: String(localized: "Hem"), symbol: "house",
              selectedSymbol: "house.fill", identifier: "root.tab.home"),
        .init(id: RootTab.sounds.rawValue, title: String(localized: "Ljud"), symbol: "waveform",
              selectedSymbol: "waveform", identifier: "root.tab.sounds"),
        .init(id: RootTab.diary.rawValue, title: String(localized: "Dagbok"), symbol: "book",
              selectedSymbol: "book.fill", identifier: "root.tab.diary"),
        .init(id: RootTab.more.rawValue, title: String(localized: "Mer"), symbol: "ellipsis.circle",
              selectedSymbol: "ellipsis.circle.fill", identifier: "root.tab.more"),
    ]

    /// The pages under the full-width tab bar. Only the chosen page shows, takes touches and is read by VoiceOver.
    private var tabs: some View {
        ZStack {
            tabPage(.home) { HomeView() }
            tabPage(.sounds) { SoundsView() }
            tabPage(.diary) { DiaryView() }
            tabPage(.more) { MoreView() }
        }
        .background(palette.bg.ignoresSafeArea())
        // An inset rises with the keyboard, so the bar would sit on top of it; it goes while the keyboard is up.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !keyboardShown {
                TonaTabBar(selection: $selectedTab, items: Self.tabItems)
            }
        }
        .onChange(of: selectedTab) { _, tab in _ = visitedTabs.insert(tab) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
    }

    /// A tab's page in its own NavigationStack, made the first time the tab is chosen and then kept.
    @ViewBuilder private func tabPage<Page: View>(_ tab: RootTab, @ViewBuilder page: () -> Page) -> some View {
        if visitedTabs.contains(tab.rawValue) || selectedTab == tab.rawValue {
            let shown = selectedTab == tab.rawValue
            let content = page()
            NavigationStack { content }
                .opacity(shown ? 1 : 0)
                .allowsHitTesting(shown)
                .accessibilityHidden(!shown)
        }
    }
}

#Preview {
    RootView()
        .environment(TonaCommands.shared.session)
        .environment(TonaCommands.shared.profiles)
        .environment(TonaCommands.shared.diary)
        .environment(TonaPlusStore())
        .tonaAppearance()
}
