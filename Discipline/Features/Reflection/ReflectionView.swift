import SwiftUI
import DisciplineCore

/// "How's your day?" A private 1–10 mood rating plus an optional note. Stored for the
/// participant only; reflections are not part of the research export.
struct ReflectionView: View {
    @Environment(HabitsStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var mood: Int
    @State private var note: String
    @State private var errorMessage: String?
    @FocusState private var noteFocused: Bool

    init(existing: DailyReflection?) {
        _mood = State(initialValue: existing?.mood ?? 7)
        _note = State(initialValue: existing?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Spacing.lg) {
                    VStack(spacing: Theme.Spacing.xs) {
                        Text("How's your day?")
                            .font(Theme.Typography.title)
                            .foregroundStyle(Theme.Palette.textPrimary)
                        Text("Only you can see this.")
                            .font(Theme.Typography.callout)
                            .foregroundStyle(Theme.Palette.textSecondary)
                    }
                    .padding(.top, Theme.Spacing.md)

                    MoodGauge(mood: $mood)
                        .frame(maxWidth: 340)

                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Label("Reflect on your day", systemImage: "square.and.pencil")
                            .font(Theme.Typography.headline)
                            .foregroundStyle(Theme.Palette.textPrimary)
                        TextField("What went well? What was hard?", text: $note, axis: .vertical)
                            .lineLimit(4...10)
                            .focused($noteFocused)
                            .font(Theme.Typography.body)
                            .foregroundStyle(Theme.Palette.textPrimary)
                            .padding(Theme.Spacing.sm)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                                .fill(Theme.Palette.surfaceElevated.opacity(0.6)))
                            .accessibilityIdentifier("reflection.note")
                            .onChange(of: note) { _, value in
                                if value.count > DailyReflection.maxNoteLength {
                                    note = String(value.prefix(DailyReflection.maxNoteLength))
                                }
                            }
                    }
                    .card()

                    Button("Save") { save() }
                        .buttonStyle(.primary)
                        .accessibilityIdentifier("reflection.save")
                }
                .padding(Theme.Spacing.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .alert("Couldn't save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func save() {
        do {
            try store.saveReflection(mood: mood, note: note)
            dismiss()
        } catch {
            errorMessage = AppError.from(error).localizedDescription
        }
    }
}

/// Semicircle gauge from Rough (1) to Amazing (10) with a draggable knob.
struct MoodGauge: View {
    @Binding var mood: Int

    private let range = DailyReflection.moodRange
    private static let colors: [Color] = [Color(hex: 0xF87171), Color(hex: 0xFB923C), Color(hex: 0xFACC15),
                                          Color(hex: 0x34D399), Color(hex: 0x22D3EE), Color(hex: 0x8B8CFF)]

    var body: some View {
        GeometryReader { geometry in
            let lineWidth: CGFloat = 22
            let radius = min(geometry.size.width / 2, geometry.size.height) - lineWidth
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height - lineWidth / 2)
            ZStack {
                Arc()
                    .stroke(Theme.Palette.surfaceElevated, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                Arc(fraction: fraction)
                    .stroke(AngularGradient(colors: Self.colors, center: .center,
                                            startAngle: .degrees(180), endAngle: .degrees(360)),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                    .animation(.snappy, value: mood)
                Circle()
                    .fill(.white)
                    .frame(width: lineWidth + 10, height: lineWidth + 10)
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    .position(point(at: fraction, center: center, radius: radius))
                    .animation(.snappy, value: mood)
                VStack(spacing: 2) {
                    Text("\(mood)")
                        .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                    Text(DailyReflection.label(for: mood).uppercased())
                        .font(Theme.Typography.caption.weight(.bold))
                        .tracking(1.5)
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
                .foregroundStyle(Theme.Palette.textPrimary)
                .position(x: center.x, y: center.y - radius * 0.35)
                HStack {
                    Text("Rough")
                    Spacer()
                    Text("Amazing")
                }
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Palette.textTertiary)
                .frame(width: radius * 2 + lineWidth)
                .position(x: center.x, y: center.y + lineWidth)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                update(from: value.location, center: center)
            })
        }
        .aspectRatio(1.7, contentMode: .fit)
        .padding(.bottom, Theme.Spacing.md)
        .sensoryFeedback(.selection, trigger: mood)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mood")
        .accessibilityValue("\(mood) of 10, \(DailyReflection.label(for: mood))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: mood = min(mood + 1, range.upperBound)
            case .decrement: mood = max(mood - 1, range.lowerBound)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("reflection.gauge")
    }

    private var fraction: Double {
        Double(mood - range.lowerBound) / Double(range.upperBound - range.lowerBound)
    }

    /// Angle runs from 180° (left, Rough) to 360° (right, Amazing) in screen coordinates.
    private func point(at fraction: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        let angle = Double.pi + Double.pi * fraction
        return CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
    }

    private func update(from location: CGPoint, center: CGPoint) {
        let dx = Double(location.x - center.x)
        let dy = Double(min(location.y, center.y) - center.y)
        var angle = atan2(dy, dx)            // -π (left) … 0 (right) above the center
        if angle > 0 { angle = dx < 0 ? -Double.pi : 0 }
        let fraction = (angle + Double.pi) / Double.pi
        let span = Double(range.upperBound - range.lowerBound)
        let value = range.lowerBound + Int((fraction * span).rounded())
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        if clamped != mood { mood = clamped }
    }

    /// Upper half of a circle, trimmed from the left end.
    private struct Arc: Shape {
        var fraction: Double = 1

        var animatableData: Double {
            get { fraction }
            set { fraction = newValue }
        }

        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                        startAngle: .degrees(180), endAngle: .degrees(180 + 180 * max(fraction, 0.001)), clockwise: false)
            return path
        }
    }
}

/// Dashboard card that opens the check-in.
struct ReflectionCard: View {
    @Environment(HabitsStore.self) private var store
    @State private var isPresented = false

    var body: some View {
        Button { isPresented = true } label: {
            HStack(spacing: Theme.Spacing.sm) {
                ZStack {
                    Circle().fill(Theme.Palette.violet.opacity(0.25))
                    if let reflection = store.todayReflection {
                        Text("\(reflection.mood)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.Palette.textPrimary)
                    } else {
                        Image(systemName: "face.smiling")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Theme.Palette.violet)
                    }
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("How's your day?")
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Palette.textPrimary)
                    Text(subtitle)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Theme.Palette.textTertiary)
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reflection.card")
        .sheet(isPresented: $isPresented) {
            ReflectionView(existing: store.todayReflection)
        }
    }

    private var subtitle: String {
        guard let reflection = store.todayReflection else { return "A private check-in, 10 seconds" }
        let label = reflection.moodLabel
        return reflection.note.isEmpty ? "\(label) · tap to add a note" : "\(label) · \(reflection.note)"
    }
}
