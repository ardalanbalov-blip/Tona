import SwiftUI

/// Hem: the large button for Ditt ljud, what plays now, the three modes under
/// it and the volume. Every start and stop goes through `TonaCommands`, so
/// Hem, widgets and Siri share one way to sound.
struct HomeView: View {
    @Environment(\.tona) private var palette
    @Environment(SoundSession.self) private var session
    @Environment(ProfileStore.self) private var profiles
    /// The text of a start that failed, shown in an alert.
    @State private var failure: String? = nil
    /// Counts the listener's own starts and stops on Hem: the selection
    /// haptic follows them, not a change of mode made elsewhere (a timer's
    /// end, Matcha om, Siri) while Hem stays mounted under another tab.
    @State private var taps = 0
    /// The length on Somna's card (`SleepChoice`); read again when Hem appears.
    @State private var sleepChoice = SleepChoice.load()
    @ScaledMetric(relativeTo: .largeTitle) private var playSize: CGFloat = 132

    /// The modes under the large button; Ditt ljud is the button itself.
    static let modes: [SoundMode] = [.ringingNow, .sleep, .focus]
    /// What "+5 min" adds to Det tjuter nu.
    static let extendMinutes = 5
    /// The large button never grows past this at the largest text sizes.
    private static let largestPlaySize: CGFloat = 200

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.l) {
                header
                playButton
                nowPlaying
                modeList
                volumeCard
            }
            .padding(.horizontal, TonaSpace.l)
            .padding(.top, TonaSpace.m)
            .padding(.bottom, TonaSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(palette.bg.ignoresSafeArea())
        // RootView puts each tab in a NavigationStack; Hem has its own header and no bar.
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: taps)
        .onAppear { sleepChoice = SleepChoice.load() }
        .alert("Ljudet kunde inte spelas", isPresented: failureShown, presenting: failure) { _ in
            Button("OK", role: .cancel) {}
        } message: { text in
            Text(text)
        }
    }

    // MARK: - Header and profile

    private var header: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            Text(verbatim: "Tona")
                .font(palette.heading(.largeTitle))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            profileRow
        }
    }

    /// The profile Tona plays, in short: the match, or Standardljud.
    private var profileRow: some View {
        let profile = profiles.current
        return HStack(alignment: .top, spacing: TonaSpace.s) {
            Image(systemName: "waveform")
                .font(.body.weight(.medium))
                .foregroundStyle(palette.accentText)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.isStandard ? String(localized: "Standardljud") : String(localized: "Din ton"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.text)
                Text(HomeFormat.profileDetails(profile))
                    .font(.subheadline)
                    .foregroundStyle(palette.text2)
                if profile.isStandard {
                    Text("Du kan matcha din ton under Mer.")
                        .font(.footnote)
                        .foregroundStyle(palette.text3)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(profileAccessibilityLabel(profile))
    }

    private func profileAccessibilityLabel(_ profile: TinnitusProfile) -> String {
        let title = profile.isStandard ? String(localized: "Standardljud") : String(localized: "Din ton")
        return title + ", " + HomeFormat.profileDetails(profile, separator: ", ")
    }

    // MARK: - Ditt ljud

    /// Ditt ljud plays, or is paused and will resume by itself: the button pauses it.
    private var yourSoundPlays: Bool { session.mode == .yourSound && !waitsForStart(.yourSound) }

    /// Paused after a call that iOS did not let resume: a tap starts the
    /// mode again (`TonaCommands.toggle`), so its button shows play.
    private func waitsForStart(_ mode: SoundMode) -> Bool {
        session.status == .interrupted(mode) && session.awaitsListener
    }

    private var playButton: some View {
        let size = min(playSize, Self.largestPlaySize)
        return VStack(spacing: TonaSpace.s) {
            Button {
                run { try TonaCommands.shared.toggle(.yourSound) }
            } label: {
                Image(systemName: yourSoundPlays ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(palette.onAction)
                    // The play triangle looks centred a little right of the middle.
                    .offset(x: yourSoundPlays ? 0 : size * 0.03)
                    .frame(width: size, height: size)
                    .background(Circle().fill(palette.action))
                    .contentShape(Circle())
            }
            .buttonStyle(HomePressStyle())
            .accessibilityLabel(yourSoundPlays ? String(localized: "Pausa Ditt ljud") : String(localized: "Spela Ditt ljud"))
            .accessibilityValue(stateText(for: .yourSound) ?? String())
            .accessibilityIdentifier("home.play")
            Text(SoundMode.yourSound.title)
                .font(palette.heading(.title2))
                .foregroundStyle(palette.text)
                .accessibilityHidden(true)
            Text(HomeFormat.detail(for: .yourSound))
                .font(.subheadline)
                .foregroundStyle(palette.text2)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - What plays now

    private var showsNowPlaying: Bool {
        session.isPlaying || session.status == .previewing || session.message != nil
    }

    @ViewBuilder private var nowPlaying: some View {
        if showsNowPlaying {
            VStack(alignment: .leading, spacing: TonaSpace.s) {
                if let mode = session.mode {
                    stateRow(symbol: mode.symbol, title: mode.title, state: stateText(for: mode))
                } else if session.status == .previewing {
                    stateRow(symbol: "headphones", title: String(localized: "Provlyssnar"), state: nil)
                }
                if let timer = session.timer {
                    timerRow(timer)
                    if session.mode == .sleep {
                        Text(HomeFormat.fadesOverLastFiveMinutes(timer)
                             ? String(localized: "Ljudet tonar ned under de sista fem minuterna.")
                             : String(localized: "Ljudet tonar ned mjukt mot slutet."))
                            .font(.footnote)
                            .foregroundStyle(palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if session.followRoomActive {
                    Label("Följer rummet", systemImage: "ear")
                        .font(.footnote)
                        .foregroundStyle(palette.text2)
                }
                if let message = session.message {
                    Label {
                        Text(message)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .font(.footnote)
                    .foregroundStyle(palette.warning)
                }
                if session.awaitsListener {
                    // The mode's button starts it again; this ends the pause without sound.
                    Button {
                        run { TonaCommands.shared.stop() }
                    } label: {
                        Text("Stoppa")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.accentText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.stop")
                }
            }
            .tonaCard()
            .accessibilityElement(children: .contain)
        }
    }

    private func stateRow(symbol: String, title: String, state: String?) -> some View {
        HStack(spacing: TonaSpace.s) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(palette.accentText)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(palette.text)
                if let state {
                    Text(state)
                        .font(.subheadline)
                        .foregroundStyle(palette.text2)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// The time left, once a second; "+5 min" while Det tjuter nu plays.
    private func timerRow(_ timer: SleepTimer) -> some View {
        HStack(spacing: TonaSpace.s) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Label {
                    Text("\(String(HomeFormat.clock(timer.remaining(at: context.date)))) kvar")
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "timer")
                }
                .font(.subheadline)
                .foregroundStyle(palette.text2)
            }
            Spacer(minLength: TonaSpace.xs)
            if session.mode == .ringingNow {
                Button {
                    session.extendTimer(minutes: Self.extendMinutes)
                } label: {
                    TonaChipLabel(title: String(localized: "\(Int(Self.extendMinutes)) min"), symbol: "plus")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Förläng med \(Int(Self.extendMinutes)) minuter"))
                .accessibilityIdentifier("home.extend")
            }
        }
    }

    /// "Spelar" or "Pausad" for the mode that plays; nil for the others.
    private func stateText(for mode: SoundMode) -> String? {
        if session.status == .playing(mode) { return String(localized: "Spelar") }
        if session.status == .interrupted(mode) { return String(localized: "Pausad") }
        return nil
    }

    // MARK: - Modes

    private var modeList: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            Text("Lägen")
                .font(palette.heading(.title3))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            ForEach(Self.modes) { mode in
                modeCard(mode)
            }
        }
    }

    /// A mode as a card: a tap starts it, or stops it when it is the one
    /// playing. A mode left paused after a call stays marked and starts again.
    /// Somna's card also holds its length (`sleepCard`).
    @ViewBuilder private func modeCard(_ mode: SoundMode) -> some View {
        if mode == .sleep {
            sleepCard
        } else {
            plainModeCard(mode)
        }
    }

    /// The whole card is the mode's button.
    private func plainModeCard(_ mode: SoundMode) -> some View {
        let shape = RoundedRectangle(cornerRadius: TonaRadius.card, style: .continuous)
        let row = modeRow(mode)
            .frame(minHeight: 44)
            .tonaCard()
            .overlay(shape.strokeBorder(palette.accent, lineWidth: 2).opacity(session.mode == mode ? 1 : 0))
            .contentShape(shape)
        return modeButton(mode, label: row)
    }

    /// Somna: the mode's button and, under it, how long it plays. The length
    /// can be chosen before Somna starts and while it plays.
    private var sleepCard: some View {
        let shape = RoundedRectangle(cornerRadius: TonaRadius.card, style: .continuous)
        let row = modeRow(.sleep)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        return VStack(alignment: .leading, spacing: TonaSpace.s) {
            modeButton(.sleep, label: row)
            Rectangle()
                .fill(palette.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
            sleepLength
        }
        .tonaCard()
        .overlay(shape.strokeBorder(palette.accent, lineWidth: 2)
            .opacity(session.mode == .sleep ? 1 : 0)
            .allowsHitTesting(false))
        .accessibilityElement(children: .contain)
    }

    /// A mode's symbol, title, line and state, with play or stop at the end.
    private func modeRow(_ mode: SoundMode) -> some View {
        let active = session.mode == mode
        let stops = active && !waitsForStart(mode)
        let state = stateText(for: mode)
        return HStack(spacing: TonaSpace.m) {
            Image(systemName: mode.symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(active ? palette.onAccent : palette.accentText)
                .frame(width: 44, height: 44)
                .background(Circle().fill(active ? palette.accent : palette.accentFaint))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(.headline)
                    .foregroundStyle(palette.text)
                Text(HomeFormat.detail(for: mode))
                    .font(.subheadline)
                    .foregroundStyle(palette.text2)
                if let state {
                    Text(state)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accentText)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: TonaSpace.xs)
            Image(systemName: stops ? "stop.fill" : "play.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.accentText)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
        }
    }

    /// The mode's start and stop button around `label`, with its VoiceOver texts.
    private func modeButton<Content: View>(_ mode: SoundMode, label: Content) -> some View {
        let active = session.mode == mode
        let stops = active && !waitsForStart(mode)
        return Button {
            run { try TonaCommands.shared.toggle(mode) }
        } label: {
            label
        }
        .buttonStyle(HomePressStyle())
        .accessibilityLabel(mode.title)
        .accessibilityValue(stateText(for: mode) ?? HomeFormat.detail(for: mode))
        .accessibilityHint(stops ? String(localized: "Stoppar läget.") : String(localized: "Startar läget."))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("home.mode.\(mode.rawValue)")
    }

    // MARK: - Somna's length

    /// How long Somna plays (`SleepDuration.sleepChoices`), as a chip that
    /// opens a menu; under the caption when the row is too narrow (large text).
    private var sleepLength: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: TonaSpace.s) {
                sleepLengthCaption
                Spacer(minLength: TonaSpace.xs)
                sleepLengthMenu
            }
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                sleepLengthCaption
                sleepLengthMenu
            }
        }
    }

    private var sleepLengthCaption: some View {
        Text("Timer")
            .font(.subheadline)
            .foregroundStyle(palette.text2)
            .accessibilityHidden(true)
    }

    private var sleepLengthMenu: some View {
        Menu {
            Picker("Timer", selection: sleepChoiceBinding) {
                ForEach(SleepDuration.sleepChoices) { choice in
                    Text(choice.title).tag(choice)
                }
            }
        } label: {
            TonaChipLabel(title: sleepChoice.title, symbol: "timer")
        }
        .accessibilityLabel(String(localized: "Timer för Somna"))
        .accessibilityValue(sleepChoice.spokenTitle)
        .accessibilityHint(String(localized: "Väljer hur länge Somna spelar."))
        .accessibilityIdentifier("home.sleep.length")
    }

    private var sleepChoiceBinding: Binding<SleepDuration> {
        Binding(get: { sleepChoice }, set: { chooseSleepLength($0) })
    }

    /// Remembers the length for the next start (`SleepChoice`, also Siri and
    /// the controls). While Somna plays, the new length applies at once and
    /// counts from now, fading as Somna does (`SoundSession.setTimer`).
    private func chooseSleepLength(_ choice: SleepDuration) {
        sleepChoice = choice
        SleepChoice.save(choice)
        if session.mode == .sleep { session.setTimer(choice) }
    }

    // MARK: - Volume

    private var volumeBinding: Binding<Double> {
        Binding(get: { session.volumeDB }, set: { session.volumeDB = $0 })
    }

    private var volumeCard: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            Text("Volym")
                .font(palette.heading(.title3))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                TonaVolumeSlider(title: String(localized: "Volym"), value: volumeBinding,
                                 scale: TonaVolumeScale(range: SoundSettings.volumeRange, normalDB: 0, loudDB: nil),
                                 identifier: "home.volume")
                Text("Telefonens volym gäller också. Håll ljudet på en bekväm nivå.")
                    .font(.footnote)
                    .foregroundStyle(palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .tonaCard()
        }
    }

    // MARK: - Actions

    private var failureShown: Binding<Bool> {
        Binding(get: { failure != nil }, set: { shown in if !shown { failure = nil } })
    }

    /// Runs a start or stop; a failure is shown in the alert.
    private func run(_ action: () throws -> Void) {
        do {
            try action()
            taps += 1
        } catch {
            failure = SoundSessionError(error).errorDescription
            Haptics.warning()
        }
    }
}

/// The large button and the mode cards shrink a little while pressed.
private struct HomePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

#Preview {
    NavigationStack { HomeView() }
        .environment(TonaCommands.shared.session)
        .environment(TonaCommands.shared.profiles)
        .tonaAppearance()
}
