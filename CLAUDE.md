# Rules for AI work in this repository (short on purpose)

Layers, and the only direction calls go:
- `Domain` (Packages/LCCore): what things are. Foundation only.
- `Application` (Packages/LCCore): use cases, ports (protocols), screen state already worded. Foundation + Domain.
- `Device` (Packages/LCApple): implements Application's ports (network, recordings, location). No SwiftUI/UIKit.
- `Presentation` (Packages/LCApple): SwiftUI screens, `Theme` and `BoardTemplate` contracts, stores. Never Device.
- `Theme*` (Packages/LCApple): one target per theme; sees only Presentation.
- `App/`: one composition file that wires adapters and picks the theme. No features.

How to add a feature: Domain type -> Application use case + port -> Device adapter -> Presentation screen -> wire in App.
Keep it simple: no new dependency, no new target, no new framework without saying so at the top of the PR.

Right: `Presentation` calls `ShowDepartureBoard` and shows `BoardRow.due`.
Wrong: a view imports `Device` or `CoreLocation`, formats minutes itself, or calls `URLSession`.

Before a PR: `swift test --package-path Packages/LCCore`, `swift build --package-path Packages/LCApple`, and the layer
judge over exactly the files git would carry in your PR:
`git ls-files -z -co --exclude-standard | swift run --package-path Tools/LayerRules layer-rules --root . --map Architecture/layers.json --files-from -`.
GitHub runs the same judge as the required check `layers` over the whole PR, always from main's copy: changing the
judge or the map in your PR does not change how your PR is judged.
Changing the layers is two PRs: first `Architecture/layers.json` alone (JB approves the rule), then the code that uses it.
In Swift files the keyword that brings in a module may appear only as that keyword: not in comments, strings or labels
(write "imports" or "brings in" in prose). Paths are plain ASCII; no two paths may differ only in letter case.
Never edit: Package.swift files, project.yml, this file, `.github/`, `Architecture/`, `Tools/` - unless the task says
so; then say so in plain words at the top of the PR.
Work on your own branch; open a pull request; never push to main.
