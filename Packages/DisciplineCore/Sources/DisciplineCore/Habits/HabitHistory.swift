import Foundation

/// One habit on one day, as drawn in the week grid, the heatmap and the widgets.
public struct HabitDayCell: Hashable, Sendable, Identifiable {
    public enum State: String, Codable, Hashable, Sendable {
        /// Not due that day (other weekday, or outside the habit's dates).
        case notScheduled
        /// A due day still ahead.
        case future
        /// Target met.
        case done
        /// Target met through a skip whose accountability task was completed.
        case skipped
        /// Some progress, target not met (a past partial day failed).
        case partial
        /// Today with nothing yet, or a past day still waiting for verification / push-ups.
        case pending
        /// A past due day with nothing counted.
        case missed

        /// Whether the day counts as finished for the habit.
        public var isComplete: Bool { self == .done || self == .skipped }
    }

    public var id: DayKey { day }
    public let day: DayKey
    public let state: State
    public let achieved: Int
    public let target: Int

    public init(day: DayKey, state: State, achieved: Int, target: Int) {
        self.day = day
        self.state = state
        self.achieved = achieved
        self.target = target
    }
}

/// Per-habit history: the day cells and the habit's own streak.
public enum HabitHistory {
    public static func cell(for habit: Habit, on day: DayKey, completions: [HabitCompletion],
                            policy: CountingPolicy = CountingPolicy(), today: DayKey, calendar: Calendar) -> HabitDayCell {
        guard HabitSchedule.isScheduled(habit, on: day, calendar: calendar) else {
            return HabitDayCell(day: day, state: .notScheduled, achieved: 0, target: habit.targetCount)
        }
        if day > today {
            return HabitDayCell(day: day, state: .future, achieved: 0, target: habit.targetCount)
        }
        let todays = completions.filter { $0.habitId == habit.id && $0.day == day }
        let counted = todays.filter { policy.counts($0.status) }
        let achieved = counted.reduce(0) { $0 + $1.quantity }
        // Weekly habits have no per-day target: a day with activity is "done", otherwise neutral.
        let target = habit.frequency == .weekly ? 1 : habit.targetCount
        let state: HabitDayCell.State
        if achieved >= target {
            state = counted.contains { $0.status == .resolved } ? .skipped : .done
        } else if habit.frequency == .weekly {
            state = .notScheduled
        } else if todays.contains(where: { $0.status == .pendingVerification || $0.status == .accountabilityRequired }) || day == today {
            state = achieved > 0 ? .partial : .pending
        } else {
            state = achieved > 0 ? .partial : .missed
        }
        return HabitDayCell(day: day, state: state, achieved: achieved, target: target)
    }

    public static func cells(for habit: Habit, from: DayKey, through: DayKey, completions: [HabitCompletion],
                             policy: CountingPolicy = CountingPolicy(), today: DayKey, calendar: Calendar) -> [HabitDayCell] {
        let relevant = completions.filter { $0.habitId == habit.id && $0.day >= from && $0.day <= through }
        var cells: [HabitDayCell] = []
        var day = from
        while day <= through {
            cells.append(cell(for: habit, on: day, completions: relevant, policy: policy, today: today, calendar: calendar))
            day = day.adding(days: 1, calendar: calendar)
        }
        return cells
    }

    /// Consecutive due days the habit was finished, counting back from today. Today counts
    /// once finished but never breaks the streak while still open; days still awaiting
    /// verification or push-ups are neutral.
    public static func streak(for habit: Habit, completions: [HabitCompletion], policy: CountingPolicy = CountingPolicy(),
                              today: DayKey, calendar: Calendar, maxDays: Int = 400) -> Int {
        let relevant = completions.filter { $0.habitId == habit.id }
        var count = 0
        var day = today
        for _ in 0..<maxDays {
            if day < habit.startDate { break }
            let state = cell(for: habit, on: day, completions: relevant, policy: policy, today: today, calendar: calendar).state
            switch state {
            case .done, .skipped: count += 1
            case .missed: return count
            case .partial where day < today: return count
            case .notScheduled, .future, .pending, .partial: break
            }
            day = day.adding(days: -1, calendar: calendar)
        }
        return count
    }

    /// Short label for a cell: "60m" for minutes, a count for multi-session targets, nil otherwise.
    public static func label(for cell: HabitDayCell, unit: HabitUnit) -> String? {
        guard cell.achieved > 0 else { return nil }
        switch unit {
        case .minutes: return cell.achieved >= 60 && cell.achieved % 60 == 0 ? "\(cell.achieved / 60)h" : "\(cell.achieved)m"
        case .pages: return "\(cell.achieved)"
        case .sessions: return cell.target > 1 || cell.achieved > 1 ? "\(cell.achieved)" : nil
        }
    }
}

/// The app's per-habit colors. Hex values live here so the app and the widget agree.
public enum HabitPalette {
    /// coral, cyan, mint, magenta, violet, yellow, sky, orange
    public static let hexes: [UInt32] = [0xFF5A6E, 0x22D3EE, 0x34D399, 0xE879F9, 0x8B8CFF, 0xFACC15, 0x60A5FA, 0xFB923C]

    /// A stable color per habit: by category, with the two skills told apart by name.
    public static func colorIndex(for habit: Habit, among habits: [Habit]) -> Int {
        switch habit.category {
        case .gym, .fitness: return 0
        case .recovery: return 1
        case .running: return 2
        case .custom: return 4
        case .nutrition: return 5
        case .reading: return 6
        case .discipline: return 7
        case .skill:
            let skills = habits.filter { $0.category == .skill }
                .map { $0.name.lowercased() }
                .sorted()
            let rank = skills.firstIndex(of: habit.name.lowercased()) ?? 0
            return [3, 4, 7, 6][rank % 4]
        }
    }
}
