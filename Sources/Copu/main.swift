import AppKit

// Diagnostic mode: `Copu --probe [seconds]` prints raw trackpad activity and exits.
if let probeIndex = CommandLine.arguments.firstIndex(of: "--probe") {
    let next = CommandLine.arguments.dropFirst(probeIndex + 1).first
    let seconds = next.flatMap(Double.init) ?? 20
    runProbe(seconds: seconds)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
