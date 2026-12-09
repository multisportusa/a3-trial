import Domain

/// What the application needs from the outside world. The Device layer implements these; the application never
/// knows whether the answer came from the broker, a recording or a test.
public protocol BoardSource: Sendable {
    func board(for station: StationID) async throws -> DepartureBoard
}

/// The London clock: Device converts an instant to London wall-clock time (time zone, summer time, day boundaries).
public protocol LocalClock: Sendable {
    func londonTime(of instant: Instant, relativeTo now: Instant) -> LocalTime
}

/// What a row says about its time: "Expected 08:14" or "Expected 00:12 tomorrow". Words are keys + values; the
/// Presentation layer turns them into localised text.
public struct ExpectedLine: Equatable, Sendable {
    public let key: String, time: String
    public init(key: String, time: String) { self.key = key; self.time = time }
}

public enum ExpectedLineRule {
    public static func line(for expected: Instant, now: Instant, clock: any LocalClock) -> ExpectedLine {
        let t = clock.londonTime(of: expected, relativeTo: now)
        return ExpectedLine(key: t.dayOffset > 0 ? "expected.tomorrow" : "expected.today", time: t.hhmm)
    }
}

/// Live tracking on the Lock Screen / Dynamic Island. Device fulfils it (ActivityKit); Application never sees how.
public protocol LiveDepartureTracker: Sendable {
    func start(line: String, destination: String, due: String, status: String) async -> Bool
}

/// Paid extras. Device fulfils it with StoreKit; Application decides what an entitlement unlocks.
public protocol Purchases: Sendable {
    func price(of product: String) async -> String?
    func buy(_ product: String) async -> Bool
}
