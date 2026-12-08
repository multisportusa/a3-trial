// layer-rules --root <checkout> --map <layers.json> --ls-tree -     CI: stdin = `git -C <checkout> ls-tree -r -z --full-tree HEAD`
//                                                                   (git's own listing with modes decides what is there)
// layer-rules --root <folder> --map <layers.json> --files-from -    local: stdin = NUL-separated paths
//                                                                   (`git ls-files -z -co --exclude-standard |`)
// layer-rules --self-test                                           run only the planted breaches
// Exit: 0 no breach, 1 breaches (listed), 2 the judge cannot judge (self-test failed, bad map, unreadable input).
import Foundation
import LayerRulesKit

func stop(_ message: String) -> Never {
    print(message)
    exit(2)
}

let args = Array(CommandLine.arguments.dropFirst())
let failures = SelfTest.run()
if !failures.isEmpty {
    for f in failures { print("SELF-TEST FAIL \(f)") }
    stop("layer-rules: self-test FAILED (\(failures.count)); this judge does not judge")
}
print("layer-rules: self-test passed (\(SelfTest.caseCount) checks)")
if args == ["--self-test"] { exit(0) }
guard args.count == 6, args[0] == "--root", args[2] == "--map", ["--ls-tree", "--files-from"].contains(args[4]), args[5] == "-" else {
    stop("usage: layer-rules --root <folder> --map <layers.json> (--ls-tree - | --files-from -) | --self-test")
}

func loadMap(_ path: String) -> LayerMap {
    do { return try LayerMap.load(Data(contentsOf: URL(fileURLWithPath: path))) } catch { stop("MAP_ERROR \(path): \(error)") }
}

func readTree(_ root: String) -> [Entry] {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    do {
        if args[4] == "--ls-tree" {
            return try Tree.fromListing(Tree.parseListing(data), read: Tree.checkoutReader(root: root))
        }
        let paths = data.split(separator: 0).map { raw -> String in
            guard let p = String(data: Data(raw), encoding: .utf8) else { stop("layer-rules: a listed path is not UTF-8; refusing to skip it") }
            return p
        }
        return try Tree.listed(root: root, paths: paths)
    } catch { stop("layer-rules: cannot read \(root): \(error)") }
}

let map = loadMap(args[3])
let entries = readTree(args[1])
let swiftFiles = entries.filter { $0.kind == .file && $0.path.lowercased().hasSuffix(".swift") }.count
if swiftFiles == 0 { stop("layer-rules: no Swift files in the input; refusing to call that green") }
let breaches = Judge.judge(entries, map)
for b in breaches { print(b) }
print("layer-rules: \(entries.count) files, \(swiftFiles) Swift, \(breaches.count) breaches")
exit(breaches.isEmpty ? 0 : 1)
