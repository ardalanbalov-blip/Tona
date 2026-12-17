// Kopierad från Misoki: Misoki/DesignSystem/MisokiVolumeSlider.swift @ 2c4107c7
import SwiftUI

/// A volume without numbers. Normal (0 dB for Volym) has a tick, a detent and
/// a light tap; above `loudDB` the track turns to the warning colour with
/// "Högt – tänk på hörseln". The exact dB is in `TonaPreciseLevelRow`.
/// Pure, so tests need no view.
struct TonaVolumeScale: Equatable, Sendable {
    /// dB; the caller sets it per control.
    var range: ClosedRange<Double>
    /// The tick and detent, and what VoiceOver counts from ("Normal plus 3").
    var normalDB: Double = 0
    /// Above this the volume is loud; nil: never shown as loud.
    var loudDB: Double? = 6
    /// Where Normal sits on the track when the range reaches both sides of it.
    /// The quiet end is long and seldom used, so it gets less of the track.
    var normalPosition: Double = 0.6
    /// A drag this close to Normal's tick (share of the track) stops on Normal.
    var detentFraction: Double = 0.025
    var stepDB: Double = 1

    /// Normal inside the range; at an end when the range does not reach it.
    private var pivot: Double { min(range.upperBound, max(range.lowerBound, normalDB)) }

    /// Normal's place on the track, 0...1.
    var normalFraction: Double {
        if pivot <= range.lowerBound { return 0 }
        if pivot >= range.upperBound { return 1 }
        return min(1, max(0, normalPosition))
    }

    func clamped(_ db: Double) -> Double {
        guard db.isFinite else { return pivot }
        return min(range.upperBound, max(range.lowerBound, db))
    }

    /// Position on the track, 0...1: two straight pieces that meet at Normal.
    func fraction(_ db: Double) -> Double {
        let value = clamped(db), normal = normalFraction
        if value <= pivot {
            let span = pivot - range.lowerBound
            return span > 0 ? normal * (value - range.lowerBound) / span : normal
        }
        let span = range.upperBound - pivot
        return span > 0 ? normal + (1 - normal) * (value - pivot) / span : 1
    }

    /// The level at a place on the track, in whole steps; near the tick it is Normal.
    func value(at fraction: Double) -> Double {
        let place = fraction.isFinite ? min(1, max(0, fraction)) : normalFraction
        let normal = normalFraction
        if range.contains(normalDB), abs(place - normal) <= detentFraction { return normalDB }
        let raw: Double
        if place <= normal {
            raw = normal > 0 ? range.lowerBound + (pivot - range.lowerBound) * place / normal : pivot
        } else {
            raw = normal < 1 ? pivot + (range.upperBound - pivot) * (place - normal) / (1 - normal) : pivot
        }
        return stepped(raw)
    }

    /// Whole steps from Normal, inside the range.
    func stepped(_ db: Double) -> Double {
        clamped(normalDB + ((clamped(db) - normalDB) / stepDB).rounded() * stepDB)
    }

    /// One step up or down (VoiceOver, the precise row); no detent here.
    func adjusted(_ db: Double, up: Bool) -> Double { stepped(stepped(db) + (up ? stepDB : -stepDB)) }

    func isLoud(_ db: Double) -> Bool { loudDB.map { clamped(db) > $0 } ?? false }

    /// Where the warning part of the track starts; nil when the range stays below it.
    var loudFraction: Double? {
        guard let loudDB, loudDB < range.upperBound else { return nil }
        return fraction(max(loudDB, range.lowerBound))
    }

    /// Whole steps above (plus) or below (minus) Normal.
    func stepsFromNormal(_ db: Double) -> Int { Int(((clamped(db) - normalDB) / stepDB).rounded()) }

    /// Reaching Normal from elsewhere: the light tap.
    func reachesNormal(from old: Double, to new: Double) -> Bool { new == normalDB && old != normalDB }

    /// "Normal", "Normal plus 3", "Normal minus 6", and ", högt" when loud.
    func accessibilityValue(_ db: Double) -> String {
        let steps = stepsFromNormal(db)
        let base: String
        if steps == 0 {
            base = String(localized: "Normal")
        } else if steps > 0 {
            base = String(localized: "Normal plus \(Int(steps))")
        } else {
            base = String(localized: "Normal minus \(Int(-steps))")
        }
        return isLoud(db) ? base + ", " + String(localized: "Högt") : base
    }

    /// "+3 dB", "0 dB", "−6 dB", for the precise row only.
    static func dBText(_ db: Double) -> String {
        let value = db.isFinite ? Int(db.rounded()) : 0
        if value == 0 { return "0 dB" }
        return value > 0 ? "+\(value) dB" : "−\(-value) dB"
    }
}

/// The volume control itself: a soft round thumb on a custom track, the
/// Normal tick with its label, the loud part in the warning colour.
struct TonaVolumeSlider: View {
    /// For VoiceOver; the section shows the visible title.
    let title: String
    @Binding var value: Double
    let scale: TonaVolumeScale
    let identifier: String
    /// Called when a drag ends, for example to replay a preview at the new level.
    var onEditingEnded: (() -> Void)? = nil

    @Environment(\.tona) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @State private var dragging = false
    /// Where on the track a sideways drag began; nil when none is under way.
    @State private var dragStart: Double?
    /// The current drag started upward or downward: it scrolls the page.
    @State private var dragRejected = false
    /// Counts each arrival at Normal; drives the light tap.
    @State private var normalArrivals = 0
    @ScaledMetric(relativeTo: .caption) private var labelHeight: CGFloat = 18

    private let thumb: CGFloat = 28
    private let trackHeight: CGFloat = 6
    private let trackRow: CGFloat = 36
    private var shown: Double { scale.clamped(value) }
    private var loud: Bool { scale.isLoud(shown) }

    var body: some View {
        VStack(alignment: .leading, spacing: TonaSpace.xs) {
            HStack(alignment: .top, spacing: TonaSpace.s) {
                Image(systemName: "speaker.fill")
                    .font(.footnote)
                    .foregroundStyle(palette.text2)
                    .frame(height: trackRow)
                track
                Image(systemName: "speaker.wave.3.fill")
                    .font(.footnote)
                    .foregroundStyle(palette.text2)
                    .frame(height: trackRow)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(scale.accessibilityValue(shown))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(scale.adjusted(shown, up: true))
                case .decrement: set(scale.adjusted(shown, up: false))
                @unknown default: break
                }
            }
            .accessibilityIdentifier(identifier)
            if loud {
                Label(String(localized: "Högt – tänk på hörseln"), systemImage: "exclamationmark.triangle")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(palette.warning)
                    .transition(.opacity)
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
        .animation(.easeOut(duration: 0.2), value: loud)
        .sensoryFeedback(.impact(weight: .light), trigger: normalArrivals)
    }

    private var track: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let usable = max(1, width - thumb)
            let x = thumb / 2 + usable * CGFloat(scale.fraction(shown))
            let normalX = thumb / 2 + usable * CGFloat(scale.normalFraction)
            let y = trackRow / 2
            ZStack {
                Capsule()
                    .fill(palette.raised)
                    .frame(width: width, height: trackHeight)
                    .position(x: width / 2, y: y)
                if let loudFraction = scale.loudFraction {
                    let start = thumb / 2 + usable * CGFloat(loudFraction)
                    Capsule()
                        .fill(palette.warning.opacity(0.3))
                        .frame(width: max(trackHeight, width - start), height: trackHeight)
                        .position(x: (start + width) / 2, y: y)
                }
                Capsule()
                    .fill(loud ? palette.warning : palette.action)
                    .frame(width: max(trackHeight, x), height: trackHeight)
                    .position(x: max(trackHeight, x) / 2, y: y)
                RoundedRectangle(cornerRadius: 1)
                    .fill(palette.text2)
                    .frame(width: 2, height: 14)
                    .position(x: normalX, y: y)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(palette.hairline))
                    .shadow(color: .black.opacity(dragging ? 0.28 : 0.18), radius: dragging ? 5 : 2.5, y: 1)
                    .frame(width: thumb, height: thumb)
                    .scaleEffect(dragging ? 1.1 : 1)
                    .position(x: x, y: y)
                Text(String(localized: "Normal"))
                    .font(.caption)
                    .foregroundStyle(shown == scale.normalDB ? palette.text : palette.text3)
                    .fixedSize()
                    .position(x: normalX, y: trackRow + labelHeight / 2)
                if scale.loudFraction != nil {
                    Text(String(localized: "Högt"))
                        .font(.caption)
                        .foregroundStyle(loud ? palette.warning : palette.text3)
                        .frame(width: width, alignment: .trailing)
                        .position(x: width / 2, y: trackRow + labelHeight / 2)
                }
            }
            .contentShape(Rectangle())
            // The thumb follows a sideways drag from where it is, so it never
            // jumps louder under a finger; a drag that starts upward or downward
            // scrolls the page instead.
            .simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { drag in
                        guard isEnabled, !dragRejected else { return }
                        if dragStart == nil {
                            guard abs(drag.translation.width) > abs(drag.translation.height) else {
                                dragRejected = true
                                return
                            }
                            dragStart = scale.fraction(shown)
                            withAnimation(.easeOut(duration: 0.12)) { dragging = true }
                        }
                        guard let start = dragStart else { return }
                        set(scale.value(at: start + Double(drag.translation.width / usable)))
                    }
                    .onEnded { _ in
                        dragRejected = false
                        guard dragStart != nil else { return }
                        dragStart = nil
                        withAnimation(.easeOut(duration: 0.2)) { dragging = false }
                        onEditingEnded?()
                    }
            )
        }
        .frame(height: trackRow + labelHeight)
    }

    private func set(_ next: Double) {
        guard next != shown else { return }
        if scale.reachesNormal(from: shown, to: next) { normalArrivals &+= 1 }
        value = next
    }
}

/// The exact level in dB, one step at a time.
struct TonaPreciseLevelRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let identifier: String

    var body: some View {
        Stepper(value: Binding(get: { min(range.upperBound, max(range.lowerBound, value.rounded())) },
                               set: { value = $0 }),
                in: range, step: 1) {
            LabeledContent(title, value: TonaVolumeScale.dBText(min(range.upperBound, value)))
        }
        .accessibilityIdentifier(identifier)
    }
}
