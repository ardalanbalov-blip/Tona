import AVFAudio
import SwiftUI
import UIKit

/// Ljud: the nature sound library ranked for the listener's pitch range, the
/// noise band's strength, the nature sound's level, Naturlig rymd and Följ
/// rummet. Settings are written as a whole: a copy of `session.settings` with
/// one field changed, assigned back (the session saves it and applies it).
struct SoundsView: View {
    @Environment(\.tona) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(SoundSession.self) private var session
    @Environment(ProfileStore.self) private var profiles
    /// The library shows every sound, not only the first ones.
    @State private var showsAll = false
    /// Följ rummet's range while its slider is dragged; nil otherwise.
    @State private var rangeDraft: Double? = nil
    /// The text of a preview that could not start, shown in an alert.
    @State private var failure: String? = nil
    @State private var microphoneAllowed = TonaAudioEngine.microphoneAllowed
    /// iOS has asked for the microphone before (allowed or not).
    @State private var microphoneAsked = AVAudioApplication.shared.recordPermission != .undetermined
    /// The microphone was just allowed: Följ rummet starts on the sound that
    /// plays once the app is active again (iOS's question makes it inactive).
    @State private var microphoneNewlyAllowed = false

    /// How long a tapped sound plays when nothing else plays, seconds.
    static let previewSeconds: TimeInterval = 8

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TonaSpace.xl) {
                librarySection
                bandSection
                natureSection
                spatialSection
                speakerSection
                followRoomSection
            }
            .padding(.horizontal, TonaSpace.m)
            .padding(.top, TonaSpace.xs)
            .padding(.bottom, TonaSpace.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(palette.bg.ignoresSafeArea())
        // RootView puts each tab in its own NavigationStack; Ljud uses its title, as Mer does.
        .navigationTitle("Ljud")
        .alert("Det gick inte att provlyssna", isPresented: failureShown, presenting: failure) { _ in
            Button("OK", role: .cancel) {}
        } message: { text in
            Text(text)
        }
        .onAppear { refreshMicrophone() }
        .onChange(of: scenePhase) { _, phase in
            // Back from Inställningar or from iOS's question: the permission may have changed.
            if phase == .active { refreshMicrophone() }
        }
    }

    // MARK: - Library

    private var librarySection: some View {
        // Without a match the order follows the standard sound's pitch, and
        // nothing is said to fit the listener's own.
        let standard = profiles.current.isStandard
        let range = profiles.current.pitchRange
        // pitch_fit.json, decoded once for the app (`PitchFit.bundled`).
        let ranked = SoundsScreenRules.ranked(NatureSoundLibrary.all, fit: PitchFit.bundled, range: range)
        let selected = SoundsScreenRules.selectedID(session.settings.natureSoundID)
        let rows = SoundsScreenRules.visible(ranked, expanded: showsAll, selectedID: selected)
        return VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Bibliotek"))
            if standard {
                note(String(localized: "Ordningen följer standardljudets ton. Matcha din ton under Mer, så ordnas ljuden efter din."))
            } else {
                VStack(alignment: .leading, spacing: TonaSpace.xxs) {
                    Label(range.title, systemImage: "waveform")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accentText)
                    note(String(localized: "Ljuden som passar ditt tonläge bäst står först."))
                }
                .accessibilityElement(children: .combine)
            }
            if session.message == SoundSessionError.soundUnavailable.errorDescription, let message = session.message {
                Label {
                    Text(message)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.footnote)
                .foregroundStyle(palette.warning)
            }
            VStack(alignment: .leading, spacing: 0) {
                libraryRow(id: nil, title: String(localized: "Lägets standard"),
                           detail: String(localized: "Varje läge spelar sitt eget ljud."), best: false,
                           selected: selected == nil, previewing: false)
                ForEach(rows) { sound in
                    hairline
                    libraryRow(id: sound.id, title: sound.title, detail: nil,
                               best: !standard && (PitchFit.bundled?.isBest(sound.id, for: range) ?? false),
                               selected: selected == sound.id, previewing: isPreviewing(sound))
                }
                if SoundsScreenRules.canExpand(ranked.count) {
                    hairline
                    expandButton(count: ranked.count)
                }
            }
            .padding(.horizontal, TonaSpace.m)
            .tonaCard(padding: 0)
            note(String(localized: "I Fokus och Det tjuter nu spelas bara jämna ljud, och i Somna bara långa inspelningar. Annars spelar läget sitt eget naturljud."))
        }
    }

    /// One sound: a tap chooses it and, when nothing plays, lets it be heard.
    private func libraryRow(id: String?, title: String, detail: String?, best: Bool, selected: Bool,
                            previewing: Bool) -> some View {
        Button {
            choose(id)
        } label: {
            HStack(spacing: TonaSpace.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(palette.text)
                    if best {
                        Text("Passar ditt tonläge")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.accentText)
                    }
                    if let detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(palette.text2)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: TonaSpace.xs)
                if previewing {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.footnote)
                        .foregroundStyle(palette.text2)
                        .accessibilityHidden(true)
                }
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.accentText)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, TonaSpace.s)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(previewing ? String(localized: "Provlyssnas") : String())
        .accessibilityIdentifier("sounds.library." + (id ?? "default"))
    }

    private func expandButton(count: Int) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) { showsAll.toggle() }
        } label: {
            HStack(spacing: TonaSpace.xs) {
                Text(showsAll ? String(localized: "Visa färre") : String(localized: "Visa alla \(Int(count)) ljud"))
                    .font(.body.weight(.medium))
                Spacer(minLength: 0)
                Image(systemName: showsAll ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(palette.accentText)
            .padding(.vertical, TonaSpace.s)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sounds.library.expand")
    }

    private func isPreviewing(_ sound: NatureSound) -> Bool {
        session.status == .previewing && session.currentNatureSound?.id == sound.id
    }

    /// Chooses the sound (nil: each mode's own); while nothing plays, the
    /// sound is heard for a few seconds (Lägets standard: Ditt ljud's).
    private func choose(_ id: String?) {
        update { $0.natureSoundID = id }
        guard !session.isPlaying else { return }
        let sound = NatureSoundLibrary.sound(id: id) ?? NatureSoundLibrary.defaultSound(for: .yourSound)
        do {
            try session.previewNature(sound, seconds: Self.previewSeconds)
        } catch {
            failure = SoundSessionError(error).errorDescription
        }
    }

    // MARK: - Noise band and nature level

    private var bandSection: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Brusband"))
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                Text("Styrka")
                    .font(.headline)
                    .foregroundStyle(palette.text)
                    .accessibilityHidden(true)
                TonaVolumeSlider(title: String(localized: "Styrka"), value: binding(\.bandOffsetDB),
                                 scale: TonaVolumeScale(range: SoundSettings.bandOffsetRange,
                                                        normalDB: SoundSettings().bandOffsetDB, loudDB: nil),
                                 identifier: "sounds.band-strength")
            }
            .tonaCard()
            if profiles.current.isStandard {
                note(String(localized: "Brusbandet ligger runt standardljudets ton. Matcha din ton under Mer, så hamnar det runt din."))
            } else {
                note(String(localized: "Brusbandet ligger runt din ton, under den nivå du matchade. Det tjuter nu gör det lite starkare och Somna lite svagare."))
            }
        }
    }

    private var natureSection: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Naturljud"))
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                Text("Nivå")
                    .font(.headline)
                    .foregroundStyle(palette.text)
                    .accessibilityHidden(true)
                TonaVolumeSlider(title: String(localized: "Naturljudets nivå"), value: binding(\.natureLevelDB),
                                 scale: TonaVolumeScale(range: SoundSettings.natureLevelRange,
                                                        normalDB: SoundSettings().natureLevelDB, loudDB: nil),
                                 identifier: "sounds.nature-level")
            }
            .tonaCard()
        }
    }

    // MARK: - Naturlig rymd

    private var spatialSection: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Rumslig ljudbild"))
            Toggle(isOn: binding(\.spatial)) {
                Text("Naturlig rymd")
                    .font(.body)
                    .foregroundStyle(palette.text)
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("sounds.spatial")
            .tonaCard()
            note(String(localized: "Bara i hörlurar."))
            if profiles.current.ear != .both {
                note(String(localized: "Och bara när ditt ljud spelas i båda öronen."))
            }
        }
    }

    // MARK: - Telefonens högtalare

    /// Speaker mode (`SoundSession.speaker`): without headphones Tona plays
    /// through the phone's own speaker. Off, a start without headphones shows
    /// `SoundSessionError.noSafeOutput`, and sound already playing in the
    /// speaker stops (the session does both).
    private var speakerSection: some View {
        VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Telefonens högtalare"))
            Toggle(isOn: speakerBinding) {
                Text("Spela i telefonens högtalare")
                    .font(.body)
                    .foregroundStyle(palette.text)
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("sounds.speaker")
            .tonaCard()
            note(String(localized: "Utan hörlurar kan Tona spela i telefonens egen högtalare. Det passar Somna på nattduksbordet. Följ rummet är av i högtalaren."))
            if !session.speaker.enabled {
                note(String(localized: "Nu spelar Tona bara i hörlurar."))
            }
        }
    }

    /// Copies `session.speaker`, changes `enabled` and assigns it back (the
    /// session saves it); nothing when it is already so.
    private var speakerBinding: Binding<Bool> {
        Binding(get: { session.speaker.enabled },
                set: { enabled in
                    var next = session.speaker
                    guard next.enabled != enabled else { return }
                    next.enabled = enabled
                    session.speaker = next
                })
    }

    // MARK: - Följ rummet

    private var followRoomSection: some View {
        let values = session.settings.sanitized
        return VStack(alignment: .leading, spacing: TonaSpace.s) {
            sectionTitle(String(localized: "Följ rummet"))
            VStack(alignment: .leading, spacing: TonaSpace.m) {
                Toggle(isOn: binding(\.followRoom)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Följ rummet")
                            .font(.body)
                            .foregroundStyle(palette.text)
                        Text("Ljudet höjs långsamt när det blir tyst omkring dig och sänks när det blir bullrigt.")
                            .font(.footnote)
                            .foregroundStyle(palette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("sounds.follow-room")
                if session.followRoomActive {
                    liveLevel
                }
                hairline
                rangeSlider(values.followRoomRangeDB)
                    .disabled(!values.followRoom)
                hairline
                VStack(alignment: .leading, spacing: TonaSpace.xs) {
                    Text("Följ rummet i")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.text)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(SoundMode.allCases) { mode in
                        Toggle(mode.title, isOn: followsBinding(mode))
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("sounds.follow-room.\(mode.rawValue)")
                        if mode == .sleep {
                            note(String(localized: "I Somna med hörlurar håller Följ rummet mikrofonen igång hela natten. Då syns den orange pricken och telefonen drar mer batteri. Du kan stänga av det för Somna här."))
                        }
                    }
                }
                .disabled(!values.followRoom)
            }
            .tonaCard()
            if values.followRoom {
                microphoneBlock
            }
            note(String(localized: "Mikrofonen mäter bara ljudnivån i rummet. Inget spelas in, sparas eller skickas. Medan den mäter visar iPhone en orange prick."))
            note(String(localized: "Följ rummet är av när ljudet spelas i telefonens högtalare."))
        }
    }

    /// The change Följ rummet makes now, while the meter runs. The room's own
    /// level is not shown: it is the microphone's scale, not a sound level.
    private var liveLevel: some View {
        VStack(alignment: .leading, spacing: TonaSpace.xxs) {
            HStack {
                Text("Ljudet just nu")
                Spacer(minLength: TonaSpace.xs)
                Text(TonaVolumeScale.dBText(session.roomOffsetDB))
                    .monospacedDigit()
            }
        }
        .font(.subheadline)
        .foregroundStyle(palette.text2)
        .accessibilityElement(children: .combine)
    }

    /// How far Följ rummet may move the sound. Saved when the drag ends, at
    /// once for VoiceOver's steps.
    private func rangeSlider(_ saved: Double) -> some View {
        let shown = rangeDraft ?? saved
        return VStack(alignment: .leading, spacing: TonaSpace.xs) {
            HStack {
                Text("Hur mycket ljudet får ändras")
                    .foregroundStyle(palette.text)
                Spacer(minLength: TonaSpace.xs)
                Text("±\(Int(shown.rounded())) dB")
                    .monospacedDigit()
                    .foregroundStyle(palette.text2)
            }
            .font(.subheadline)
            .accessibilityHidden(true)
            Slider(value: rangeBinding(saved), in: SoundSettings.followRoomRange, step: 1,
                   onEditingChanged: { editing in rangeEditing(editing, saved: saved) })
                .frame(minHeight: 44)
                .accessibilityLabel(String(localized: "Hur mycket ljudet får ändras"))
                .accessibilityValue(String(localized: "\(Int(shown.rounded())) dB upp eller ned"))
                .accessibilityIdentifier("sounds.follow-room-range")
        }
    }

    private func rangeBinding(_ saved: Double) -> Binding<Double> {
        Binding(get: { rangeDraft ?? saved },
                set: { value in
                    if rangeDraft != nil {
                        rangeDraft = value
                    } else {
                        commitRange(value)
                    }
                })
    }

    private func rangeEditing(_ editing: Bool, saved: Double) {
        if editing {
            if rangeDraft == nil { rangeDraft = saved }
        } else {
            if let value = rangeDraft { commitRange(value) }
            rangeDraft = nil
        }
    }

    private func commitRange(_ value: Double) {
        guard value.isFinite else { return }
        update { $0.followRoomRangeDB = value }
    }

    private func followsBinding(_ mode: SoundMode) -> Binding<Bool> {
        Binding(get: { !session.settings.followRoomOffModes.contains(mode.rawValue) },
                set: { follows in
                    update { $0.followRoomOffModes = SoundsScreenRules.offModes($0.followRoomOffModes, mode: mode,
                                                                                 follows: follows) }
                })
    }

    /// Without the microphone the sound plays at its own level.
    @ViewBuilder private var microphoneBlock: some View {
        if !microphoneAllowed {
            VStack(alignment: .leading, spacing: TonaSpace.s) {
                Label {
                    if microphoneAsked {
                        Text("Tona får inte använda mikrofonen, så ljudet följer inte rummet.")
                    } else {
                        Text("Följ rummet behöver mikrofonen för att mäta ljudnivån i rummet.")
                    }
                } icon: {
                    Image(systemName: "mic.slash")
                }
                .font(.subheadline)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                if microphoneAsked {
                    secondaryButton(String(localized: "Öppna Inställningar"), identifier: "sounds.microphone.settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } else {
                    secondaryButton(String(localized: "Visa frågan"), identifier: "sounds.microphone.ask") {
                        AVAudioApplication.requestRecordPermission { _ in
                            Task { @MainActor in refreshMicrophone() }
                        }
                    }
                }
            }
            .tonaCard()
        }
    }

    /// Reads the permission again. When it has just been allowed, the sound
    /// that plays gets Följ rummet's meter without a new start
    /// (`SoundSession.microphoneAccessChanged`), once the app is active.
    private func refreshMicrophone() {
        let wasAllowed = microphoneAllowed
        microphoneAllowed = TonaAudioEngine.microphoneAllowed
        microphoneAsked = AVAudioApplication.shared.recordPermission != .undetermined
        if microphoneAllowed, !wasAllowed { microphoneNewlyAllowed = true }
        if microphoneNewlyAllowed, UIApplication.shared.applicationState == .active {
            microphoneNewlyAllowed = false
            session.microphoneAccessChanged()
        }
    }

    // MARK: - Parts

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(palette.heading(.title3))
            .foregroundStyle(palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(palette.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var hairline: some View {
        Rectangle()
            .fill(palette.hairline)
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }

    private func secondaryButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.accentText)
                .padding(.horizontal, TonaSpace.m)
                .frame(minHeight: 44)
                .background(Capsule().strokeBorder(palette.accent, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Settings

    /// A live binding to one settings field (the session saves and applies it).
    private func binding<Value: Equatable>(_ keyPath: WritableKeyPath<SoundSettings, Value>) -> Binding<Value> {
        Binding(get: { session.settings[keyPath: keyPath] },
                set: { value in update { $0[keyPath: keyPath] = value } })
    }

    /// Copies the settings, changes them and assigns them back; nothing when
    /// the change changes nothing (no extra save).
    private func update(_ change: (inout SoundSettings) -> Void) {
        var next = session.settings
        change(&next)
        guard next != session.settings else { return }
        session.settings = next
    }

    private var failureShown: Binding<Bool> {
        Binding(get: { failure != nil }, set: { shown in if !shown { failure = nil } })
    }
}

#Preview {
    NavigationStack { SoundsView() }
        .environment(TonaCommands.shared.session)
        .environment(TonaCommands.shared.profiles)
        .tonaAppearance()
}
