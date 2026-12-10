import Foundation
import Domain
import Application

/// The board source when neither the broker nor a recording is available: an empty board, never a crash.
public struct EmptySource: BoardSource {
    public init() {}
    public func board(for station: StationID) async throws -> DepartureBoard {
        DepartureBoard(station: station, generatedAt: Instant(Date()), departures: [])
    }
}
