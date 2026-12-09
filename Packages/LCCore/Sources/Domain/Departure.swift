/// A moment in time, seconds since 1970 UTC. Plain Swift: the core has no Foundation, so it cannot do I/O.
public struct Instant: Comparable, Hashable, Sendable {
    public let secondsSince1970: Double
    public init(secondsSince1970: Double) { self.secondsSince1970 = secondsSince1970 }
    public static func < (a: Instant, b: Instant) -> Bool { a.secondsSince1970 < b.secondsSince1970 }
    public func seconds(since other: Instant) -> Double { secondsSince1970 - other.secondsSince1970 }
    public func adding(seconds s: Double) -> Instant { Instant(secondsSince1970: secondsSince1970 + s) }
}

/// A stop's identifier as the broker knows it ("CTN", "940GZZLUNGW").
public struct StationID: Hashable, Sendable {
    public let value: String
    public init(_ value: String) { self.value = value }
}

/// One service leaving a station.
public struct Departure: Equatable, Sendable {
    public let line: String
    public let mode: String
    public let destination: String
    public let platform: String?
    public let scheduled: Instant
    public let expected: Instant
    public let cancelled: Bool

    public init(line: String, mode: String, destination: String, platform: String?,
                scheduled: Instant, expected: Instant, cancelled: Bool = false) {
        self.line = line
        self.mode = mode
        self.destination = destination
        self.platform = platform
        self.scheduled = scheduled
        self.expected = expected
        self.cancelled = cancelled
    }

    /// Whole minutes until it leaves, never negative.
    public func minutesAway(from now: Instant) -> Int {
        max(0, Int((expected.seconds(since: now) / 60).rounded(.down)))
    }

    /// Seconds late against the timetable (0 when on time or early).
    public var delaySeconds: Int { max(0, Int(expected.seconds(since: scheduled))) }
    public var isDelayed: Bool { delaySeconds >= 60 }
}

/// A station's board at one moment.
public struct DepartureBoard: Equatable, Sendable {
    public let station: StationID
    public let generatedAt: Instant
    public let departures: [Departure]
    public let messages: [String]

    public init(station: StationID, generatedAt: Instant, departures: [Departure], messages: [String] = []) {
        self.station = station
        self.generatedAt = generatedAt
        self.departures = departures
        self.messages = messages
    }

    /// Services still to leave, soonest first.
    public func upcoming(after now: Instant, limit: Int = 12) -> [Departure] {
        Array(departures.filter { $0.expected >= now.adding(seconds: -30) }
                        .sorted { $0.expected < $1.expected }
                        .prefix(limit))
    }
}
