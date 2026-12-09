import XCTest
import Domain

final class GeoTests: XCTestCase {
    // v4 GeodesicTests.knownDistances, same tolerances.
    func testKnownDistances() {
        let a = Coordinate(latitude: 51.5, longitude: 0)
        XCTAssertLessThan(abs(Geo.metres(a, Coordinate(latitude: 52.5, longitude: 0)) - 111_250), 150)
        XCTAssertLessThan(abs(Geo.metres(a, Coordinate(latitude: 51.5, longitude: 0.001)) - 69.4), 0.3)
        XCTAssertEqual(Geo.metres(a, a), 0)
    }
    func testBearing() {
        let a = Coordinate(latitude: 51.5, longitude: 0)
        XCTAssertEqual(Geo.bearing(a, Coordinate(latitude: 52.5, longitude: 0)), 0, accuracy: 1e-9)
        XCTAssertEqual(Geo.bearing(a, Coordinate(latitude: 51.5, longitude: 0.1)), 89.96, accuracy: 0.05)
        XCTAssertEqual(Geo.bearing(a, Coordinate(latitude: .nan, longitude: 0)), 0)
    }
    func testHHMM() { XCTAssertEqual(LocalTime(hour: 8, minute: 4, dayOffset: 0).hhmm, "08:04") }
}
