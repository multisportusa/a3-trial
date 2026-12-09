import SwiftUI
import WidgetKit
import LiveActivityUI

/// The widget extension's own composition root (one shell per program).
@main
struct LCWidgetsBundle: WidgetBundle {
    var body: some Widget { DepartureLiveActivity() }
}
