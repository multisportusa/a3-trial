# London Commuter (next): the layered app

A fresh build in the standard shape: one Xcode app, two local Swift packages, layers as targets.

```
App/LondonCommuterApp.swift   composition root: picks adapters + theme (the only file that sees every layer)
Packages/LCCore               Domain, Application        Foundation only; also builds and tests on Linux
Packages/LCApple              Device, Presentation,      Apple frameworks; the manifest's dependency lines
                              ThemeClassic, ThemeNight   are the architecture
```

What holds the layers (no custom tooling):
1. The compiler: a target can import only what its `Package.swift` declares. Presentation cannot see Device.
   Shown 5 Dec on a clean build ("unable to resolve module dependency: 'Device'"). A stale local build folder let the
   same breach compile once, so the gate always builds clean, and rule 3 catches it either way.
2. Linux: LCCore builds on Linux in CI, so no Apple UI or device framework can enter Domain or Application.
3. The layer judge, required check `layers` (minutes in CI): `Tools/LayerRules` reads every Swift file with the
   Swift project's own parser (swift-syntax, pinned) against `Architecture/layers.json`: the modules each layer may
   use (Apple frameworks included, every `#if` branch), every Swift file in a declared place, no symlinks, submodules,
   git attribute files, C or Objective-C, no paths that differ only in case. GitHub runs main's copy of it on every
   pull request, so a pull request cannot weaken the judge that judges it. It runs its planted breaches first.
4. Git: work on branches, pull requests, branch protection on `main`, `CODEOWNERS` on the rules.

Themes and templates are presentation plug-ins: `Theme` (colours, fonts) and `BoardTemplate` (row layout) are
protocols in Presentation; `ThemeClassic` and `ThemeNight` conform; `ListTemplate` and `SignTemplate` are two layouts.
Change one line in `App/LondonCommuterApp.swift` to switch.

First slice: the departures board for Charlton (CTN), from a recorded broker answer (`Device/Resources`, copied from
the old app's test fixtures, times moved to now) or live from the broker when `Config/Secrets.xcconfig` holds
`BROKER_API_KEY = ...`.

Run:
```
xcodegen generate && open LondonCommuter.xcodeproj
swift test --package-path Packages/LCCore
swift build --package-path Packages/LCApple
git ls-files -z -co --exclude-standard | swift run --package-path Tools/LayerRules layer-rules --root . --map Architecture/layers.json --files-from -
```

Next features follow the same five steps (see CLAUDE.md). A "new app" is this repository as a GitHub template with
the LC content removed: that template is the factory's seed, kept app-free.



