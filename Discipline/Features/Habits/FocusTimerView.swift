import SwiftUI
import UIKit
import DisciplineCore

/// Full-screen countdown for minute habits (skills). Finishing hands the practised minutes to
/// the normal completion flow, so the session is still verified with a photo like any other log.
struct FocusTimerView: View {
    let habit: Habit
    let tint: Color
    let suggestedMinutes: Int
    /// Called with the minutes practised when the participant finishes; not called on cancel.
    let onFinish: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int
    @State private var session: FocusSession?
    @State private var confirmingCancel = false

    init(habit: Habit, tint: Color, suggestedMinutes: Int, onFinish: @escaping (Int) -> Void) {
        self.habit = habit
        self.tint = tint
        self.suggestedMinutes = suggestedMinutes
        self.onFinish = onFinish
        let range = FocusSession.durationRange
        _minutes = State(initialValue: min(max(suggestedMinutes, range.lowerBound), range.upperBound))
    }

    private static let quotes = [
        "Small steps every day add up to big results.",
        "Discipline is choosing what you want most over what you want now.",
        "You don't have to be extreme, just consistent.",
        "The session you finish beats the perfect one you skip."
    ]

    private var quote: String {
        Self.quotes[abs(habit.name.hashValue) % Self.quotes.count]
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            content(now: context.date)
        }
        .background(
            LinearGradient(colors: [Color(hex: 0xF0508C), Color(hex: 0x9B4DF5), Color(hex: 0x5B3BD9)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        )
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("End this session without logging it?", isPresented: $confirmingCancel, titleVisibility: .visible) {
            Button("Discard session", role: .destructive) { dismiss() }
            Button("Keep going", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        VStack(spacing: Theme.Spacing.lg) {
            HStack {
                Button {
                    if let session, session.minutesPractised(at: now) > 0 { confirmingCancel = true } else { dismiss() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(.white.opacity(0.18)))
                }
                .accessibilityLabel("Close")
                .accessibilityIdentifier("focus.close")
                Spacer()
                Label(habit.name, systemImage: habit.category.symbolName)
                    .font(Theme.Typography.headline)
                Spacer()
                Color.clear.frame(width: 40, height: 40)
            }
            .foregroundStyle(.white)

            Spacer(minLength: 0)
            ring(now: now)
            Spacer(minLength: 0)

            controls(now: now)

            Text("“\(quote)”")
                .font(Theme.Typography.callout.italic())
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.bottom, Theme.Spacing.md)
        }
        .padding(Theme.Spacing.md)
        .onChange(of: session?.isFinished(at: now) ?? false) { _, finished in
            if finished { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }

    private func ring(now: Date) -> some View {
        let fraction = session?.fraction(at: now) ?? 0
        let remaining = session?.remaining(at: now) ?? TimeInterval(minutes * 60)
        return ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: 14)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(.white, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: fraction)
            VStack(spacing: 6) {
                Text(FocusSession.clock(remaining))
                    .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityIdentifier("focus.clock")
                Text("\(minutes) min session")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.white.opacity(0.85))
                if let session {
                    Text("\(Int(fraction * 100))% · \(session.minutesPractised(at: now))m elapsed")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.white.opacity(0.7))
                    if session.isPaused {
                        Text("Paused")
                            .font(Theme.Typography.caption.weight(.bold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(.white.opacity(0.2)))
                    }
                } else {
                    HStack(spacing: Theme.Spacing.md) {
                        adjust(-5)
                        adjust(5)
                    }
                    .padding(.top, 4)
                }
            }
            .foregroundStyle(.white)
        }
        .frame(maxWidth: 300)
        .padding(.horizontal, Theme.Spacing.lg)
        .accessibilityElement(children: .combine)
    }

    private func adjust(_ delta: Int) -> some View {
        let range = FocusSession.durationRange
        let next = minutes + delta
        return Button {
            minutes = min(max(next, range.lowerBound), range.upperBound)
        } label: {
            Text(delta > 0 ? "+\(delta)" : "\(delta)")
                .font(Theme.Typography.callout.weight(.bold))
                .frame(width: 52, height: 34)
                .background(Capsule().fill(.white.opacity(0.2)))
        }
        .disabled(!range.contains(next))
        .accessibilityLabel(delta > 0 ? "Add \(delta) minutes" : "Remove \(-delta) minutes")
    }

    @ViewBuilder
    private func controls(now: Date) -> some View {
        if let session {
            let finished = session.isFinished(at: now)
            let practised = session.minutesPractised(at: now)
            HStack(spacing: Theme.Spacing.lg) {
                Button {
                    confirmingCancel = practised > 0
                    if practised == 0 { dismiss() }
                } label: {
                    Text("Cancel").font(Theme.Typography.headline).frame(width: 90, height: 50)
                }
                .accessibilityIdentifier("focus.cancel")

                Button {
                    var updated = session
                    if updated.isPaused { updated.resume(at: .now) } else { updated.pause(at: .now) }
                    self.session = updated
                } label: {
                    Image(systemName: session.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Color(hex: 0x7B3FE4))
                        .frame(width: 76, height: 76)
                        .background(Circle().fill(.white))
                }
                .disabled(finished)
                .accessibilityLabel(session.isPaused ? "Resume" : "Pause")
                .accessibilityIdentifier("focus.pause")

                Button {
                    finish(practised)
                } label: {
                    Text("Finish").font(Theme.Typography.headline).frame(width: 90, height: 50)
                        .background(Capsule().fill(.white.opacity(finished ? 0.35 : 0.18)))
                }
                .disabled(practised < 1)
                .accessibilityIdentifier("focus.finish")
            }
            .foregroundStyle(.white)
        } else {
            Button {
                session = FocusSession(minutes: minutes, startedAt: .now)
            } label: {
                Label("Start", systemImage: "play.fill")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Color(hex: 0x7B3FE4))
                    .frame(maxWidth: 240, minHeight: 56)
                    .background(Capsule().fill(.white))
            }
            .accessibilityIdentifier("focus.start")
        }
    }

    private func finish(_ practised: Int) {
        guard practised > 0 else { return }
        onFinish(practised)
        dismiss()
    }
}

/// Presents the focus timer for a habit and, when it ends, the habit's completion flow with
/// the practised minutes pre-filled (photo evidence for AI-assisted participants).
struct FocusSessionModifier: ViewModifier {
    private struct Finished: Identifiable {
        let habit: Habit
        let minutes: Int
        var id: String { habit.id }
    }

    @Environment(HabitsStore.self) private var store
    @Environment(AppContainer.self) private var container
    @Binding var habit: Habit?

    @State private var pending: Finished?
    @State private var evidence: Finished?
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $habit, onDismiss: routeFinished) { habit in
                FocusTimerView(habit: habit,
                               tint: Theme.Palette.habit(store.colorIndex(for: habit)),
                               suggestedMinutes: remainingMinutes(habit)) { minutes in
                    pending = Finished(habit: habit, minutes: minutes)
                }
            }
            .sheet(item: $evidence) { finished in
                EvidenceCaptureSheet(habit: finished.habit, store: store, container: container, quantity: finished.minutes)
            }
            .alert("Couldn't save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
    }

    private func remainingMinutes(_ habit: Habit) -> Int {
        let today = store.cells(for: habit, from: store.today, through: store.today).first
        let left = habit.targetCount - (today?.achieved ?? 0)
        return left > 0 ? left : habit.targetCount
    }

    private func routeFinished() {
        guard let finished = pending else { return }
        pending = nil
        if store.requirement(for: finished.habit) == .evidence {
            evidence = finished
        } else {
            do {
                try store.logSelfReport(finished.habit, quantity: finished.minutes)
            } catch {
                errorMessage = AppError.from(error).localizedDescription
            }
        }
    }
}

extension View {
    /// Attach once per screen; set `habit` to start a focus session for it.
    func focusSessionFlow(habit: Binding<Habit?>) -> some View {
        modifier(FocusSessionModifier(habit: habit))
    }
}
