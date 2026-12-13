import AppKit
import MarblesContent

if CommandLine.arguments.contains("--validate-content") {
    _ = BundledContent.loadOrExit()
    exit(0)
}

/// `--snapshot <dir>`: renders the reference screens to PNG files in `dir` and exits, without the menu bar item
/// or any audio.
if let index = CommandLine.arguments.firstIndex(of: "--snapshot") {
    guard CommandLine.arguments.indices.contains(index + 1) else {
        FileHandle.standardError.write(Data("--snapshot needs a directory\n".utf8))
        exit(2)
    }
    let dir = URL(fileURLWithPath: CommandLine.arguments[index + 1])
    MainActor.assumeIsolated {
        do {
            try Snapshot.renderAll(to: dir)
        } catch {
            FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
            exit(1)
        }
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
// `--tune`: the menu bar app as usual, plus the "Brown tuning" window.
delegate.showsTuningWindow = CommandLine.arguments.contains("--tune") // Temporary: brown tuning
app.delegate = delegate
app.run()
