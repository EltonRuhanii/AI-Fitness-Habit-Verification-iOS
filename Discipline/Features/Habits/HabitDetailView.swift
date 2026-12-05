import SwiftUI
import DisciplineCore

struct HabitDetailView: View {
    @Environment(HabitsStore.self) private var store
    let habitId: String

    @State private var actionTarget: Habit?
    @State private var verificationSheet: VerificationDetailSheet.Source?
    @State private var skipping = false
    @State private var focusHabit: Habit?

    private var habit: Habit? { store.habits.first { $0.id == habitId } }

    var body: some View {
        Group {
            if let habit {
                content(for: habit)
            } else {
                EmptyStateView(systemImage: "questionmark.folder", title: "Habit not found", message: "It may have been removed on another device.")
            }
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .habitCompletionFlow(target: $actionTarget)
        .focusSessionFlow(habit: $focusHabit)
    }

    private func content(for habit: Habit) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                header(habit)
                progressCard(habit)
                WeekStrip(habit: habit)
                history(habit)
            }
            .padding(Theme.Spacing.md)
        }
        .safeAreaInset(edge: .bottom) {
            if habit.isActive {
                VStack(spacing: Theme.Spacing.xs) {
                    if habit.unit == .minutes, store.canLog(habit), store.progress(for: habit)?.isMet != true {
                        Button {
                            focusHabit = habit
                        } label: {
                            Label("Start focus session", systemImage: "timer")
                                .font(Theme.Typography.headline)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .foregroundStyle(.white)
                                .background(Capsule().fill(Theme.Palette.habit(store.colorIndex(for: habit))))
                        }
                        .accessibilityIdentifier("habit.focus")
                    }
                    HabitPrimaryButton(habit: habit) { actionTarget = habit }
                    if store.canSkip(habit), let consequence = store.skipConsequence(for: habit) {
                        Button("Skip today (\(consequence.title.lowercased()))") { skipping = true }
                            .font(Theme.Typography.callout.weight(.semibold))
                            .foregroundStyle(Theme.Palette.textSecondary)
                            .accessibilityIdentifier("habit.skip")
                    }
                }
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.vertical, Theme.Spacing.sm)
                    .background(Theme.Palette.background)
            }
        }
        .sheet(item: $verificationSheet) { source in
            VerificationDetailSheet(source: source)
        }
        .sheet(isPresented: $skipping) {
            SkipConfirmationSheet(habit: habit)
        }
    }

    private func header(_ habit: Habit) -> some View {
        HStack(spacing: Theme.Spacing.md) {
            HabitIcon(category: habit.category, size: 60, isComplete: store.progress(for: habit)?.isMet == true,
                      tint: Theme.Palette.habit(store.colorIndex(for: habit)))
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(habit.name)
                    .font(Theme.Typography.title)
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(habit.isActive ? habit.summaryLine : "Archived")
                    .font(Theme.Typography.callout)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func progressCard(_ habit: Habit) -> some View {
        if let progress = store.progress(for: habit) {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                SectionEyebrow(title: habit.frequency == .weekly ? "This week" : "Today")
                HStack(alignment: .firstTextBaseline) {
                    Text("\(progress.achieved)")
                        .font(Theme.Typography.metric)
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .contentTransition(.numericText())
                    Text("/ \(habit.formatted(progress.target))")
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Palette.textSecondary)
                    Spacer()
                    if progress.isMet {
                        Label("Target met", systemImage: "checkmark.circle.fill")
                            .font(Theme.Typography.callout.weight(.semibold))
                            .foregroundStyle(Theme.Palette.success)
                    } else {
                        Text("\(habit.formatted(progress.remaining)) to go")
                            .font(Theme.Typography.callout)
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                }
                ProgressBar(fraction: progress.fraction, tint: progress.isMet ? Theme.Palette.success : Theme.Palette.accent, height: 10)
            }
            .card()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(progress.achieved) of \(habit.formatted(progress.target))\(progress.isMet ? ", target met" : "")")
        } else {
            InlineMessage(text: "Not scheduled today.", style: .info)
        }
    }

    @ViewBuilder
    private func history(_ habit: Habit) -> some View {
        let entries = store.completions(for: habit)
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            SectionEyebrow(title: "History", trailing: "Last \(HabitsStore.historyDays) days")
            if entries.isEmpty {
                Text("Nothing logged yet.")
                    .font(Theme.Typography.callout)
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        HistoryRow(habit: habit, completion: entry, calendar: store.calendar) { verificationSheet = $0 }
                        if entry.id != entries.last?.id {
                            Divider().overlay(Theme.Palette.hairline)
                        }
                    }
                }
                .card(padding: 0)
            }
        }
    }
}

/// The main completion button, labeled for the participant's condition.
struct HabitPrimaryButton: View {
    @Environment(HabitsStore.self) private var store
    let habit: Habit
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.primary)
            .disabled(!isEnabled)
            .accessibilityIdentifier("habit.primaryAction")
    }

    private var isEnabled: Bool { store.canLog(habit) }

    private var title: String {
        if store.progress(for: habit) == nil { return "Not scheduled today" }
        if store.requirement(for: habit) == .evidence {
            return store.canLog(habit) ? "Submit photo evidence" : "Submitted for today"
        }
        switch habit.unit {
        case .sessions: return store.canLogSession(for: habit) ? "Mark as done" : "Done for today"
        case .pages: return "Log pages"
        case .minutes: return "Log minutes"
        }
    }
}

private struct HistoryRow: View {
    let habit: Habit
    let completion: HabitCompletion
    let calendar: Calendar
    let onShowVerification: (VerificationDetailSheet.Source) -> Void

    /// Decided results can be inspected; pending submissions can be re-verified.
    private var verificationSource: VerificationDetailSheet.Source? {
        if completion.status == .pendingVerification, let evidenceId = completion.evidenceId {
            return .retry(evidenceId: evidenceId)
        }
        return completion.verificationId.map { .stored(verificationId: $0) }
    }

    var body: some View {
        if let source = verificationSource {
            Button { onShowVerification(source) } label: { row(showsChevron: true) }
                .buttonStyle(.plain)
                .accessibilityHint(completion.status == .pendingVerification ? "Retries verification" : "Shows verification details")
        } else {
            row(showsChevron: false)
        }
    }

    private func row(showsChevron: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(completion.day.startDate(calendar: calendar).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    .font(Theme.Typography.callout.weight(.semibold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(completion.createdAt.formatted(date: .omitted, time: .shortened) + (habit.unit == .sessions ? "" : " · \(habit.formatted(completion.quantity))"))
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            Spacer()
            if completion.status == .pendingVerification {
                Label("Retry", systemImage: "arrow.clockwise")
                    .font(Theme.Typography.caption.weight(.semibold))
                    .foregroundStyle(Theme.Palette.accent)
            } else {
                StatusBadge(status: completion.status)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Monday–Sunday strip showing which days have a counted completion.
private struct WeekStrip: View {
    @Environment(HabitsStore.self) private var store
    let habit: Habit

    var body: some View {
        let start = store.today.startOfWeek(calendar: store.calendar)
        let policy = CountingPolicy()
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let day = start.adding(days: offset, calendar: store.calendar)
                let done = store.completions.contains { $0.habitId == habit.id && $0.day == day && policy.counts($0.status) }
                let scheduled = HabitSchedule.isScheduled(habit, on: day, calendar: store.calendar)
                VStack(spacing: 6) {
                    Text(store.calendar.veryShortStandaloneWeekdaySymbols[day.weekday(calendar: store.calendar) - 1])
                        .font(Theme.Typography.caption)
                        .foregroundStyle(day == store.today ? Theme.Palette.accent : Theme.Palette.textTertiary)
                    ZStack {
                        Circle()
                            .fill(done ? Theme.Palette.success : Theme.Palette.surfaceElevated)
                            .opacity(scheduled || done ? 1 : 0.35)
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 30, height: 30)
                    .overlay(Circle().strokeBorder(day == store.today ? Theme.Palette.accent : .clear, lineWidth: 2))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(store.calendar.standaloneWeekdaySymbols[day.weekday(calendar: store.calendar) - 1]): \(done ? "done" : "not done")")
            }
        }
        .card()
    }
}
