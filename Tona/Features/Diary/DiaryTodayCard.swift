import SwiftUI

/// Dagbok's "Hur är det i dag?": five choices from 1 (very hard today) to 5
/// (good) and an optional note, for one calendar day. A choice is saved at
/// once and changes the same day's entry; the note is saved with Spara, when
/// the field is left, when the app goes to the background, and with a choice.
/// A note written before any choice waits for one, also past midnight (then
/// for the new day's). The card reads and saves through the date of its draft
/// (`draftDay`), never through the instant `day`, which may lie on another
/// date after a change of time zone until DiaryView moves it. A choice, Spara
/// and Klar above the keyboard close the keyboard (the tab bar hides while it
/// is up).
struct DiaryTodayCard: View {
    @Environment(\.tona) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(DiaryStore.self) private var diary
    /// The note as typed; saved (trimmed) by `saveNote()`.
    @State private var noteDraft = ""
    /// The date (`DiaryRules.dayKey`) the draft belongs to; set by `loadNote()`,
    /// and moved to the new date by a note still waiting for a rating.
    @State private var draftDay: Int?
    /// Counts the listener's choices, for the selection haptic.
    @State private var taps = 0
    @FocusState private var noteFocused: Bool
    @ScaledMetric(relativeTo: .title2) private var choiceHeight: CGFloat = 56

    /// The start of the day the card notes (today).
    let day: Date

    /// "N tecken kvar" shows from this many characters left.
    private static let counterFrom = 100

    init(day: Date) {
        self.day = day
    }

    /// The day the card shows and saves: the start of the draft's date
    /// (`draftDay`) in the current time zone; `day` before `loadNote()`.
    private var noteDay: Date {
        draftDay.flatMap { DiaryRules.date(ofKey: $0) } ?? day
    }

    var body: some View {
        let entry = diary.entry(on: noteDay)
        return VStack(alignment: .leading, spacing: TonaSpace.m) {
            choices(selected: entry?.rating)
            noteField(entry: entry)
        }
        .tonaCard()
        .sensoryFeedback(.selection, trigger: taps)
        .onAppear { loadNote() }
        .onChange(of: day) { _, newDay in
            let newKey = DiaryRules.dayKey(of: newDay)
            // The same date in a new time zone: the draft stays.
            guard newKey != draftDay else { return }
            // A new date. A note still waiting for a rating keeps waiting, for
            // the new day's, when that day has no entry (and note) of its own.
            if let written = draftDay, let writtenDay = DiaryRules.date(ofKey: written),
               diary.entry(on: writtenDay) == nil, diary.entry(on: newDay) == nil,
               !DiaryRules.cleanedNote(noteDraft).isEmpty {
                draftDay = newKey
                return
            }
            // Otherwise the note typed so far is saved on the date it was
            // written on (`draftDay` is still that date), then the new day's loads.
            saveNote()
            loadNote()
        }
        .onChange(of: noteFocused) { _, focused in
            if !focused { saveNote() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { saveNote() }
        }
        .onChange(of: noteDraft) { _, text in
            if text.count > DiaryRules.noteLimit {
                noteDraft = String(text.prefix(DiaryRules.noteLimit))
            }
        }
    }

    // MARK: - The five choices

    private func choices(selected: Int?) -> some View {
        VStack(spacing: TonaSpace.xs) {
            HStack(spacing: TonaSpace.xs) {
                ForEach(DiaryRules.ratingRange, id: \.self) { value in
                    choiceButton(value, selected: selected == value)
                }
            }
            // The meaning of the ends; VoiceOver hears it in the labels of 1 and 5.
            HStack(alignment: .top, spacing: TonaSpace.s) {
                Text("Mycket svårt")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: TonaSpace.s)
                Text("Bra")
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .foregroundStyle(palette.text2)
            .accessibilityHidden(true)
        }
    }

    private func choiceButton(_ value: Int, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: TonaRadius.control, style: .continuous)
        return Button {
            choose(value)
        } label: {
            Text(value, format: .number)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(selected ? palette.onAction : palette.text)
                .frame(maxWidth: .infinity, minHeight: max(44, choiceHeight))
                .background(shape.fill(selected ? palette.action : palette.raised))
                .overlay(shape.strokeBorder(selected ? palette.action : palette.hairline))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choiceLabel(value))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("diary.rating." + String(value))
    }

    /// "3 av 5"; the ends also say what they mean.
    private func choiceLabel(_ value: Int) -> String {
        let label = String(localized: "\(Int(value)) av 5")
        if value == DiaryRules.ratingRange.lowerBound {
            return label + ", " + String(localized: "Mycket svårt")
        }
        if value == DiaryRules.ratingRange.upperBound {
            return label + ", " + String(localized: "Bra")
        }
        return label
    }

    private func choose(_ rating: Int) {
        diary.setRating(rating, note: noteDraft, on: noteDay)
        taps += 1
        // The note was saved with the choice.
        noteFocused = false
    }

    // MARK: - The note

    private func noteField(entry: DiaryEntry?) -> some View {
        let shape = RoundedRectangle(cornerRadius: TonaRadius.control, style: .continuous)
        let changed = DiaryRules.cleanedNote(noteDraft) != (entry?.note ?? "")
        let canSave = entry != nil && changed
        return VStack(alignment: .leading, spacing: TonaSpace.xs) {
            TextField("En anteckning, om du vill", text: $noteDraft, axis: .vertical)
                .lineLimit(3...8)
                .focused($noteFocused)
                .font(.body)
                .foregroundStyle(palette.text)
                .padding(TonaSpace.s)
                .frame(minHeight: 44, alignment: .topLeading)
                .background(shape.fill(palette.bg))
                .overlay(shape.strokeBorder(palette.hairline))
                .accessibilityIdentifier("diary.note")
                .toolbar {
                    // Return makes a new line, and Spara is off without a
                    // rating or a change: this always closes the keyboard.
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Klar") { noteFocused = false }
                            .accessibilityIdentifier("diary.note.done")
                    }
                }
            HStack(alignment: .center, spacing: TonaSpace.s) {
                if let status = noteStatus(entry: entry, changed: changed) {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(palette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: TonaSpace.xs)
                Button {
                    saveNote()
                    noteFocused = false
                } label: {
                    Text("Spara")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(canSave ? palette.accentText : palette.text3)
                        .padding(.horizontal, TonaSpace.m)
                        .frame(minHeight: 44)
                        .background(Capsule().strokeBorder(canSave ? palette.accent : palette.hairline, lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canSave)
                .accessibilityIdentifier("diary.note.save")
            }
        }
    }

    /// A line under the note: waiting for a choice, characters left near the
    /// limit, or that the note is saved; nil when there is nothing to say.
    private func noteStatus(entry: DiaryEntry?, changed: Bool) -> String? {
        guard let entry else {
            let empty = DiaryRules.cleanedNote(noteDraft).isEmpty
            return empty ? nil : String(localized: "Välj en siffra ovan, så sparas anteckningen med den.")
        }
        let left = max(0, DiaryRules.noteLimit - noteDraft.count)
        if left <= Self.counterFrom {
            return String(localized: "\(Int(left)) tecken kvar")
        }
        if !changed && !entry.note.isEmpty {
            return String(localized: "Sparad")
        }
        return nil
    }

    /// The draft becomes the day's saved note (empty without one).
    private func loadNote() {
        draftDay = DiaryRules.dayKey(of: day)
        noteDraft = diary.entry(on: day)?.note ?? ""
    }

    /// Saves the note with the rating of the draft's date (`draftDay`, found
    /// by its key, never through the instant `day`); nothing before
    /// `loadNote()`, when that date has no rating yet, or when the note is
    /// unchanged.
    private func saveNote() {
        guard let written = draftDay, let date = DiaryRules.date(ofKey: written),
              let entry = diary.entry(on: date) else { return }
        let note = DiaryRules.cleanedNote(noteDraft)
        guard note != entry.note else { return }
        diary.setRating(entry.rating, note: note, on: date)
    }
}

#Preview {
    DiaryTodayCard(day: Calendar.current.startOfDay(for: Date()))
        .padding()
        .environment(DiaryStore(inMemory: true))
        .tonaAppearance()
}
