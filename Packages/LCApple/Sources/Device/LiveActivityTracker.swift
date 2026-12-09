#if os(iOS)
import ActivityKit
import Application
import ActivityContract

public struct LiveActivityTracker: LiveDepartureTracker {
    public init() {}
    public func start(line: String, destination: String, due: String, status: String) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        do {
            _ = try Activity.request(attributes: DepartureActivity(line: line, destination: destination),
                                     content: .init(state: .init(due: due, status: status), staleDate: nil), pushType: nil)
            return true
        } catch { return false }
    }
}
#endif
