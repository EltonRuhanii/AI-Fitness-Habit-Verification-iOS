import XCTest
@testable import DisciplineCore

final class HabitHistoryTests: XCTestCase {
    let calendar = Calendar.disciplineCalendar(timeZone: TimeZone(identifier: "UTC")!)
    let monday = DayKey(year: 2026, month: 10, day: 5)

    private var habits: [Habit] {
        let setup = RoutineSetup(workoutWeekdays: [2, 4, 6], runWeekdays: [], skills: ["Spanish", "Guitar"])
        return try! RoutinePlanner.habits(for: setup, userId: "u", startDate: monday)
    }

    private func day(_ offset: Int) -> DayKey { monday.adding(days: offset, calendar: calendar) }

    private func done(_ habit: Habit, _ day: DayKey, _ quantity: Int = 1, _ status: CompletionStatus = .verified) -> HabitCompletion {
        HabitCompletion(userId: "u", habitId: habit.id, day: day, quantity: quantity, status: status,
                        method: .photoVerification, trackingCondition: .aiAssisted)
    }

    func testCellsForAWeek() {
        let workout = habits.first { $0.name == "Workout" }!   // Mon, Wed, Fri
        let completions = [
            done(workout, day(0)),
            done(workout, day(2), 1, .resolved),
            done(workout, day(4), 1, .pendingVerification)
        ]
        let cells = HabitHistory.cells(for: workout, from: day(0), through: day(6), completions: completions,
                                       today: day(5), calendar: calendar)
        XCTAssertEqual(cells.map(\.state), [.done, .notScheduled, .skipped, .notScheduled, .pending, .notScheduled, .notScheduled])

        let missedFriday = HabitHistory.cells(for: workout, from: day(4), through: day(4), completions: [],
                                              today: day(5), calendar: calendar)
        XCTAssertEqual(missedFriday.first?.state, .missed)
        let future = HabitHistory.cell(for: workout, on: day(7), completions: [], today: day(5), calendar: calendar)
        XCTAssertEqual(future.state, .future)
    }

    func testMinuteCellsAndLabels() {
        let guitar = habits.first { $0.name == "Guitar" }!
        let completions = [done(guitar, day(0), 60), done(guitar, day(1), 25), done(guitar, day(2), 30), done(guitar, day(2), 30)]
        let cells = HabitHistory.cells(for: guitar, from: day(0), through: day(3), completions: completions,
                                       today: day(3), calendar: calendar)
        XCTAssertEqual(cells.map(\.state), [.done, .partial, .done, .pending])
        XCTAssertEqual(HabitHistory.label(for: cells[0], unit: .minutes), "1h")
        XCTAssertEqual(HabitHistory.label(for: cells[1], unit: .minutes), "25m")
        XCTAssertNil(HabitHistory.label(for: cells[3], unit: .minutes))
    }

    func testPerHabitStreak() {
        let guitar = habits.first { $0.name == "Guitar" }!
        var completions = (0..<5).map { done(guitar, day($0), 60) }
        XCTAssertEqual(HabitHistory.streak(for: guitar, completions: completions, today: day(5), calendar: calendar), 5,
                       "today still open doesn't break it")
        completions.append(done(guitar, day(5), 60))
        XCTAssertEqual(HabitHistory.streak(for: guitar, completions: completions, today: day(5), calendar: calendar), 6)
        completions.removeAll { $0.day == day(2) }
        XCTAssertEqual(HabitHistory.streak(for: guitar, completions: completions, today: day(5), calendar: calendar), 3)

        let workout = habits.first { $0.name == "Workout" }!
        let workouts = [done(workout, day(0)), done(workout, day(2)), done(workout, day(4))]
        XCTAssertEqual(HabitHistory.streak(for: workout, completions: workouts, today: day(6), calendar: calendar), 3,
                       "rest days are skipped")
    }

    func testPaletteSeparatesSkills() {
        let all = habits
        let spanish = all.first { $0.name == "Spanish" }!
        let guitar = all.first { $0.name == "Guitar" }!
        XCTAssertNotEqual(HabitPalette.colorIndex(for: spanish, among: all), HabitPalette.colorIndex(for: guitar, among: all))
        XCTAssertEqual(HabitPalette.colorIndex(for: guitar, among: all), 3, "alphabetically first skill")
        XCTAssertTrue(all.allSatisfy { HabitPalette.hexes.indices.contains(HabitPalette.colorIndex(for: $0, among: all)) })
    }

    func testFocusSession() {
        let start = Date(timeIntervalSince1970: 1_000)
        var session = FocusSession(minutes: 25, startedAt: start)
        XCTAssertEqual(session.remaining(at: start.addingTimeInterval(22)), 25 * 60 - 22)
        XCTAssertEqual(FocusSession.clock(session.remaining(at: start.addingTimeInterval(22))), "24:38")

        session.pause(at: start.addingTimeInterval(600))
        XCTAssertEqual(session.elapsed(at: start.addingTimeInterval(9_999)), 600, "paused time doesn't count")
        session.resume(at: start.addingTimeInterval(900))
        XCTAssertEqual(session.minutesPractised(at: start.addingTimeInterval(1_500)), 20)
        XCTAssertTrue(session.isFinished(at: start.addingTimeInterval(1_800 + 300)))
        XCTAssertEqual(session.minutesPractised(at: start.addingTimeInterval(99_999)), 25, "capped at the duration")

        XCTAssertEqual(FocusSession(minutes: 1, startedAt: start).duration, 5 * 60)
        XCTAssertEqual(FocusSession.clock(3_900), "1:05:00")
    }

    func testReflection() {
        let reflection = DailyReflection(userId: "u", day: monday, mood: 14, note: "  Lots of small wins.  ")
        XCTAssertEqual(reflection.id, "u_2026-10-05")
        XCTAssertEqual(reflection.mood, 10)
        XCTAssertEqual(reflection.note, "Lots of small wins.")
        XCTAssertEqual(DailyReflection.label(for: 7), "Good")
        XCTAssertEqual(DailyReflection.label(for: 1), "Rough")
    }

    func testWidgetBoards() throws {
        let plan = try RoutinePlanner.plan(setup: RoutineSetup(workoutWeekdays: [2, 4, 6], skills: ["Spanish", "Guitar"]),
                                           ownerId: "u", startDate: monday, existingChallenges: [], rulesAccepted: true,
                                           today: monday, calendar: calendar)
        let guitar = plan.habits.first { $0.name == "Guitar" }!
        let week = WidgetWeek.make(habits: plan.habits, completions: [done(guitar, day(0), 60)], policy: CountingPolicy(),
                                   today: day(1), calendar: calendar)
        XCTAssertEqual(week.weekStart, monday)
        XCTAssertEqual(week.rows.count, 3)
        XCTAssertEqual(week.rows.first { $0.name == "Guitar" }?.cells.prefix(3), [.done, .pending, .future])

        let summary = StreakCalculator.summarizeHistory(habits: plan.habits, completions: [], tasks: [], challenges: [plan.challenge],
                                                        from: monday, today: day(2), calendar: calendar)
        let map = WidgetChallengeMap.make(challenge: plan.challenge, days: summary.days, today: day(2), calendar: calendar)
        XCTAssertEqual(map.marks.count, 90)
        XCTAssertEqual(Array(map.marks.prefix(4)), [.failed, .failed, .pending, .future])

        var snapshot = WidgetSnapshot.make(today: monday, commitments: [], streak: 1, progress: nil)
        snapshot.week = week
        snapshot.challengeMap = map
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(decoded, snapshot)
    }
}
