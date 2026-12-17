import SwiftUI
import UIKit

/// Matching: Hitta din ton (kind, frequency, ear, level) → the octave check →
/// the level → "Det här liknar mitt" saves the profile → Ditt ljud for 20 s →
/// `onFinish`. "Hoppa över" saves nothing and plays the broad standard sound.
/// The first run has no way to close it. From Mer, "Avbryt" closes it without
/// saving while matching (and starts again a mode that played when it
/// opened); once "Det här liknar mitt" has saved, "Stäng" closes it. The view
/// draws its own top bar: present it full screen or in a sheet, not pushed
/// onto a navigation stack.
///
/// One matching session from the first step to the level (`MatchingFlowModel`);
/// it stops when the flow leaves or the app goes to the background.
struct MatchingFlowView: View {
    private let isFirstRun: Bool
    private let onFinish: () -> Void
    @Environment(\.tona) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SoundSession.self) private var session
    @State private var model: MatchingFlowModel
    /// Matcha om: the mode that played when the flow opened (matching stops
    /// it); "Avbryt" starts it again.
    @State private var resumeMode: SoundMode? = nil
    /// When that mode's timer would have ended; nil when it had none.
    @State private var resumeEnd: Date? = nil

    private static let letters = ["A", "B", "C"]

    init(isFirstRun: Bool, onFinish: @escaping () -> Void) {
        self.isFirstRun = isFirstRun
        self.onFinish = onFinish
        // Matcha om starts from the latest match's kind, frequency and ear; the level always starts quiet.
        let latest = isFirstRun ? nil : TonaCommands.shared.profiles.latest
        _model = State(initialValue: MatchingFlowModel(startingFrom: latest, actions: .live))
    }

    var body: some View {
        ZStack {
            palette.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, TonaSpace.l)
                        .padding(.vertical, TonaSpace.s)
                }
                .scrollBounceBehavior(.basedOnSize)
                bottomBar
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.step)
        .onAppear {
            if !isFirstRun, !model.started, case .playing(let mode) = session.status {
                resumeMode = mode
                resumeEnd = session.timer?.end
            }
            model.begin()
        }
        .onDisappear { model.leave() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.enterBackground() }
        }
        .onChange(of: session.status) { _, status in
            if status != .matching { model.soundEnded(message: session.message) }
            // Ditt ljud ended: "Fortsätt" has just appeared.
            if model.step == .yourSound, status != .previewing {
                UIAccessibility.post(notification: .layoutChanged, argument: nil)
            }
        }
        .onChange(of: model.step) {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
        .interactiveDismissDisabled()
    }

    // MARK: Bars

    private var topBar: some View {
        HStack {
            if model.canGoBack {
                textButton("Tillbaka", id: "matching.back") { model.back() }
            }
            Spacer()
            if !isFirstRun {
                if model.isMatching {
                    textButton("Avbryt", id: "matching.cancel") {
                        model.cancel()
                        resumeEarlierMode()
                        onFinish()
                    }
                } else {
                    // The new match is saved already: closing keeps it.
                    textButton("Stäng", id: "matching.close") {
                        model.finish()
                        onFinish()
                    }
                }
            } else if model.isMatching {
                textButton("Hoppa över", id: "matching.skip") { model.skip() }
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, TonaSpace.l)
    }

    @ViewBuilder private var bottomBar: some View {
        switch model.step {
        case .find, .octave:
            primaryButton("Nästa", id: "matching.next") { model.next() }
        case .level:
            // Only once the matching sound has played: never a profile nobody heard.
            primaryButton("Det här liknar mitt", id: "matching.save", enabled: model.heardSinceStart) {
                model.confirm()
                Haptics.success()
            }
        case .yourSound:
            // After the 20 s, or at once when Ditt ljud could not play or was stopped.
            if session.status != .previewing {
                primaryButton("Fortsätt", id: "matching.continue") {
                    model.finish()
                    onFinish()
                }
            }
        }
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch model.step {
        case .find: findStep
        case .octave: octaveStep
        case .level: levelStep
        case .yourSound: yourSoundStep
        }
    }

    private var findStep: some View {
        VStack(alignment: .leading, spacing: TonaSpace.l) {
            title("Hitta din ton", "Välj det som liknar ljudet du hör.")
            soundProblem
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                heading("Typ")
                TonaFlow {
                    ForEach(ToneKind.allCases) { item in
                        chip(item.title, symbol: Self.symbol(for: item), selected: model.kind == item,
                             id: "matching.kind.\(item.rawValue)") { model.setKind(item) }
                    }
                }
            }
            if model.showsFrequency {
                frequencyBlock
            } else {
                note("Sus är ett brett brus i höga toner, från 4 kHz och uppåt.")
            }
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                heading("Öra")
                TonaFlow {
                    ForEach(Ear.allCases) { item in
                        chip(item.title, symbol: Self.symbol(for: item), selected: model.ear == item,
                             id: "matching.ear.\(item.rawValue)") { model.setEar(item) }
                    }
                }
            }
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                heading("Nivå")
                note("Börja tyst och höj sakta tills du hör ljudet.")
                levelSlider
            }
        }
    }

    private var octaveStep: some View {
        VStack(alignment: .leading, spacing: TonaSpace.l) {
            title("Vilken liknar mest?", "Tryck på var och en och lyssna. Välj den som liknar det du hör mest.")
            soundProblem
            HStack(spacing: TonaSpace.s) {
                ForEach(model.octaveChoices.indices, id: \.self) { index in
                    octaveButton(index)
                }
            }
        }
    }

    private var levelStep: some View {
        VStack(alignment: .leading, spacing: TonaSpace.l) {
            title("Nästan klart", "Ställ nivån så att ljudet precis täcker det du hör.")
            soundProblem
            levelSlider
            note("Inte starkare än så.")
        }
    }

    private var yourSoundStep: some View {
        VStack(alignment: .leading, spacing: TonaSpace.l) {
            Image(systemName: "waveform")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(palette.accentText)
                .symbolEffect(.variableColor.iterative, isActive: session.status == .previewing)
                .frame(maxWidth: .infinity)
                .padding(.top, TonaSpace.l)
                .accessibilityHidden(true)
            title("Ditt ljud",
                  model.didSkip ? "Ett brett standardljud. Du kan matcha din ton senare under Mer."
                                : "Anpassat efter hur din tinnitus låter.")
            if let start = model.previewStartedAt, session.status == .previewing {
                TimelineView(.periodic(from: start, by: 0.5)) { context in
                    ProgressView(value: min(1, max(0, context.date.timeIntervalSince(start) / MatchingFlowModel.previewSeconds)))
                        .tint(palette.accent)
                        .accessibilityLabel(Text("Ditt ljud spelas"))
                }
            }
            if let message = model.previewMessage {
                warning(message)
            }
        }
    }

    // MARK: Frequency and level

    private var frequencyBlock: some View {
        VStack(alignment: .leading, spacing: TonaSpace.xs) {
            HStack(alignment: .firstTextBaseline) {
                heading("Tonhöjd")
                Spacer()
                Text(MatchingFlowModel.frequencyText(model.frequencyHz))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(palette.accentText)
                    .accessibilityHidden(true)
            }
            HStack(spacing: TonaSpace.xs) {
                roundButton("minus", label: "Lägre ton", id: "matching.frequency.down") { model.stepFrequency(by: -1) }
                    .disabled(!model.canStepDown)
                Slider(value: Binding(get: { MatchingScale.position(forHz: model.frequencyHz) },
                                      set: { model.setFrequencyPosition($0) }),
                       in: 0 ... 1)
                    .frame(minHeight: 44)
                    .accessibilityLabel(Text("Tonhöjd"))
                    .accessibilityValue(Text(MatchingFlowModel.frequencyText(model.frequencyHz)))
                    .accessibilityIdentifier("matching.frequency")
                roundButton("plus", label: "Högre ton", id: "matching.frequency.up") { model.stepFrequency(by: 1) }
                    .disabled(!model.canStepUp)
            }
            if model.showsHighNote {
                Label("Över 12 kHz varierar både hörlurar och hörsel.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                textButton("Prova Sus", id: "matching.try-hiss") { model.tryHiss() }
            }
        }
    }

    /// No numbers: the level is Tona's own output, never a hearing value.
    private var levelSlider: some View {
        HStack(spacing: TonaSpace.s) {
            Image(systemName: "speaker.fill")
                .font(.footnote)
                .foregroundStyle(palette.text2)
                .accessibilityHidden(true)
            Slider(value: Binding(get: { model.levelDBFS }, set: { model.setLevel($0) }),
                   in: SoundSafety.matchingLevelRange, step: 1)
                .frame(minHeight: 44)
                .accessibilityLabel(Text("Nivå"))
                .accessibilityIdentifier("matching.level")
            Image(systemName: "speaker.wave.3.fill")
                .font(.footnote)
                .foregroundStyle(palette.text2)
                .accessibilityHidden(true)
        }
    }

    /// The octave check's large buttons: each plays its frequency; the one
    /// playing is the one kept on Nästa.
    private func octaveButton(_ index: Int) -> some View {
        let hz = model.octaveChoices[index]
        let letter = index < Self.letters.count ? Self.letters[index] : ""
        let chosen = model.octavePick == hz
        let shape = RoundedRectangle(cornerRadius: TonaRadius.card, style: .continuous)
        return Button { model.pickOctave(hz) } label: {
            VStack(spacing: TonaSpace.xs) {
                Text(verbatim: letter)
                    .font(palette.heading(.largeTitle))
                Image(systemName: chosen ? "speaker.wave.2.fill" : "play.fill")
                    .font(.body)
            }
            .foregroundStyle(chosen ? palette.accentText : palette.text)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(shape.fill(chosen ? palette.accentFaint : palette.surface))
            .overlay(shape.strokeBorder(chosen ? palette.accent : palette.hairline, lineWidth: chosen ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Alternativ \(String(letter))"))
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("matching.octave.\(index)")
    }

    /// The matching sound is not running: why, and a way to start it again.
    @ViewBuilder private var soundProblem: some View {
        if model.started, !model.soundRunning {
            VStack(alignment: .leading, spacing: TonaSpace.xs) {
                if let message = model.soundMessage {
                    warning(message)
                }
                textButton("Starta ljudet igen", id: "matching.restart") { model.restartSound() }
            }
            .tonaCard()
        }
    }

    /// "Avbryt" in Matcha om: the mode that played when the flow opened plays
    /// again for the time its timer had left (rounded up to whole minutes),
    /// or until stopped when it had no timer. A timer that ran out meanwhile
    /// starts nothing. A start that fails stays silent.
    private func resumeEarlierMode() {
        guard let mode = resumeMode else { return }
        resumeMode = nil
        if let end = resumeEnd {
            let left = end.timeIntervalSinceNow
            guard left > 0 else { return }
            try? TonaCommands.shared.start(mode, duration: .minutes(max(1, Int((left / 60).rounded(.up)))))
        } else {
            try? TonaCommands.shared.start(mode, duration: .wholeNight)
        }
    }

    // MARK: Parts

    private func title(_ text: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: TonaSpace.xs) {
            Text(text)
                .font(palette.heading(.title))
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.body)
                .foregroundStyle(palette.text2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func heading(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(palette.text)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(palette.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(palette.warning)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func chip(_ title: String, symbol: String, selected: Bool, id: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TonaChipLabel(title: title, symbol: symbol, selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func roundButton(_ symbol: String, label: LocalizedStringKey, id: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.accentText)
                .frame(width: 44, height: 44)
                .background(Circle().fill(palette.accentFaint))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(id)
    }

    private func textButton(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.accentText)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func primaryButton(_ title: LocalizedStringKey, id: String, enabled: Bool = true,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(palette.onAction)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(palette.action))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .padding(.horizontal, TonaSpace.l)
        .padding(.bottom, TonaSpace.m)
        .padding(.top, TonaSpace.xs)
        .accessibilityIdentifier(id)
    }

    private static func symbol(for kind: ToneKind) -> String {
        switch kind {
        case .tone: return "tuningfork"
        case .noise: return "waveform"
        case .hiss: return "wind"
        }
    }

    private static func symbol(for ear: Ear) -> String {
        switch ear {
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        case .both: return "arrow.left.and.right"
        }
    }
}

extension MatchingFlowModel.Actions {
    /// The real sound and storage: TonaCommands' session and profiles, and
    /// the local matching counts (never sent anywhere).
    @MainActor static var live: MatchingFlowModel.Actions {
        let commands = TonaCommands.shared
        return MatchingFlowModel.Actions(
            startSound: { try commands.session.startMatching() },
            updateSound: { commands.session.updateMatching($0) },
            stopSound: { commands.session.stopMatching() },
            preview: { try commands.session.preview(profile: $0, seconds: MatchingFlowModel.previewSeconds) },
            stopPreview: {
                // Only Ditt ljud: a sound the next screen has started already is left alone.
                if commands.session.status == .previewing { commands.stop() }
            },
            save: { commands.profiles.add($0) },
            count: { outcome in
                MatchingStats.record { stats in
                    switch outcome {
                    case .started: stats.started += 1
                    case .completed: stats.completed += 1
                    case .skipped: stats.skipped += 1
                    }
                }
            })
    }
}

#Preview {
    MatchingFlowView(isFirstRun: true) {}
        .environment(TonaCommands.shared.session)
        .environment(TonaCommands.shared.profiles)
        .tonaAppearance()
}
