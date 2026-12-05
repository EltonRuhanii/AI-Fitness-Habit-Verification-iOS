import Foundation

/// "How's your day?": a private mood rating (1–10) and an optional note, one per day.
/// Reflections belong to the participant only; they are not part of the research export.
public struct DailyReflection: Codable, Identifiable, Equatable, Sendable {
    public static let moodRange = 1...10
    public static let maxNoteLength = 2000

    public var id: String
    public var userId: String
    public var day: DayKey
    public var mood: Int
    public var note: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(userId: String, day: DayKey, mood: Int, note: String, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = Self.id(userId: userId, day: day)
        self.userId = userId
        self.day = day
        self.mood = min(max(mood, Self.moodRange.lowerBound), Self.moodRange.upperBound)
        self.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNoteLength))
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// One reflection per participant and day.
    public static func id(userId: String, day: DayKey) -> String { "\(userId)_\(day)" }

    public var moodLabel: String { Self.label(for: mood) }

    public static func label(for mood: Int) -> String {
        switch mood {
        case ...2: return "Rough"
        case 3...4: return "Low"
        case 5...6: return "Okay"
        case 7...8: return "Good"
        default: return "Amazing"
        }
    }
}
