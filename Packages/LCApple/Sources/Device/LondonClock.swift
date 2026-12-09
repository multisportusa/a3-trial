import Foundation
import Domain
import Application

/// Device fulfils Application's LocalClock with Foundation's calendar (Europe/London, summer time included).
public struct LondonClock: LocalClock {
    private let calendar: Calendar
    public init() { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/London")!; calendar = c }
    public func londonTime(of instant: Instant, relativeTo now: Instant) -> LocalTime {
        let d = Date(timeIntervalSince1970: instant.secondsSince1970), n = Date(timeIntervalSince1970: now.secondsSince1970)
        let c = calendar.dateComponents([.hour, .minute], from: d)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: n), to: calendar.startOfDay(for: d)).day ?? 0
        return LocalTime(hour: c.hour ?? 0, minute: c.minute ?? 0, dayOffset: days)
    }
}
