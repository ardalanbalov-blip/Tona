import Combine
import SwiftUI

/// Dagbok: how it is today (1 to 5) with an optional note, the trend over the
/// last 14 or 90 days, and the nights with sound in the same span. The diary
/// notes how the listener says it is; it measures nothing and claims nothing
/// about the sound. Everything is kept on the phone, never with us (`DiaryStore`).
struct DiaryView: View {
    @Environment(\.tona) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(DiaryStore.self) private var diary
    /// The span of the trend and of the nights with sound.
    @State private var period = DiaryPeriod.twoWeeks
    /// The start of today; moves on at midnight, when the app comes back on a
    /// new day, and when the time zone changes (the same date then starts at
    /// another instant; DiaryTodayCard keeps its note).
    @State private var today = Calendar.current.startOfDay(for: Date())

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.xl) {
                intro
                VStack(alignment: .leading, spacing: TonaSpace.s) {
                    sectionTitle(String(localized: "Hur är det i dag?"))
                    DiaryTodayCard(day: today)
                }
                VStack(alignment: .leading, spacing: TonaSpace.s) {
                    sectionTitle(String(localized: "Trend"))
                    periodPicker
                    DiaryTrendChart(period: period, today: today)
                }
                nightsSection
            }
            .padding(.horizontal, TonaSpace.m)
            .padding(.top, TonaSpace.xs)
            .padding(.bottom, TonaSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(palette.bg.ignoresSafeArea())
        // RootView puts each tab in its own NavigationStack; Dagbok uses its title, as Ljud and Mer do.
        .navigationTitle("Dagbok")
        .onAppear { refreshDay() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshDay() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            refreshDay()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: DispatchQueue.main)) { _ in
            refreshDay()
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: TonaSpace.xs) {
            Text("Följ hur du mår över tid. Dagboken sparas på telefonen, aldrig hos oss.")
                .font(.subheadline)
                .foregroundStyle(palette.text2)
                .fixedSize(horizontal: false, vertical: true)
            if diary.fellBackToMemory {
                Label {
                    Text("Dagboken kunde inte öppnas. Det du fyller i nu finns bara kvar tills appen stängs.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.footnote)
                .foregroundStyle(palette.warning)
            }
        }
    }

    private var periodPicker: some View {
        Picker("Period", selection: $period) {
            ForEach(DiaryPeriod.allCases) { item in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("diary.period")
    }

    // MARK: - Nights with sound

    private var nightsSection: some View {
        let count = diary.nights(lastDays: period.days, now: today)
        let minutes = Int(SoundSession.sleepSessionMinimum / 60)
        return VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Nätter med ljud"))
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                HStack(alignment: .firstTextBaseline, spacing: TonaSpace.s) {
                    Image(systemName: "moon.zzz")
                        .font(.body.weight(.medium))
                        .foregroundStyle(palette.accentText)
                        .accessibilityHidden(true)
                    Text("\(Int(count)) av de senaste \(Int(period.days)) nätterna")
                        .font(.headline)
                        .foregroundStyle(palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Paused time counts too (SoundSession), so "igång", not "spelat".
                Text("En natt med ljud räknas när Somna har varit igång i minst \(Int(minutes)) minuter.")
                    .font(.footnote)
                    .foregroundStyle(palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tonaCard()
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Helpers

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(palette.heading(.title3))
            .foregroundStyle(palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    private func refreshDay() {
        let now = Calendar.current.startOfDay(for: Date())
        if now != today { today = now }
    }
}

#Preview {
    NavigationStack { DiaryView() }
        .environment(DiaryStore(inMemory: true))
        .tonaAppearance()
}
