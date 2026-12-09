#!/bin/sh
# pres_used.sh <Presentation.o>: every system type the built Presentation code references, as Module.Type (closed world input)
nm -u "$1" | awk '{print $NF}' | sed 's/^_//' | xcrun swift-demangle | grep -oE "\b(Foundation|SwiftUI|Combine|CoreLocation|MapKit|Observation|Darwin|CoreFoundation|UIKit|Network|os|Dispatch|ObjectiveC|ActivityKit|WidgetKit|UserNotifications|StoreKit|BackgroundTasks)\.[A-Za-z_][A-Za-z0-9_]*" | sort -u
nm -u "$1" | awk '{print $NF}' | grep -E "^_OBJC_CLASS_" | sed 's/^_OBJC_CLASS_\$_/objc./' | sort -u
