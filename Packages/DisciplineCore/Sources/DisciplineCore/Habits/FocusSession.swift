import Foundation

/// A countdown practice session (e.g. 60 minutes of guitar). Pure and clock-free: every
/// query takes `now`, so the timer survives the app going to the background.
public struct FocusSession: Equatable, Sendable {
    public let duration: TimeInterval
    public let startedAt: Date
    public private(set) var pausedAt: Date?
    public private(set) var pausedTotal: TimeInterval = 0

    public static let durationRange: ClosedRange<Int> = 5...180

    public init(minutes: Int, startedAt: Date) {
        let clamped = min(max(minutes, Self.durationRange.lowerBound), Self.durationRange.upperBound)
        self.duration = TimeInterval(clamped * 60)
        self.startedAt = startedAt
    }

    public var isPaused: Bool { pausedAt != nil }

    public func elapsed(at now: Date) -> TimeInterval {
        let end = pausedAt ?? now
        return min(duration, max(0, end.timeIntervalSince(startedAt) - pausedTotal))
    }

    public func remaining(at now: Date) -> TimeInterval { duration - elapsed(at: now) }
    public func fraction(at now: Date) -> Double { duration > 0 ? elapsed(at: now) / duration : 0 }
    public func isFinished(at now: Date) -> Bool { remaining(at: now) <= 0 }

    /// Whole minutes practised so far: what gets logged when the session ends.
    public func minutesPractised(at now: Date) -> Int { Int(elapsed(at: now) / 60) }

    public mutating func pause(at now: Date) {
        guard pausedAt == nil else { return }
        pausedAt = now
    }

    public mutating func resume(at now: Date) {
        guard let pausedAt else { return }
        pausedTotal += max(0, now.timeIntervalSince(pausedAt))
        self.pausedAt = nil
    }

    /// "24:38" or "1:05:00".
    public static func clock(_ interval: TimeInterval) -> String {
        let total = Int(interval.rounded(.up))
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }
}
