import SwiftUI
import WidgetKit
import DisciplineCore

// Home-screen widgets. All of them render the snapshot the app writes to the shared App Group;
// the widget never talks to the backend.
// - Medium "Today": the streak and today's first three unfinished main activities.
// - Large "This week": each main activity's Monday–Sunday checklist.
// - Small "Challenge map": a heatmap of the 90 days and the streak.

struct DisciplineEntry: TimelineEntry {
    let date: Date
    let day: DayKey
    let snapshot: WidgetSnapshot?
    let display: WidgetSnapshot.Display?
}

struct DisciplineProvider: TimelineProvider {
    private var calendar: Calendar { Calendar.disciplineCalendar(timeZone: .current) }

    func placeholder(in context: Context) -> DisciplineEntry {
        Self.sampleEntry
    }

    func getSnapshot(in context: Context, completion: @escaping (DisciplineEntry) -> Void) {
        completion(context.isPreview ? Self.sampleEntry : makeEntry(at: Date()))
    }

    /// One entry now and one at midnight (the snapshot already carries tomorrow's activities).
    func getTimeline(in context: Context, completion: @escaping (Timeline<DisciplineEntry>) -> Void) {
        let now = Date()
        let midnight = calendar.startOfDay(for: now).addingTimeInterval(24 * 3600)
        let entries = [makeEntry(at: now), makeEntry(at: midnight.addingTimeInterval(1))]
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(24 * 3600))))
    }

    private func makeEntry(at date: Date) -> DisciplineEntry {
        let day = DayKey.today(calendar: calendar, now: date)
        guard let data = UserDefaults(suiteName: WidgetSnapshot.appGroup)?.data(forKey: WidgetSnapshot.storageKey),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return DisciplineEntry(date: date, day: day, snapshot: nil, display: nil)
        }
        return DisciplineEntry(date: date, day: day, snapshot: snapshot, display: snapshot.display(on: day, calendar: calendar))
    }

    static let sample = WidgetSnapshot.Display(
        streak: 24,
        items: [
            .init(name: "Guitar", symbolName: "graduationcap.fill", detail: "25/60 min"),
            .init(name: "Spanish", symbolName: "graduationcap.fill", detail: "0/60 min"),
            .init(name: "Workout", symbolName: "dumbbell.fill", detail: "Photo needed")
        ],
        remaining: 3, challengeDay: 46, challengeLength: 90
    )

    static var sampleEntry: DisciplineEntry {
        let calendar = Calendar.disciplineCalendar(timeZone: .current)
        let today = DayKey.today(calendar: calendar)
        let weekStart = today.startOfWeek(calendar: calendar)
        let todayIndex = weekStart.days(to: today, calendar: calendar)
        func cells(_ pattern: [HabitDayCell.State]) -> [HabitDayCell.State] {
            pattern.enumerated().map { index, state in
                index < todayIndex ? state : (index == todayIndex ? .pending : .future)
            }
        }
        let rows: [WidgetWeek.Row] = [
            WidgetWeek.Row(name: "Workout", symbolName: "dumbbell.fill", colorIndex: 0,
                           cells: cells([.done, .notScheduled, .done, .notScheduled, .done, .notScheduled, .notScheduled])),
            WidgetWeek.Row(name: "Guitar", symbolName: "graduationcap.fill", colorIndex: 3,
                           cells: cells([.done, .done, .done, .skipped, .done, .done, .done])),
            WidgetWeek.Row(name: "Spanish", symbolName: "graduationcap.fill", colorIndex: 4,
                           cells: cells([.done, .done, .partial, .done, .done, .done, .done]))
        ]
        var marks: [WidgetChallengeMap.Mark] = []
        for index in 0..<90 {
            let mark: WidgetChallengeMap.Mark
            if index > 45 {
                mark = .future
            } else if index == 45 {
                mark = .pending
            } else if index == 12 {
                mark = .failed
            } else {
                mark = .successful
            }
            marks.append(mark)
        }
        var snapshot = WidgetSnapshot.make(today: today, commitments: [], streak: 24, progress: nil)
        snapshot.week = WidgetWeek(weekStart: weekStart, rows: rows)
        snapshot.challengeMap = WidgetChallengeMap(startDate: today.adding(days: -45, calendar: calendar), marks: marks)
        return DisciplineEntry(date: .now, day: today, snapshot: snapshot, display: sample)
    }
}

enum WidgetPalette {
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.17)
    static let accentSecondary = Color(red: 1.0, green: 0.77, blue: 0.24)
    static let violet = Color(red: 0.55, green: 0.49, blue: 1.0)
    static let secondaryText = Color.white.opacity(0.65)
    static let tertiaryText = Color.white.opacity(0.4)
    static let success = Color(red: 0.2, green: 0.83, blue: 0.6)
    static let empty = Color.white.opacity(0.08)

    static let background = LinearGradient(
        colors: [Color(red: 0.07, green: 0.09, blue: 0.32), Color(red: 0.04, green: 0.05, blue: 0.22)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static func habit(_ index: Int) -> Color {
        let hexes = HabitPalette.hexes
        let hex = hexes[((index % hexes.count) + hexes.count) % hexes.count]
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        return Color(red: red, green: green, blue: blue)
    }
}

private struct OpenAppHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(WidgetPalette.secondaryText)
    }
}

// MARK: - Medium: Today

struct DisciplineWidgetView: View {
    let entry: DisciplineEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            activities
            Spacer(minLength: 0)
            StreakBadge(streak: entry.display?.streak ?? 0, day: entry.display?.challengeDay,
                        length: entry.display?.challengeLength)
        }
        .containerBackground(for: .widget) { WidgetPalette.background }
    }

    @ViewBuilder
    private var activities: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1)
                .foregroundStyle(WidgetPalette.violet)
            if let display = entry.display, let remaining = display.remaining {
                if display.items.isEmpty {
                    Label(remaining == 0 ? "All done today" : "Nothing due", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(WidgetPalette.success)
                } else {
                    ForEach(display.items, id: \.name) { item in
                        row(item)
                    }
                    if remaining > display.items.count {
                        Text("+\(remaining - display.items.count) more")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(WidgetPalette.secondaryText)
                    }
                }
            } else {
                OpenAppHint(text: "Open Discipline to see today's activities.")
            }
        }
    }

    private func row(_ item: WidgetSnapshot.Item) -> some View {
        let tint = colorFor(item.name)
        return HStack(spacing: 8) {
            Image(systemName: item.symbolName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.opacity(0.2)))
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(item.detail)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(WidgetPalette.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    /// Same color as in the app when the week board knows the activity.
    private func colorFor(_ name: String) -> Color {
        if let row = entry.snapshot?.week?.rows.first(where: { $0.name == name }) {
            return WidgetPalette.habit(row.colorIndex)
        }
        return WidgetPalette.accent
    }

    private var title: String {
        guard let remaining = entry.display?.remaining, remaining > 0 else { return "TODAY" }
        return "TODAY · \(remaining) LEFT"
    }
}

struct StreakBadge: View {
    let streak: Int
    var day: Int?
    var length: Int?

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [WidgetPalette.accentSecondary, WidgetPalette.accent],
                                                    startPoint: .top, endPoint: .bottom))
                Text("\(streak)")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            Text("DAY STREAK")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(WidgetPalette.secondaryText)
            Spacer(minLength: 0)
            if let day, let length {
                Text("Day \(day)/\(length)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(WidgetPalette.secondaryText)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct DisciplineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DisciplineWidget", provider: DisciplineProvider()) { entry in
            DisciplineWidgetView(entry: entry)
        }
        .configurationDisplayName("Today's discipline")
        .description("Your streak and the main activities you still have to finish today.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: - Large: This week

struct WeekWidgetView: View {
    let entry: DisciplineEntry

    private var calendar: Calendar { Calendar.disciplineCalendar(timeZone: .current) }

    /// The snapshot's week, only while it is still the current week.
    private var week: WidgetWeek? {
        guard let week = entry.snapshot?.week else { return nil }
        return week.weekStart == entry.day.startOfWeek(calendar: calendar) ? week : nil
    }

    private var todayIndex: Int {
        guard let week else { return -1 }
        return week.weekStart.days(to: entry.day, calendar: calendar)
    }

    private static let letters = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("THIS WEEK")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(WidgetPalette.violet)
                Spacer()
                Label("\(entry.snapshot?.streak ?? 0)", systemImage: "flame.fill")
                    .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(WidgetPalette.accent)
            }
            if let week, !week.rows.isEmpty {
                HStack(spacing: 0) {
                    Color.clear.frame(width: 104, height: 1)
                    ForEach(0..<7, id: \.self) { index in
                        Text(Self.letters[index])
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(index == todayIndex ? Color.white : WidgetPalette.tertiaryText)
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(week.rows, id: \.name) { row in
                    rowView(row)
                }
                Spacer(minLength: 0)
            } else {
                Spacer()
                OpenAppHint(text: "Open Discipline to load this week.")
                Spacer()
            }
        }
        .containerBackground(for: .widget) { WidgetPalette.background }
    }

    private func rowView(_ row: WidgetWeek.Row) -> some View {
        let tint = WidgetPalette.habit(row.colorIndex)
        let doneCount = row.cells.filter { $0 == .done || $0 == .skipped }.count
        return HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: row.symbolName)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.opacity(0.2)))
                Text(row.name)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(width: 104, alignment: .leading)
            ForEach(Array(row.cells.enumerated()), id: \.offset) { index, state in
                WeekDot(state: state, tint: tint, isToday: index == todayIndex)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.name): \(doneCount) days done this week")
    }
}

private struct WeekDot: View {
    let state: HabitDayCell.State
    let tint: Color
    let isToday: Bool

    var body: some View {
        ZStack {
            switch state {
            case .done:
                Circle().fill(tint)
                Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
            case .skipped:
                Circle().fill(tint.opacity(0.55))
                Image(systemName: "arrow.uturn.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
            case .partial:
                Circle().fill(tint.opacity(0.25))
                Circle().strokeBorder(tint, lineWidth: 1.5)
            case .pending:
                Circle().strokeBorder(tint.opacity(0.8), lineWidth: 1.5)
            case .missed:
                Circle().fill(WidgetPalette.empty)
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(WidgetPalette.tertiaryText)
            case .future:
                Circle().strokeBorder(WidgetPalette.empty, lineWidth: 1.5)
            case .notScheduled:
                Circle().fill(WidgetPalette.tertiaryText).frame(width: 4, height: 4)
            }
        }
        .frame(width: 24, height: 24)
        .overlay(Circle().strokeBorder(isToday ? Color.white.opacity(0.9) : Color.clear, lineWidth: 1.5).padding(-3))
    }
}

struct DisciplineWeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DisciplineWeekWidget", provider: DisciplineProvider()) { entry in
            WeekWidgetView(entry: entry)
        }
        .configurationDisplayName("This week")
        .description("Each main activity's Monday to Sunday checklist.")
        .supportedFamilies([.systemLarge])
    }
}

// MARK: - Small: Challenge map

struct HeatmapWidgetView: View {
    let entry: DisciplineEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(WidgetPalette.accent)
                Text("\(entry.snapshot?.streak ?? 0)")
                    .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer()
                if let map = entry.snapshot?.challengeMap {
                    Text("\(map.successfulDays)/\(map.marks.count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(WidgetPalette.secondaryText)
                }
            }
            if let map = entry.snapshot?.challengeMap, !map.marks.isEmpty {
                grid(map)
            } else {
                Spacer()
                OpenAppHint(text: "Start a challenge to fill the map.")
                Spacer()
            }
        }
        .containerBackground(for: .widget) { WidgetPalette.background }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// Weeks as columns (13 × 7 for a 90-day challenge).
    private func grid(_ map: WidgetChallengeMap) -> some View {
        let columns = (map.marks.count + 6) / 7
        return HStack(spacing: 2.5) {
            ForEach(0..<columns, id: \.self) { column in
                VStack(spacing: 2.5) {
                    ForEach(0..<7, id: \.self) { row in
                        cell(map, index: column * 7 + row)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func cell(_ map: WidgetChallengeMap, index: Int) -> some View {
        let fill: Color = index < map.marks.count ? color(map.marks[index]) : Color.clear
        return RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
            .aspectRatio(1, contentMode: .fit)
    }

    private func color(_ mark: WidgetChallengeMap.Mark) -> Color {
        switch mark {
        case .successful: return WidgetPalette.success
        case .failed: return Color(red: 0.97, green: 0.44, blue: 0.44).opacity(0.75)
        case .pending: return WidgetPalette.violet
        case .rest: return WidgetPalette.success.opacity(0.35)
        case .future: return WidgetPalette.empty
        }
    }

    private var accessibilityText: String {
        let streak = entry.snapshot?.streak ?? 0
        guard let map = entry.snapshot?.challengeMap else { return "\(streak) day streak" }
        return "\(streak) day streak, \(map.successfulDays) of \(map.marks.count) challenge days successful"
    }
}

struct DisciplineHeatmapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DisciplineHeatmapWidget", provider: DisciplineProvider()) { entry in
            HeatmapWidgetView(entry: entry)
        }
        .configurationDisplayName("Challenge map")
        .description("Every day of your 90-day challenge at a glance.")
        .supportedFamilies([.systemSmall])
    }
}

@main
struct DisciplineWidgetBundle: WidgetBundle {
    var body: some Widget {
        DisciplineWidget()
        DisciplineWeekWidget()
        DisciplineHeatmapWidget()
    }
}

#Preview(as: .systemMedium) {
    DisciplineWidget()
} timeline: {
    DisciplineProvider.sampleEntry
}

#Preview(as: .systemLarge) {
    DisciplineWeekWidget()
} timeline: {
    DisciplineProvider.sampleEntry
}

#Preview(as: .systemSmall) {
    DisciplineHeatmapWidget()
} timeline: {
    DisciplineProvider.sampleEntry
}
