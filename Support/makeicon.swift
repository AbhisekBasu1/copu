// Generates the app icon. Run: swift Support/makeicon.swift <output.icns> [source.png]
import AppKit

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIcon.icns"
let source = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Support/AppIcon.png"

guard let master = NSImage(contentsOfFile: source) else {
    print("makeicon: could not read source image at \(source)")
    exit(1)
}

func pngData(size pixels: Int) -> Data? {
    guard
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ),
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    master.draw(
        in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
        from: NSRect(origin: .zero, size: master.size),
        operation: .copy,
        fraction: 1
    )
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

do {
    let fm = FileManager.default
    let iconset = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("Copu-\(getpid()).iconset")
    try? fm.removeItem(at: iconset)
    try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
    for base in [16, 32, 128, 256, 512] {
        guard let d1 = pngData(size: base), let d2 = pngData(size: base * 2) else {
            print("makeicon: failed to render \(base)px")
            exit(1)
        }
        try d1.write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
        try d2.write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
    }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    proc.arguments = ["-c", "icns", iconset.path, "-o", output]
    try proc.run()
    proc.waitUntilExit()
    try? fm.removeItem(at: iconset)
    exit(proc.terminationStatus == 0 ? 0 : 1)
} catch {
    print("makeicon: \(error)")
    exit(1)
}
