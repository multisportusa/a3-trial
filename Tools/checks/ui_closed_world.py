#!/usr/bin/env python3
"""ui_closed_world.py <DerivedData Build/Intermediates dir>: S3b, the closed world on what the build holds.
Starts from what is built, not from names (v2.4 review M1): every object file is placed in the target whose innermost
`*.build` folder holds it, whatever the name (hyphens, spaces); an object that cannot be placed is an error. Every target
is in exactly one class with a rule; a target in no named class is UI. Fails closed: a missing class member, no UI
target, a UI target with no SwiftUI reference, an unplaceable object, or a forbidden allowlist entry is an error.
  CORE      Domain, Application: our modules, the Swift runtime, RealModule, and C names the SDK's libsystem_m and
            libcompiler_rt export (maths only, read from the SDK's own libm.tbd: no hand list), + ui_allow/core.txt.
  MATHS     the pinned swift-numerics targets: the same rule as CORE (they ship inside the core).
  CONTRACT  ActivityContract: our modules, the Swift runtime, ui_allow/contract.txt only.
  DEVICE    Device: may reach the device, never UI: no SwiftUI/SwiftUICore/UIKit/WidgetKit name, no UI* or MK*View class.
  SHELL     the app and widget programs: exactly their one composition file each (SHELL_FILES); the widget shell is
            also checked as UI. The app shell may wire anything, which is why it is held to one built object.
  UI        everything else: every outside name must be on ui_allow/common.txt + ui_allow/<Target>.txt."""
import collections, pathlib, re, subprocess, sys
CORE = {"Domain", "Application"}
MATHS = {"RealModule", "_NumericsShims", "Numerics", "ComplexModule", "IntegerUtilities"}
CONTRACT = {"ActivityContract"}
DEVICE = {"Device"}
SHELL_FILES = {"LondonCommuter": {"LondonCommuterApp.o"}, "LCWidgets": {"LCWidgetsBundle.o"}}
UI_SHELLS = {"LCWidgets"}
DEVICE_NO_UI_MODULES = {"SwiftUI", "SwiftUICore", "UIKit", "WidgetKit"}
DEVICE_NO_UI_OBJC = re.compile(r"^(UI|MK\w*View$|MK\w*Renderer$)")
# A module-wide extension entry allows every extension method of that module; only these may have one (v2.3 m1).
EXTENSION_OK = {"SwiftUI", "SwiftUICore", "WidgetKit", "os", "DeveloperToolsSupport"}
RUNTIME_C = re.compile(r"^_(swift_|_swift_|objc_(retain|release|autorelease|retainAutoreleasedReturnValue|claimAutoreleasedReturnValue|alloc|msgSend$|opt_self)|_*stack_chk|_?swift|memcpy$|memset$|memmove$|malloc_size$|bzero$|free$|malloc$|__chkstk_darwin$|__dso_handle$)")
here = pathlib.Path(__file__).parent; build = pathlib.Path(sys.argv[1])
def sdk_maths():
    """C names exported by libsystem_m and libcompiler_rt, from the iOS SDK's text stub (it holds all of libSystem)."""
    sdk = subprocess.run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], capture_output=True, text=True).stdout.strip()
    out = set()
    for d in (pathlib.Path(sdk)/"usr/lib/libm.tbd").read_text().split("\n--- "):
        m = re.search(r"install-name:\s*'([^']+)'", d)
        if m and m.group(1).endswith(("/libsystem_m.dylib", "/libcompiler_rt.dylib")) and "exports:" in d:
            out |= {f"C.{x}" for x in re.findall(r"\b(_[A-Za-z0-9_]+)\b", d.split("exports:", 1)[1])}
    if len(out) < 300: print(f"UI_CHECK_ERROR: SDK maths export list not found under {sdk}"); sys.exit(1)
    return out
def lines(f): return {l.strip() for l in f.read_text().splitlines() if l.strip() and not l.startswith("#")} if f.exists() else set()
EXCLUDED = {f"{m}.{n}" for n in lines(here/"ui_allow/EXCLUDED_SWIFTUI_IO.txt") for m in ("SwiftUI", "SwiftUICore")}
for f in sorted((here/"ui_allow").glob("*.txt")):
    if f.name == "EXCLUDED_SWIFTUI_IO.txt": continue
    for l in lines(f):
        if l.endswith(".extension") and l.split(".")[0] not in EXTENSION_OK:
            print(f"UI_CHECK_ERROR {f.name}: '{l}' would allow every extension of a non-UI module"); sys.exit(1)
        if l in EXCLUDED:   # an excluded storage/network/file type may not come back through any allowlist (v2.5 review m5)
            print(f"UI_CHECK_ERROR {f.name}: '{l}' is on EXCLUDED_SWIFTUI_IO.txt"); sys.exit(1)
MATHS_C = sdk_maths()
targets, bad = collections.defaultdict(list), 0
for o in sorted(build.rglob("*.o")):
    names = [p[:-len(".build")] for p in o.relative_to(build).parts[:-1] if p.endswith(".build")]
    if not names: print(f"UI_CHECK_ERROR object outside any target folder: {o}"); bad += 1; continue
    t = re.sub(r"-t$", "", names[-1])
    targets[t].append(o)
OWN = {"Swift", "_Concurrency", "_StringProcessing", "Builtin"} | set(targets)
def owners(sym):
    if sym.startswith(("_OBJC_CLASS_$_", "_OBJC_METACLASS_$_")): return [("objc", sym.split("$_")[1])]
    if not sym.startswith(("_$s", "$s")): return [] if RUNTIME_C.match(sym) else [("C", sym)]
    tree = subprocess.run(["xcrun", "swift-demangle", "--tree-only", sym.lstrip("_")], capture_output=True, text=True).stdout
    out, mod = [], None
    for line in tree.splitlines():
        m = re.search(r'kind=Module, text="([^"]+)"', line)
        if m:   # a module named before another module is an extension's owner (Foundation's String(contentsOfFile:))
            if mod is not None and mod not in OWN: out.append((mod, "extension"))
            mod = m.group(1); continue
        i = re.search(r'kind=Identifier, text="([^"]+)"', line)
        if i and mod is not None:
            if mod not in OWN: out.append((mod, i.group(1)))
            mod = None
    return out
def used(objs):
    syms = set()
    for o in objs: syms |= {l.split()[-1] for l in subprocess.run(["nm", "-u", str(o)], capture_output=True, text=True).stdout.splitlines() if l.strip()}
    return {f"{m}.{n}" for s in syms for m, n in owners(s)}
def cls(t):
    for name, members in (("CORE", CORE), ("MATHS", MATHS), ("CONTRACT", CONTRACT), ("DEVICE", DEVICE), ("SHELL", set(SHELL_FILES))):
        if t in members: return name
    return "UI"
for t in sorted(CORE | DEVICE | CONTRACT | set(SHELL_FILES)):
    if t not in targets: print(f"UI_CHECK_ERROR {t}: no objects in this build (class member missing)"); bad += 1
if not any(cls(t) == "UI" for t in targets): print(f"UI_CHECK_ERROR: no UI target found under {build}"); bad += 1
report = []
for t, objs in sorted(targets.items()):
    c = cls(t); new = []
    if c == "SHELL":
        extra = sorted({o.name for o in objs} - SHELL_FILES[t])
        for e in extra: print(f"NOT ALLOWED in shell {t}: built object {e} (a shell is its one composition file)"); bad += 1
        if t not in UI_SHELLS: report.append(f"SHELL {t}: {len(objs)} objects, {len(extra)} extra"); continue
        c = "UI"
    u = used(objs)
    if c in ("CORE", "MATHS"):
        ok = lines(here/"ui_allow/core.txt") | MATHS_C; new = sorted(x for x in u if x.split(".")[0] not in MATHS and x not in ok)
    elif c == "CONTRACT":
        ok = lines(here/"ui_allow/contract.txt"); new = sorted(x for x in u if x not in ok)
    elif c == "DEVICE":
        new = sorted(x for x in u if x.split(".")[0] in DEVICE_NO_UI_MODULES or (x.startswith(("objc.", "__C.")) and DEVICE_NO_UI_OBJC.match(x.split(".", 1)[1])))
    else:
        if t not in UI_SHELLS and not any(x.startswith(("SwiftUI.", "SwiftUICore.")) for x in u):
            print(f"UI_CHECK_ERROR {t}: no SwiftUI reference: not a real UI build (name it in a class if it is not UI)"); bad += 1; continue
        ok = lines(here/"ui_allow/common.txt") | lines(here/f"ui_allow/{t}.txt"); new = sorted(x for x in u if x not in ok)
    report.append(f"{c} {t}: {len(objs)} objects, {len(u)} outside names, {len(new)} not allowed")
    for x in new: print(f"NOT ALLOWED in {t} ({c}): {x}"); bad += 1
print("\n".join(report)); print("CLOSED WORLD " + ("FAIL" if bad else "PASS")); sys.exit(1 if bad else 0)
