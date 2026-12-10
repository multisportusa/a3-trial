#!/bin/bash
# gen_swiftui_seed.sh: print the generated block of ui_allow/common.txt (between its BEGIN/END GENERATED lines) from the installed iOS SDK (run after an Xcode update,
# in a structure PR). Seed = every type and func the SDK interface publishes (public, package, and internal ones that
# inlined code may emit, v2.5 review m3) of SwiftUI + SwiftUICore minus EXCLUDED_SWIFTUI_IO.txt.
# Each name is listed under BOTH module names: types declared in SwiftUICore appear in built symbols as SwiftUI.
# Fails if an interface is missing (never prints an empty seed).
set -euo pipefail
export LC_ALL=C   # byte order everywhere, so the generated block compares the same on every machine
HERE=$(cd "$(dirname "$0")" && pwd); SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
EX=$(grep -v '^#' "$HERE/ui_allow/EXCLUDED_SWIFTUI_IO.txt")
for m in SwiftUI SwiftUICore; do
  I=$(find "$SDK/System/Library/Frameworks/$m.framework" -name "arm64-apple-ios-simulator.swiftinterface" | head -1)
  [ -n "$I" ] || { echo "SEED_ERROR: no $m interface in $SDK" >&2; exit 2; }
  grep -oE "(public|package|internal) +(final +)?(struct|class|enum|protocol|actor|typealias|func) +[A-Za-z_][A-Za-z0-9_]*" "$I" | awk '{print $NF}' | sort -u |
    grep -vxF $(printf -- '-e %s ' $EX)
done | sort -u | awk '{print "SwiftUI."$0; print "SwiftUICore."$0}' > "${TMPDIR:-/tmp}/seed.$$"
# CoreGraphics value maths SwiftUI's API takes (v2.5 m3, round 7): the value types of CGGeometry.h, CGAffineTransform.h
# and the enums of CGPath.h, and the pure functions of the first two; not the CFDictionary converters, no CGPath function.
H="$SDK/System/Library/Frameworks/CoreGraphics.framework/Headers"
for f in CGGeometry.h CGAffineTransform.h CGPath.h; do [ -f "$H/$f" ] || { echo "SEED_ERROR: no $f in $SDK" >&2; exit 2; }; done
{ cat "${TMPDIR:-/tmp}/seed.$$"; echo "__C.CGPoint"
  grep -ohE 'CF_ENUM\([^,]+, *CG[A-Za-z]+\)|^struct CG[A-Za-z]+' "$H/CGGeometry.h" "$H/CGAffineTransform.h" "$H/CGPath.h" | grep -oE 'CG[A-Za-z]+$|CG[A-Za-z]+\)$' | tr -d ')' | sed 's/^/__C./'
  grep -ohE '\bCG(Rect|Point|Size|Vector|AffineTransform)[A-Za-z]+ *\(' "$H/CGGeometry.h" "$H/CGAffineTransform.h" | sed 's/ *(//' | grep -v DictionaryRepresentation | sed 's/^/C._/'; } | sort -u
rm -f "${TMPDIR:-/tmp}/seed.$$"
