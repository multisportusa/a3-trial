#!/usr/bin/env python3
"""run_probes.py [--only NAME,...]: the red-PR acceptance (P5) as a script, run on every change to the checks or the
manifests (CI job `probes`). Copies the tree once, then for each probe: applies it, runs the layer rules and S3b on the
Debug simulator and Release device builds, requires the stated outcome, and reverts it. RED probes must fail for the
stated reason (a substring of the check output); GREEN probes must pass everything. Exit 0 only if every probe holds.
Tokenless; needs Xcode, xcodegen and network for packages (first build only)."""
import pathlib, shutil, subprocess, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[3]
VIEW_IO = '''import SwiftUI
public struct ProbeIOView: View {
    public init() {}
    public var body: some View { Text("x").task { _ = try? await URLSession.shared.data(from: URL(string: "https://example.com")!); UserDefaults.standard.set(1, forKey: "k") } }
}
'''
def add_pkg_target(t, name):   # a new LCApple target, wired into the app
    m = t/"Packages/LCApple/Package.swift"; s = m.read_text()
    s = s.replace('        .library(name: "ThemeNight", targets: ["ThemeNight"]),\n', f'        .library(name: "ThemeNight", targets: ["ThemeNight"]),\n        .library(name: "{name}", targets: ["{name}"]),\n', 1)
    s = s.replace('        .target(name: "ThemeNight", dependencies: ["Presentation"]),\n', f'        .target(name: "ThemeNight", dependencies: ["Presentation"]),\n        .target(name: "{name}", dependencies: ["Presentation"]),\n', 1)
    m.write_text(s); y = t/"project.yml"; y.write_text(y.read_text().replace("        product: ThemeNight\n", f"        product: ThemeNight\n      - package: LCApple\n        product: {name}\n", 1))
    d = t/f"Packages/LCApple/Sources/{name}"; d.mkdir(); (d/"Probe.swift").write_text(VIEW_IO)
def add_ext_target(t, name, folder):   # a new Xcode app-extension target embedded in the app
    y = t/"project.yml"; s = y.read_text().replace("      - target: LCWidgets\n", f"      - target: LCWidgets\n      - target: {name}\n", 1)
    s = s.replace("  StoreTests:\n", f'''  {name}:
    type: app-extension
    platform: iOS
    sources: [{folder}]
    settings: {{ base: {{ PRODUCT_BUNDLE_IDENTIFIER: com.coresf.londoncommuter.next.probe, SWIFT_VERSION: "6.0", CURRENT_PROJECT_VERSION: "1", MARKETING_VERSION: "0.1", GENERATE_INFOPLIST_FILE: YES }} }}
    info: {{ path: {folder}/Info.plist, properties: {{ NSExtension: {{ NSExtensionPointIdentifier: com.apple.widgetkit-extension }} }} }}
    dependencies: [{{ package: LCApple, product: LiveActivityUI }}, {{ sdk: WidgetKit.framework }}, {{ sdk: SwiftUI.framework }}]
  StoreTests:
''', 1); y.write_text(s)
    d = t/folder; d.mkdir(); (d/"Bundle.swift").write_text("import SwiftUI\nimport WidgetKit\nimport LiveActivityUI\n@main struct ProbeBundle: WidgetBundle { var body: some Widget { DepartureLiveActivity() } }\n" + VIEW_IO.replace("import SwiftUI\n", ""))
def write(rel, text):
    def f(t): p = t/rel; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(text)
    return f
def append(rel, text):
    def f(t): p = t/rel; p.write_text(p.read_text() + text)
    return f
def app_folder(t):
    y = t/"project.yml"; y.write_text(y.read_text().replace("      - path: Resources\n", "      - path: Features\n      - path: Resources\n", 1)); write("Features/F.swift", VIEW_IO)(t)
# (name, expect, reason substring, apply)
PROBES = [
    ("new-theme-io", "RED", "NOT ALLOWED in ThemeProbe (UI): __C.NSURLSession", lambda t: add_pkg_target(t, "ThemeProbe")),
    ("odd-name-PackageProduct", "RED", "NOT ALLOWED in ThemePackageProduct (UI)", lambda t: add_pkg_target(t, "ThemePackageProduct")),
    ("ext-target-hyphen", "RED", "NOT ALLOWED in LC-Today (UI)", lambda t: add_ext_target(t, "LC-Today", "Today")),
    ("app-subfolder", "RED", "built object ProbeScreen.o", write("App/Screens/ProbeScreen.swift", VIEW_IO.replace("ProbeIOView", "ProbeScreen"))),
    ("app-source-folder", "RED", "built object F.o", app_folder),
    ("release-only-io", "RED", "NOT ALLOWED in ThemeNight (UI): __C.NSURLSession", append("Packages/LCApple/Sources/ThemeNight/NightTheme.swift",
        '\npublic struct NightProbe { public init() {}\n public func load() async { #if DEBUG\n return\n #else\n _ = try? await URLSession.shared.data(from: URL(string: "https://x")!)\n #endif\n } }\n')),
    ("hidden-core-import", "RED", "NOT ALLOWED in Domain (CORE): Foundation.Date", write("Packages/LCCore/Sources/Domain/Hidden.swift",
        'let s = "https://x"; import Foundation\npublic func hiddenNow() -> Double { Date().timeIntervalSince1970 }\n')),
    ("silgen-fopen-ui", "RED", "C._fopen", append("Packages/LCApple/Sources/ThemeClassic/ClassicTheme.swift",
        '\n@_silgen_name("fopen") func probeFopen(_ p: UnsafePointer<CChar>, _ m: UnsafePointer<CChar>) -> OpaquePointer?\npublic func probeOpen() { _ = "/x".withCString { p in "r".withCString { probeFopen(p, $0) } } }\n')),
    ("uikit-in-device", "RED", "NOT ALLOWED in Device (DEVICE): objc.UIViewController", write("Packages/LCApple/Sources/Device/ProbeScreen.swift",
        "#if os(iOS)\nimport MapKit\npublic final class ProbeScreen: UIViewController { public override func viewDidLoad() { super.viewDidLoad(); view.addSubview(UILabel()) } }\n#endif\n")),
    ("appstorage", "RED", "SwiftUI.AppStorage", append("Packages/LCApple/Sources/ThemeClassic/ClassicTheme.swift",
        '\npublic struct ProbePrefs: View { @AppStorage("k") var on = false; public init() {}; public var body: some View { Toggle("x", isOn: $on) } }\n')),
    ("dispatch-in-view", "RED", "Dispatch.", append("Packages/LCApple/Sources/ThemeClassic/ClassicTheme.swift",
        '\npublic struct ProbeLater: View { @State var s = ""; public init() {}; public var body: some View { Text(s).onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { s = "a" } } } }\n')),
    ("allowlist-foundation-extension", "RED", "would allow every extension", write("Tools/checks/ui_allow/Presentation.txt", "Foundation.extension\n")),
    ("allowlist-excluded-name", "RED", "is on EXCLUDED_SWIFTUI_IO.txt", write("Tools/checks/ui_allow/ThemeClassic.txt", "SwiftUI.AppStorage\n")),
    ("typical-screen", "GREEN", "", write("Packages/LCApple/Sources/Presentation/ProbeTypical.swift", '''import SwiftUI
public struct ProbeTypical: View {
    @State private var pick = 0; @State private var text = ""; @State private var shown = false
    let due: String
    public init(due: String) { self.due = due }
    public var body: some View {
        NavigationStack {
            Form {
                Picker("Mode", selection: $pick) { Text("Bus").tag(0); Text("Rail").tag(1) }
                TextField("Stop", text: $text).keyboardType(.numberPad)
                Text("expected.tomorrow \\(due)"); Image("logo")
                Ring().stroke(lineWidth: 2).frame(width: 40, height: 40)
            }
            .searchable(text: $text)
            .toolbar { ToolbarItem { Button("A") { withAnimation { shown.toggle() } } }; ToolbarItem { Button("B") {} } }
            .sheet(isPresented: $shown) { Text("sheet") }
            .task { try? await Task.sleep(for: .seconds(1)) }
        }
    }
}
struct Ring: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.addEllipse(in: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.maxY - r.minY)); p.move(to: CGPoint(x: r.midX, y: r.midY)); return p } }
#Preview { ProbeTypical(due: "00:12") }
''')),
]
def run(cmd, cwd, log):
    r = subprocess.run(cmd, cwd=cwd, shell=True, capture_output=True, text=True); log.append(r.stdout + r.stderr); return r.returncode
def check(t, dd):
    log = []
    ok = run("swift test --package-path Tools/LayerRules", t, log) == 0
    ok &= run("CI_PRIMARY_REPOSITORY_PATH=$PWD sh ci_scripts/ci_post_clone.sh", t, log) == 0
    for cfg, dest, extra in (("Debug", "'generic/platform=iOS Simulator'", ""), ("Release", "generic/platform=iOS", "BROKER_API_KEY=probe")):
        shutil.rmtree(dd/cfg/"Build", ignore_errors=True)   # no objects left over from another probe (package caches kept)
        if run(f"xcodebuild build -project LondonCommuter.xcodeproj -scheme LondonCommuter -configuration {cfg} -destination {dest} "
               f"-derivedDataPath {dd}/{cfg} CODE_SIGNING_ALLOWED=NO {extra} -quiet", t, log): log.append(f"BUILD FAILED {cfg}"); ok = False; continue
        ok &= run(f"python3 -I Tools/checks/ui_closed_world.py {dd}/{cfg}/Build/Intermediates.noindex", t, log) == 0
    return ok, "\n".join(log)
def main():
    only = set(sys.argv[2].split(",")) if len(sys.argv) > 2 and sys.argv[1] == "--only" else None
    work = pathlib.Path(tempfile.mkdtemp(prefix="lc-probes-")); base, dd = work/"base", work/"dd"
    shutil.copytree(ROOT, base, ignore=shutil.ignore_patterns(".build", ".git", "*.xcodeproj", "DerivedData"))
    ok, out = check(base, dd)
    if not ok: print(out[-4000:]); print("PROBES ERROR: the clean tree is not green"); sys.exit(1)
    bad = 0
    for name, expect, reason, apply in PROBES:
        if only and name not in only: continue
        t = work/"t"; shutil.rmtree(t, ignore_errors=True); shutil.copytree(base, t, ignore=shutil.ignore_patterns(".build", "*.xcodeproj"))
        apply(t); ok, out = check(t, dd)
        held = ok if expect == "GREEN" else (not ok and reason in out)
        print(f"{'HELD' if held else 'BROKEN'} {name}: expected {expect}{' (' + reason + ')' if reason else ''}, got {'green' if ok else 'red'}")
        if not held: bad += 1; print(out[-3000:])
    shutil.rmtree(work, ignore_errors=True)
    print("PROBES " + ("PASS" if not bad else f"FAIL: {bad} broken")); sys.exit(1 if bad else 0)
main()
