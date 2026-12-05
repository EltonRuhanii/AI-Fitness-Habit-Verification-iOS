import SwiftUI
import DisciplineCore

/// The challenge's activities in three views, switched with the button top right:
/// a compact list, a Monday–Sunday week grid and a heatmap of the whole 90 days.
struct HabitsBoardView: View {
    enum Mode: String, CaseIterable {
        case list, week, heatmap

        var next: Mode {
            switch self {
            case .list: return .week
            case .week: return .heatmap
            case .heatmap: return .list
            }
        }

        var symbol: String {
            switch self {
            case .list: return "list.bullet"
            case .week: return "calendar"
            case .heatmap: return "square.grid.3x3.fill"
            }
        }

        var title: String {
            switch self {
            case .list: return "List"
            case .week: return "Week"
            case .heatmap: return "Heatmap"
            }
        }
    }

    @Environment(HabitsStore.self) private var store
    @AppStorage("habits.boardMode") private var mode: Mode = .week
    @State private var weekOffset = 0
    @State private var actionTarget: Habit?
    @State private var focusHabit: Habit?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    header
                    if habits.isEmpty {
                        EmptyStateView(systemImage: "square.grid.3x3", title: "No activities yet",
                                       message: "Your challenge's activities appear here once it starts.")
                            .card()
                    } else {
                        switch mode {
                        case .list: listMode
                        case .week: weekMode
                        case .heatmap: heatmapMode
                        }
                    }
                }
                .padding(Theme.Spacing.md)
                .animation(.snappy, value: mode)
            }
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { habitId in
                HabitDetailView(habitId: habitId)
            }
            .habitCompletionFlow(target: $actionTarget)
            .focusSessionFlow(habit: $focusHabit)
        }
    }

    /// The challenge's activities in routine order: workout, run, skills, extras.
    private var habits: [Habit] {
        let source = store.activeChallenge.map { store.habits(in: $0) } ?? store.activeHabits
        return source.filter(\.isActive).sorted { lhs, rhs in
            let left = Self.order(lhs.category), right = Self.order(rhs.category)
            if left != right { return left < right }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func order(_ category: HabitCategory) -> Int {
        switch category {
        case .gym, .fitness: return 0
        case .running: return 1
        case .skill: return 2
        default: return 3
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("Habits")
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.Palette.textPrimary)
            Spacer()
            Button {
                withAnimation(.snappy) { mode = mode.next }
            } label: {
                Image(systemName: mode.next.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.Palette.surface))
                    .overlay(Circle().strokeBorder(Theme.Palette.hairline))
            }
            .accessibilityLabel("Show \(mode.next.title.lowercased()) view")
            .accessibilityIdentifier("habits.mode")
        }
        .padding(.top, Theme.Spacing.sm)
    }

    // MARK: List

    private var listMode: some View {
        VStack(spacing: Theme.Spacing.xs) {
            ForEach(habits) { habit in
                NavigationLink(value: habit.id) {
                    HStack(spacing: Theme.Spacing.sm) {
                        HabitIcon(category: habit.category, size: 40, tint: color(habit))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(habit.name)
                                .font(Theme.Typography.headline)
                                .foregroundStyle(Theme.Palette.textPrimary)
                            subtitle(habit)
                        }
                        Spacer(minLength: Theme.Spacing.xs)
                        actionButton(habit)
                    }
                    .padding(Theme.Spacing.sm)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).fill(Theme.Palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).strokeBorder(Theme.Palette.hairline))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("habits.row.\(habit.name)")
            }
        }
    }

    @ViewBuilder
    private func subtitle(_ habit: Habit) -> some View {
        let streak = store.habitStreak(for: habit)
        let cell = todayCell(habit)
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(streak > 0 ? Theme.Palette.accent : Theme.Palette.textTertiary)
            Text(streak == 1 ? "1 day" : "\(streak) days")
            if habit.unit == .minutes, cell.state != .notScheduled {
                Text("· \(cell.achieved)m / \(cell.target)m")
            }
        }
        .font(Theme.Typography.caption)
        .foregroundStyle(Theme.Palette.textSecondary)
    }

    // MARK: Week

    private var weekStart: DayKey {
        store.today.startOfWeek(calendar: store.calendar).adding(days: weekOffset * 7, calendar: store.calendar)
    }

    private var weekMode: some View {
        let start = weekStart
        let end = start.adding(days: 6, calendar: store.calendar)
        return VStack(spacing: Theme.Spacing.sm) {
            HStack {
                Button { weekOffset -= 1 } label: {
                    Image(systemName: "chevron.left").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Previous week")
                Spacer()
                Text(rangeTitle(start, end))
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Palette.textPrimary)
                if weekOffset == 0 {
                    Text("Today")
                        .font(Theme.Typography.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.Palette.violet.opacity(0.35)))
                        .foregroundStyle(Theme.Palette.textPrimary)
                } else {
                    Button("Today") { weekOffset = 0 }
                        .font(Theme.Typography.caption.weight(.bold))
                }
                Spacer()
                Button { weekOffset += 1 } label: {
                    Image(systemName: "chevron.right").frame(width: 36, height: 36)
                }
                .disabled(weekOffset >= 0)
                .accessibilityLabel("Next week")
            }
            .foregroundStyle(Theme.Palette.textSecondary)

            ForEach(habits) { habit in
                weekCard(habit, start: start, end: end)
            }
        }
    }

    private func weekCard(_ habit: Habit, start: DayKey, end: DayKey) -> some View {
        let tint = color(habit)
        let cells = store.cells(for: habit, from: start, through: end)
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            cardTitle(habit, tint: tint)
            HStack(spacing: 6) {
                ForEach(cells) { cell in
                    VStack(spacing: 4) {
                        Text(weekdayLetters(cell.day))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(cell.day == store.today ? Theme.Palette.textPrimary : Theme.Palette.textTertiary)
                        Button { tapped(cell, habit: habit) } label: {
                            WeekCellView(cell: cell, unit: habit.unit, tint: tint, isToday: cell.day == store.today)
                        }
                        .buttonStyle(.plain)
                        .disabled(!canAct(on: cell, habit: habit))
                        .accessibilityLabel("\(fullWeekday(cell.day)): \(Self.describe(cell.state))")
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(Theme.Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).fill(Theme.Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).strokeBorder(Theme.Palette.hairline))
    }

    // MARK: Heatmap

    /// The whole challenge, Monday-aligned; the last 13 weeks without one.
    private var heatmapRange: (start: DayKey, end: DayKey) {
        let calendar = store.calendar
        if let challenge = store.activeChallenge ?? store.upcomingChallenge {
            let start = challenge.startDate.startOfWeek(calendar: calendar)
            let end = challenge.endDate.startOfWeek(calendar: calendar).adding(days: 6, calendar: calendar)
            return (start, end)
        }
        let end = store.today.startOfWeek(calendar: calendar).adding(days: 6, calendar: calendar)
        return (end.adding(days: -(13 * 7) + 1, calendar: calendar), end)
    }

    private var heatmapMode: some View {
        let range = heatmapRange
        return VStack(spacing: Theme.Spacing.sm) {
            ForEach(habits) { habit in
                heatmapCard(habit, start: range.start, end: range.end)
            }
        }
    }

    private func heatmapCard(_ habit: Habit, start: DayKey, end: DayKey) -> some View {
        let tint = color(habit)
        let weeks = chunked(store.cells(for: habit, from: start, through: end))
        let activeDays = max(0, habit.startDate.days(to: store.today, calendar: store.calendar) + 1)
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(spacing: Theme.Spacing.xs) {
                HabitIcon(category: habit.category, size: 28, tint: tint)
                Text(habit.name)
                    .font(Theme.Typography.callout.weight(.semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .lineLimit(1)
                Spacer()
                Label("\(store.habitStreak(for: habit))", systemImage: "flame.fill")
                    .labelStyle(.titleAndIcon)
                    .font(Theme.Typography.caption.monospacedDigit())
                    .foregroundStyle(Theme.Palette.textSecondary)
                Text("· \(activeDays)d")
                    .font(Theme.Typography.caption.monospacedDigit())
                    .foregroundStyle(Theme.Palette.textTertiary)
                actionButton(habit, compact: true)
            }
            HStack(spacing: 3) {
                ForEach(weeks.indices, id: \.self) { index in
                    Text(monthLabel(weeks[index], isFirst: index == 0))
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.Palette.textTertiary)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack(spacing: 3) {
                ForEach(weeks.indices, id: \.self) { index in
                    VStack(spacing: 3) {
                        ForEach(weeks[index]) { cell in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(HeatmapStyle.fill(cell.state, tint: tint))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .strokeBorder(cell.day == store.today ? Theme.Palette.textPrimary.opacity(0.8) : Color.clear,
                                                      lineWidth: 1.5)
                                )
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(heatmapSummary(habit, weeks: weeks))
        }
        .padding(Theme.Spacing.sm)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).fill(Theme.Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous).strokeBorder(Theme.Palette.hairline))
    }

    private func chunked(_ cells: [HabitDayCell]) -> [[HabitDayCell]] {
        stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
    }

    private func monthLabel(_ week: [HabitDayCell], isFirst: Bool) -> String {
        let calendar = store.calendar
        guard let first = week.first else { return "" }
        if let monthStart = week.first(where: { $0.day.day == 1 }) {
            return monthStart.day.startDate(calendar: calendar).formatted(.dateTime.month(.abbreviated))
        }
        return isFirst ? first.day.startDate(calendar: calendar).formatted(.dateTime.month(.abbreviated)) : ""
    }

    private func heatmapSummary(_ habit: Habit, weeks: [[HabitDayCell]]) -> String {
        let cells = weeks.flatMap { $0 }
        let done = cells.filter { $0.state.isComplete }.count
        let missed = cells.filter { $0.state == .missed || ($0.state == .partial && $0.day < store.today) }.count
        return "\(habit.name): \(done) days done, \(missed) missed"
    }

    // MARK: Shared pieces

    private func cardTitle(_ habit: Habit, tint: Color) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            HabitIcon(category: habit.category, size: 28, tint: tint)
            Text(habit.name)
                .font(Theme.Typography.callout.weight(.semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
            Spacer()
            Label("\(store.habitStreak(for: habit))", systemImage: "flame.fill")
                .font(Theme.Typography.caption.monospacedDigit())
                .foregroundStyle(Theme.Palette.accent)
        }
    }

    @ViewBuilder
    private func actionButton(_ habit: Habit, compact: Bool = false) -> some View {
        let size: CGFloat = compact ? 30 : 40
        let tint = color(habit)
        let commitment = store.todayCommitments.first { $0.habit.id == habit.id }
        if let commitment {
            switch commitment.state {
            case .done:
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(tint))
                    .accessibilityLabel("Done today")
            case .awaitingVerification:
                outlined(symbol: "hourglass", size: size, tint: tint)
                    .accessibilityLabel("Awaiting verification")
            case .accountabilityDue:
                outlined(symbol: "figure.strengthtraining.traditional", size: size, tint: Theme.Palette.warning)
                    .accessibilityLabel("Push-ups due")
            case .open, .inProgress:
                if habit.unit == .minutes {
                    Button { focusHabit = habit } label: { outlined(symbol: "play.fill", size: size, tint: tint) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start a focus session for \(habit.name)")
                        .accessibilityIdentifier("habits.focus.\(habit.name)")
                        .contextMenu {
                            Button("Log with a photo", systemImage: "camera") { actionTarget = habit }
                        }
                } else if store.canLog(habit) {
                    Button { actionTarget = habit } label: {
                        outlined(symbol: commitment.requirement == .evidence ? "camera.fill" : "checkmark", size: size, tint: tint)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Complete \(habit.name)")
                    .accessibilityIdentifier("habits.action.\(habit.name)")
                }
            }
        } else {
            Text("Rest")
                .font(Theme.Typography.caption.weight(.semibold))
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(minWidth: size, minHeight: size)
                .accessibilityLabel("Not due today")
        }
    }

    private func outlined(symbol: String, size: CGFloat, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.36, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(tint.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(tint.opacity(0.7), lineWidth: 1.5))
    }

    private func color(_ habit: Habit) -> Color { Theme.Palette.habit(store.colorIndex(for: habit)) }

    private func todayCell(_ habit: Habit) -> HabitDayCell {
        store.cells(for: habit, from: store.today, through: store.today).first
            ?? HabitDayCell(day: store.today, state: .notScheduled, achieved: 0, target: habit.targetCount)
    }

    private func canAct(on cell: HabitDayCell, habit: Habit) -> Bool {
        cell.day == store.today && !cell.state.isComplete && cell.state != .notScheduled
    }

    private func tapped(_ cell: HabitDayCell, habit: Habit) {
        guard canAct(on: cell, habit: habit) else { return }
        if habit.unit == .minutes {
            focusHabit = habit
        } else if store.canLog(habit) {
            actionTarget = habit
        }
    }

    private func rangeTitle(_ start: DayKey, _ end: DayKey) -> String {
        let calendar = store.calendar
        let from = start.startDate(calendar: calendar).formatted(.dateTime.month(.abbreviated).day())
        let to = end.startDate(calendar: calendar).formatted(.dateTime.month(.abbreviated).day().year())
        return "\(from) – \(to)"
    }

    private func weekdayLetters(_ day: DayKey) -> String {
        let symbols = store.calendar.shortStandaloneWeekdaySymbols
        return String(symbols[day.weekday(calendar: store.calendar) - 1].prefix(2)).uppercased()
    }

    private func fullWeekday(_ day: DayKey) -> String {
        store.calendar.standaloneWeekdaySymbols[day.weekday(calendar: store.calendar) - 1]
    }

    static func describe(_ state: HabitDayCell.State) -> String {
        switch state {
        case .notScheduled: return "not due"
        case .future: return "upcoming"
        case .done: return "done"
        case .skipped: return "skipped, push-ups done"
        case .partial: return "partly done"
        case .pending: return "open"
        case .missed: return "missed"
        }
    }
}

/// One day square in the week grid.
private struct WeekCellView: View {
    let cell: HabitDayCell
    let unit: HabitUnit
    let tint: Color
    let isToday: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        shape
            .fill(fill)
            .overlay(shape.strokeBorder(stroke, lineWidth: isToday ? 2 : 1.2))
            .overlay(content)
            .frame(height: 38)
    }

    private var fill: Color {
        switch cell.state {
        case .done: return tint
        case .skipped: return tint.opacity(0.55)
        case .partial: return tint.opacity(0.22)
        case .pending: return tint.opacity(0.1)
        case .missed: return Theme.Palette.danger.opacity(0.12)
        case .future, .notScheduled: return Color.white.opacity(0.04)
        }
    }

    private var stroke: Color {
        if isToday { return Theme.Palette.textPrimary.opacity(0.85) }
        switch cell.state {
        case .done, .skipped: return Color.clear
        case .partial, .pending: return tint.opacity(0.7)
        case .missed: return Theme.Palette.danger.opacity(0.35)
        case .future: return Theme.Palette.hairline
        case .notScheduled: return Color.clear
        }
    }

    @ViewBuilder
    private var content: some View {
        let label = HabitHistory.label(for: cell, unit: unit)
        switch cell.state {
        case .done:
            if let label {
                Text(label).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            } else {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
            }
        case .skipped:
            Image(systemName: "arrow.uturn.forward").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
        case .partial, .pending:
            if let label {
                Text(label).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(tint)
            }
        case .missed:
            Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.Palette.danger.opacity(0.7))
        case .notScheduled:
            Circle().fill(Theme.Palette.textTertiary.opacity(0.4)).frame(width: 4, height: 4)
        case .future:
            EmptyView()
        }
    }
}

enum HeatmapStyle {
    static func fill(_ state: HabitDayCell.State, tint: Color) -> Color {
        switch state {
        case .done: return tint
        case .skipped: return tint.opacity(0.6)
        case .partial: return tint.opacity(0.3)
        case .pending: return tint.opacity(0.15)
        case .missed: return Color.white.opacity(0.09)
        case .future, .notScheduled: return Color.white.opacity(0.05)
        }
    }
}
