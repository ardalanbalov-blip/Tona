// Mönster från Misoki: Misoki/Features/Onboarding/OnboardingScreen.swift @ 2c4107c7
import AVFoundation
import SwiftUI
import UIKit

/// First run, before matching: what Tona does with the three texts the app
/// must show, that headphones give the best matching, then the microphone
/// question. Kept short, so the listener hears their own sound well within
/// three minutes of the first start.
struct OnboardingView: View {
    enum Page: Int, CaseIterable, Identifiable {
        case welcome, headphones, microphone
        var id: Int { rawValue }
    }

    private let onFinish: () -> Void
    @Environment(\.tona) private var palette
    @State private var page = Page.welcome.rawValue
    @State private var headphones = TonaAudioEngine.hasHeadphones()
    /// Decided when onboarding opens: a question iOS has already asked is not shown again.
    @State private var asksMicrophone = AVAudioApplication.shared.recordPermission == .undetermined
    /// iOS's microphone question is on screen.
    @State private var asking = false

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    private var pages: [Page] { asksMicrophone ? Page.allCases : [.welcome, .headphones] }
    private var lastPage: Int { pages.count - 1 }

    var body: some View {
        ZStack {
            palette.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    if page > 0 {
                        Button("Tillbaka") { withAnimation { page -= 1 } }
                            .font(.subheadline)
                            .foregroundStyle(palette.text2)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .disabled(asking)
                            .accessibilityIdentifier("onboarding.back")
                    }
                    Spacer()
                }
                .frame(minHeight: 44)
                .padding(.horizontal, TonaSpace.l)

                TabView(selection: $page) {
                    welcomePage.tag(Page.welcome.rawValue)
                    headphonesPage.tag(Page.headphones.rawValue)
                    if asksMicrophone {
                        microphonePage.tag(Page.microphone.rawValue)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: TonaSpace.xs) {
                    ForEach(pages) { item in
                        Capsule()
                            .fill(item.rawValue == page ? palette.accent : palette.hairline)
                            .frame(width: item.rawValue == page ? 22 : 8, height: 8)
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: page)
                .padding(.bottom, 20)
                .accessibilityHidden(true)

                // On the microphone page this is the main button (beside
                // Tillbaka), and it only shows iOS's own question (App Review
                // 5.1.1(iv)): never "Tillåt".
                Button(action: advance) {
                    Text(page < lastPage ? String(localized: "Nästa") : String(localized: "Fortsätt"))
                        .font(.headline)
                        .foregroundStyle(palette.onAction)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Capsule().fill(palette.action))
                        .opacity(asking ? 0.4 : 1)
                }
                .buttonStyle(.plain)
                .disabled(asking)
                .padding(.horizontal, TonaSpace.l)
                .padding(.bottom, TonaSpace.m)
                .accessibilityIdentifier(page < lastPage ? "onboarding.next" : "onboarding.continue")
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: AVAudioSession.routeChangeNotification) {
                headphones = TonaAudioEngine.hasHeadphones()
            }
        }
        .onChange(of: page) {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    /// Next page; on the last one, iOS's microphone question while it has not
    /// been asked, then on to matching whatever the answer.
    private func advance() {
        guard page >= lastPage else {
            withAnimation { page += 1 }
            return
        }
        guard asksMicrophone, AVAudioApplication.shared.recordPermission == .undetermined else {
            onFinish()
            return
        }
        asking = true
        AVAudioApplication.requestRecordPermission { _ in
            Task { @MainActor in
                asking = false
                onFinish()
            }
        }
    }

    // MARK: Pages

    private var welcomePage: some View {
        pageBody {
            symbol("waveform")
            title("Välkommen till Tona",
                  "Ljud som gör tinnitus lättare att leva med, anpassat efter hur din tinnitus låter.")
            row(symbol: "cross.case", "Tona ersätter inte vård.")
            row(symbol: "stethoscope",
                "Ny, ensidig eller pulserande tinnitus och plötslig hörselnedsättning ska undersökas av vården.")
            row(symbol: "speaker.wave.1", "Håll ljudet på en bekväm nivå.")
        }
    }

    private var headphonesPage: some View {
        pageBody {
            symbol("headphones")
            title("Hörlurar ger bäst matchning",
                  "Då hör du ljudet tydligt och i rätt öra. Det går också bra med telefonens högtalare.")
            TonaChipLabel(title: headphones ? String(localized: "Hörlurar anslutna") : String(localized: "Inga hörlurar anslutna"),
                          symbol: headphones ? "checkmark.circle.fill" : "headphones",
                          selected: headphones)
                .accessibilityIdentifier("onboarding.headphones")
        }
    }

    private var microphonePage: some View {
        pageBody {
            symbol("mic")
            title("Mikrofon",
                  "Mikrofonen mäter bara ljudnivån i rummet, så att ditt ljud kan följa den – inget spelas in, sparas eller skickas.")
            note("Utan mikrofon fungerar allt utom Följ rummet.")
        }
    }

    // MARK: Parts

    private func pageBody<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.m, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TonaSpace.l)
                .padding(.vertical, TonaSpace.s)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 40, weight: .light))
            .foregroundStyle(palette.accentText)
            .frame(height: 56)
            .accessibilityHidden(true)
    }

    private func title(_ text: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: TonaSpace.xs) {
            Text(text)
                .font(palette.heading(.largeTitle))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.body)
                .foregroundStyle(palette.text2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.bottom, TonaSpace.xxs)
    }

    private func row(symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: TonaSpace.m) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(palette.accentText)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text)
                .font(.body)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tonaCard()
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(palette.text2)
    }
}

#Preview {
    OnboardingView {}
        .tonaAppearance()
}
