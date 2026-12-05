import Foundation

/// The large widget's grid: each main activity's seven days of the current week.
public struct WidgetWeek: Codable, Equatable, Sendable {
    public struct Row: Codable, Equatable, Sendable {
        public let name: String
        public let symbolName: String
        public let colorIndex: Int
        /// Monday → Sunday.
        public let cells: [HabitDayCell.State]

        public init(name: String, symbolName: String, colorIndex: Int, cells: [HabitDayCell.State]) {
            self.name = name
            self.symbolName = symbolName
            self.colorIndex = colorIndex
            self.cells = cells
        }
    }

    public static let maxRows = 5

    public let weekStart: DayKey
    public let rows: [Row]

    public init(weekStart: DayKey, rows: [Row]) {
        self.weekStart = weekStart
        self.rows = rows
    }

    public static func make(habits: [Habit], completions: [HabitCompletion], policy: CountingPolicy,
                            today: DayKey, calendar: Calendar) -> WidgetWeek {
        let start = today.startOfWeek(calendar: calendar)
        let end = start.adding(days: 6, calendar: calendar)
        let rows = habits.filter(\.isRequired).prefix(maxRows).map { habit in
            Row(name: habit.name, symbolName: habit.category.symbolName,
                colorIndex: HabitPalette.colorIndex(for: habit, among: habits),
                cells: HabitHistory.cells(for: habit, from: start, through: end, completions: completions,
                                          policy: policy, today: today, calendar: calendar).map(\.state))
        }
        return WidgetWeek(weekStart: start, rows: Array(rows))
    }
}

/// The heatmap widget: one mark per challenge day.
public struct WidgetChallengeMap: Codable, Equatable, Sendable {
    public enum Mark: String, Codable, Sendable {
        case successful, failed, pending, rest, future
    }

    public let startDate: DayKey
    public let marks: [Mark]

    public init(startDate: DayKey, marks: [Mark]) {
        self.startDate = startDate
        self.marks = marks
    }

    public static func make(challenge: Challenge, days: [StreakDay], today: DayKey, calendar: Calendar) -> WidgetChallengeMap {
        let outcomes = Dictionary(days.map { ($0.resolution.day, $0.resolution.outcome) }, uniquingKeysWith: { _, last in last })
        var marks: [Mark] = []
        var day = challenge.startDate
        for _ in 0..<challenge.durationDays {
            if day > today {
                marks.append(.future)
            } else {
                switch outcomes[day] {
                case .successful: marks.append(.successful)
                case .failed: marks.append(.failed)
                case .restDay: marks.append(.rest)
                case .pending, .none: marks.append(.pending)
                }
            }
            day = day.adding(days: 1, calendar: calendar)
        }
        return WidgetChallengeMap(startDate: challenge.startDate, marks: marks)
    }

    public var successfulDays: Int { marks.filter { $0 == .successful }.count }
}
