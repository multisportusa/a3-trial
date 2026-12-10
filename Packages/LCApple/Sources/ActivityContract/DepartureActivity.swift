// The Live Activity contract: data only, shared by Device (starts/updates it) and the extension's views (draws it).
#if os(iOS)
import ActivityKit

public struct DepartureActivity: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var due: String, status: String
        public init(due: String, status: String) { self.due = due; self.status = status }
    }
    public var line: String, destination: String
    public init(line: String, destination: String) { self.line = line; self.destination = destination }
}
#endif
