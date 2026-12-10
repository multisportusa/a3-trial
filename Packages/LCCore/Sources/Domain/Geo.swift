import RealModule

/// A place on Earth in degrees. Plain values: no CoreLocation in the core.
public struct Coordinate: Equatable, Sendable {
    public let latitude: Double, longitude: Double
    public init(latitude: Double, longitude: Double) { self.latitude = latitude; self.longitude = longitude }
}

/// v4's Heading.bearing and RoutePath.metres, rebuilt in the pure core (maths only, from swift-numerics).
public enum Geo {
    public static func bearing(_ a: Coordinate, _ b: Coordinate) -> Double {
        guard a.latitude.isFinite, a.longitude.isFinite, b.latitude.isFinite, b.longitude.isFinite else { return 0 }
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180, dLon = (b.longitude - a.longitude) * .pi / 180
        let y = Double.sin(dLon) * Double.cos(lat2)
        let x = Double.cos(lat1) * Double.sin(lat2) - Double.sin(lat1) * Double.cos(lat2) * Double.cos(dLon)
        let d = (Double.atan2(y: y, x: x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return d.isFinite ? d : 0
    }
    /// Haversine metres (mean Earth radius 6,371,008.8 m).
    public static func metres(_ a: Coordinate, _ b: Coordinate) -> Double {
        let r = 6_371_008.8, p1 = a.latitude * .pi / 180, p2 = b.latitude * .pi / 180
        let dp = p2 - p1, dl = (b.longitude - a.longitude) * .pi / 180
        let h = Double.sin(dp / 2) * Double.sin(dp / 2) + Double.cos(p1) * Double.cos(p2) * Double.sin(dl / 2) * Double.sin(dl / 2)
        let d = 2 * r * Double.atan2(y: h.squareRoot(), x: (1 - h).squareRoot())
        return d.isFinite && d >= 0 ? d : 0
    }
}

/// A London wall-clock time as the Device clock reports it: the core never computes time zones or calendars.
public struct LocalTime: Equatable, Sendable {
    public let hour: Int, minute: Int
    /// Days after "today" in London (1 = tomorrow), so after-midnight services are marked.
    public let dayOffset: Int
    public init(hour: Int, minute: Int, dayOffset: Int) { self.hour = hour; self.minute = minute; self.dayOffset = dayOffset }
    /// "08:14" without Foundation formatting.
    public var hhmm: String { (hour < 10 ? "0" : "") + "\(hour):" + (minute < 10 ? "0" : "") + "\(minute)" }
}
