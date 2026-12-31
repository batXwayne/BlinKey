import Foundation

/// A burst of blinks, followed by a pause before the burst repeats.
public struct BlinkPattern: Codable, Equatable, Sendable {
    public var blinks: Int
    /// Seconds the light stays on for each blink.
    public var onTime: Double
    /// Seconds the light stays off between blinks.
    public var offTime: Double
    /// Seconds between the end of one burst and the start of the next.
    public var pause: Double

    public init(blinks: Int = 3, onTime: Double = 0.32, offTime: Double = 0.22, pause: Double = 3) {
        self.blinks = blinks
        self.onTime = onTime
        self.offTime = offTime
        self.pause = pause
    }

    /// Seconds one burst takes, including the short dark gap before the first blink.
    public var duration: Double { offTime + Double(blinks) * (onTime + offTime) }
}

public enum StopMode: String, Codable, CaseIterable, Sendable {
    /// Repeat while the app shows an unread badge, less and less often.
    case fading
    /// Repeat steadily while the app shows an unread badge.
    case untilRead
    /// Play a fixed number of bursts each time something new arrives.
    case rounds
}

public struct Rule: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var bundleID: String
    public var appName: String
    public var pattern: BlinkPattern
    public var stopMode: StopMode
    public var rounds: Int
    public var isEnabled: Bool

    public init(id: UUID = UUID(), bundleID: String, appName: String, pattern: BlinkPattern = .init(),
                stopMode: StopMode = .fading, rounds: Int = 3, isEnabled: Bool = true) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.pattern = pattern
        self.stopMode = stopMode
        self.rounds = rounds
        self.isEnabled = isEnabled
    }
}
