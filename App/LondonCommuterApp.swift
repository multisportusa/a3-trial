import SwiftUI
import Domain
import Application
import Device
import Presentation
import ThemeClassic
import ThemeNight

/// Composition root: the only place that sees every layer. It picks the adapters and the theme, and wires them.
/// No feature code lives here (LayerRulesTests.testTheAppShellOnlyWires).
@main
struct LondonCommuterApp: App {
    private let store: BoardStore

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let key = (info["BrokerAPIKey"] as? String) ?? ""
        let source: any BoardSource
        if !key.isEmpty, let base = (info["BrokerBaseURL"] as? String).flatMap(URL.init(string:)) {
            source = BrokerBoardSource(baseURL: base, apiKey: key)              // live broker when a key is configured
        } else {
            source = (try? RecordedBoardSource.bundledRail()) ?? EmptySource()  // recorded board otherwise
        }
        // SPIKE (PREP-7, not product code): start one Live Activity through the Application port.
        let tracker: any LiveDepartureTracker = LiveActivityTracker()
        Task { _ = await tracker.start(line: "Southeastern", destination: "London Cannon Street", due: "3 min", status: "On time") }
        store = BoardStore(show: ShowDepartureBoard(source: source, now: { Instant(Date()) }), station: StationID("CTN"), title: "Charlton")
    }

    var body: some Scene {
        WindowGroup {
            DepartureBoardScreen(store: store)
                .environment(\.theme, ClassicTheme())      // swap to NightTheme() for the night look
                .environment(\.boardTemplate, ListTemplate()) // swap to SignTemplate() for the platform-sign rows
        }
    }
}

private struct EmptySource: BoardSource {
    func board(for station: StationID) async throws -> DepartureBoard {
        DepartureBoard(station: station, generatedAt: Instant(Date()), departures: [])
    }
}
