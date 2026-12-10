import XCTest
import Domain
import Application
import Device

final class LondonClockTests: XCTestCase {
    let clock = LondonClock()
    func i(_ s: Double) -> Instant { Instant(secondsSince1970: s) }
    // 2026-03-29 01:00Z: GMT -> BST. 00:30Z is 00:30 GMT; 01:30Z is 02:30 BST.
    func testSpringForward() {
        XCTAssertEqual(clock.londonTime(of: i(1_774_744_200), relativeTo: i(1_774_744_200)).hhmm, "00:30")
        XCTAssertEqual(clock.londonTime(of: i(1_774_747_800), relativeTo: i(1_774_744_200)).hhmm, "02:30")
    }
    // 2026-10-24 22:30Z = 23:30 BST; a train at 23:12Z = 00:12 BST on the 25th: "tomorrow".
    func testAfterMidnightIsTomorrow() {
        let now = i(1_792_881_000), train = i(1_792_883_520)
        let line = ExpectedLineRule.line(for: train, now: now, clock: clock)
        XCTAssertEqual(line, ExpectedLine(key: "expected.tomorrow", time: "00:12"))
    }
    // 2026-10-25 01:00Z: BST -> GMT. 00:30Z is 01:30 BST; 01:30Z is 01:30 GMT (same wall time, both "today").
    func testFallBack() {
        let a = clock.londonTime(of: i(1_792_888_200), relativeTo: i(1_792_888_200))
        let b = clock.londonTime(of: i(1_792_891_800), relativeTo: i(1_792_888_200))
        XCTAssertEqual(a.hhmm, "01:30"); XCTAssertEqual(b.hhmm, "01:30"); XCTAssertEqual(b.dayOffset, 0)
    }
}
