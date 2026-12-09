#!/bin/sh
# pres_used.sh <package dir>: every system type the built Presentation objects reference (closed-world input).
# FAILS CLOSED: no objects found, or too few SwiftUI references to be a real Presentation build, is an error.
set -eu
OBJS=$(find "$1/.build" -name "*.o" \( -path "*Presentation.build*" -o -path "*Presentation-t.build*" \) -not -path "*Theme*" 2>/dev/null || true)
[ -n "$OBJS" ] || { echo "PRES_CHECK_ERROR: no Presentation objects under $1/.build" >&2; exit 2; }
OUT=$(for o in $OBJS; do nm -u "$o"; done | awk '{print $NF}' | sed 's/^_//' | sort -u | xcrun swift-demangle | grep -oE "\b(Foundation|SwiftUI|Combine|CoreLocation|MapKit|Observation|Darwin|CoreFoundation|UIKit|Network|os|Dispatch|ObjectiveC|ActivityKit|WidgetKit|UserNotifications|StoreKit|BackgroundTasks)\.[A-Za-z_][A-Za-z0-9_]*" | sort -u
for o in $OBJS; do nm -u "$o"; done | awk '{print $NF}' | grep -E "^_OBJC_CLASS_" | sed 's/^_OBJC_CLASS_\$_/objc./' | sort -u)
[ "$(printf '%s\n' "$OUT" | grep -c '^SwiftUI\.')" -ge 10 ] || { echo "PRES_CHECK_ERROR: fewer than 10 SwiftUI references; not a real build" >&2; exit 2; }
printf '%s\n' "$OUT"
