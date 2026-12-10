// Presentation for the widget extension: draws the contract's state. Sees no Device code.
#if os(iOS)
import SwiftUI
import WidgetKit
import ActivityKit
import ActivityContract

public struct DepartureLiveActivity: Widget {
    public init() {}
    public var body: some WidgetConfiguration {
        ActivityConfiguration(for: DepartureActivity.self) { ctx in
            HStack {
                VStack(alignment: .leading) { Text(ctx.attributes.destination).font(.headline); Text(ctx.attributes.line).font(.caption) }
                Spacer()
                VStack(alignment: .trailing) { Text(ctx.state.due).font(.title2.bold()); Text(ctx.state.status).font(.caption) }
            }.padding()
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(ctx.attributes.destination) }
                DynamicIslandExpandedRegion(.trailing) { Text(ctx.state.due) }
            } compactLeading: { Text("LC") } compactTrailing: { Text(ctx.state.due) } minimal: { Text(ctx.state.due) }
        }
    }
}
#endif
