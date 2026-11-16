import Charts
import SwiftUI

/// Dagbok's trend: the rating of each rated day in the period as points on a
/// 1 to 5 scale, joined by straight lines (no smoothing, no average), and a
/// sentence in words with how many days have a rating. Days without a rating
/// have no point. The chart shows what the listener noted; it says nothing
/// about why.
struct DiaryTrendChart: View {
    @Environment(\.tona) private var palette
    @Environment(DiaryStore.self) private var diary
    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 200

    let period: DiaryPeriod
    /// The start of today: the period ends with this day.
    let today: Date

    init(period: DiaryPeriod, today: Date) {
        self.period = period
        self.today = today
    }

    var body: some View {
        let entries = diary.entries(lastDays: period.days, now: today)
        return VStack(alignment: .leading, spacing: TonaSpace.s) {
            if entries.isEmpty {
                emptyState
            } else {
                chart(entries)
                Text("\(Int(entries.count)) av de senaste \(Int(period.days)) dagarna har en skattning.")
                    .font(.footnote)
                    .foregroundStyle(palette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tonaCard()
    }

    private func chart(_ entries: [DiaryEntry]) -> some View {
        let dayLabel = String(localized: "Dag")
        let ratingLabel = String(localized: "Skattning")
        let accent = palette.accent
        return Chart(entries) { entry in
            // The entry's date in today's time zone (it may have been rated in another).
            let day = DiaryRules.date(ofKey: entry.dayKey) ?? entry.day
            LineMark(x: .value(dayLabel, day), y: .value(ratingLabel, entry.rating))
                .interpolationMethod(.linear)
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            PointMark(x: .value(dayLabel, day), y: .value(ratingLabel, entry.rating))
                .foregroundStyle(accent)
                .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityValue(Text("\(Int(entry.rating)) av 5"))
        }
        .chartYScale(domain: 1...5)
        .chartXScale(domain: Self.domain(lastDays: period.days, today: today))
        .chartYAxis {
            AxisMarks(values: [1, 2, 3, 4, 5])
        }
        .frame(height: chartHeight)
        .accessibilityLabel(Text("Skattningar per dag"))
    }

    private var emptyState: some View {
        VStack(spacing: TonaSpace.xs) {
            Image(systemName: "chart.xyaxis.line")
                .font(.title2)
                .foregroundStyle(palette.text3)
                .accessibilityHidden(true)
            Text("Inga skattningar under den här perioden.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
            Text("När du väljer en siffra syns den här.")
                .font(.footnote)
                .foregroundStyle(palette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: chartHeight)
        .accessibilityElement(children: .combine)
    }

    /// The period's days on the x axis, with half a day of room on each side,
    /// so the first and the last point are not cut at the edges.
    static func domain(lastDays: Int, today: Date) -> ClosedRange<Date> {
        let half: TimeInterval = 12 * 3_600
        let start = DiaryRules.period(lastDays: lastDays, now: today)?.start ?? today
        return start.addingTimeInterval(-half) ... today.addingTimeInterval(half)
    }
}

#Preview {
    DiaryTrendChart(period: .twoWeeks, today: Calendar.current.startOfDay(for: Date()))
        .padding()
        .environment(DiaryStore(inMemory: true))
        .tonaAppearance()
}
