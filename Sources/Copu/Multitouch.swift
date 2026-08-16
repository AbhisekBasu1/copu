import AppKit
import QuartzCore

// MARK: - Private MultitouchSupport.framework bridge
//
// The struct layout below is the long-established one used by trackpad utilities
// (BetterTouchTool, MiddleClick, fingermgmt). Only `normalized.pos` and the finger
// count are read here, which keeps exposure to layout drift minimal.

struct MTPoint {
    var x: Float
    var y: Float
}

struct MTReadout {
    var pos: MTPoint
    var vel: MTPoint
}

struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalized: MTReadout
    var size: Float
    var zero1: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absolute: MTReadout
    var zero2a: Int32
    var zero2b: Int32
    var density: Float
}

private typealias MTContactCallbackF = @convention(c) (
    UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32
) -> Int32
private typealias MTDeviceCreateListF = @convention(c) () -> UnsafeMutableRawPointer?
private typealias MTRegisterContactFrameCallbackF = @convention(c) (
    UnsafeMutableRawPointer?, MTContactCallbackF?
) -> Void
private typealias MTDeviceStartF = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Void
private typealias MTDeviceStopF = @convention(c) (UnsafeMutableRawPointer?) -> Void

private let mtCallback: MTContactCallbackF = { device, touchesRaw, count, timestamp, _ in
    guard let device else { return 0 }
    let n = Int(count)
    var cx: Float = 0
    var cy: Float = 0
    if n > 0, let touchesRaw {
        let touches = touchesRaw.assumingMemoryBound(to: MTTouch.self)
        for i in 0..<n {
            cx += touches[i].normalized.pos.x
            cy += touches[i].normalized.pos.y
        }
        cx /= Float(n)
        cy /= Float(n)
    }
    MultitouchMonitor.shared.handleFrame(device: device, fingerCount: n, cx: cx, cy: cy, timestamp: timestamp)
    return 0
}

// MARK: - Three-finger tap detection

/// Per-device session state. A "tap" is: fingers went 0 → (max exactly 3) → 0
/// within 0.4s, with the three-finger centroid travelling less than 5% of the
/// pad — which cleanly rejects three-finger swipes (Mission Control, Spaces).
final class ThreeFingerTapDetector {
    private let lock = NSLock()
    private var active = false
    private var sessionStart: TimeInterval = 0
    private var lastFrameTime: TimeInterval = 0
    private var maxFingers = 0
    private var sawThree = false
    private var moved = false
    private var threeStartX: Float = 0
    private var threeStartY: Float = 0

    var lastReportedCount = -1  // probe logging only

    private let maxTapDuration: TimeInterval = 0.40
    private let maxTravel: Float = 0.05

    func process(fingerCount: Int, cx: Float, cy: Float, timestamp: TimeInterval) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        // If the stream went quiet mid-session (missed release frame), reset.
        if active && timestamp - lastFrameTime > 1.0 { active = false }
        lastFrameTime = timestamp

        if fingerCount > 0 {
            if !active {
                active = true
                sessionStart = timestamp
                maxFingers = 0
                sawThree = false
                moved = false
            }
            maxFingers = max(maxFingers, fingerCount)
            if fingerCount == 3 {
                if !sawThree {
                    sawThree = true
                    threeStartX = cx
                    threeStartY = cy
                } else {
                    let dx = cx - threeStartX
                    let dy = cy - threeStartY
                    if (dx * dx + dy * dy).squareRoot() > maxTravel { moved = true }
                }
            }
            return false
        } else {
            guard active else { return false }
            active = false
            let duration = timestamp - sessionStart
            return maxFingers == 3 && duration <= maxTapDuration && !moved
        }
    }
}

// MARK: - Monitor

final class MultitouchMonitor {
    static let shared = MultitouchMonitor()

    private(set) var deviceCount = 0
    private(set) var framesSeen = 0  // diagnostics only; benign if racy
    var onTap: (() -> Void)?         // invoked on the main queue
    var probeLog: ((String) -> Void)?

    // Device state, guarded by stateLock: the MT thread reads `detectors`
    // while restarts rebuild it.
    private let stateLock = NSLock()
    private var detectors: [UnsafeMutableRawPointer: ThreeFingerTapDetector] = [:]
    private var activeDevices: [UnsafeMutableRawPointer] = []
    private var deviceListPtr: UnsafeMutableRawPointer?

    private var createList: MTDeviceCreateListF?
    private var register: MTRegisterContactFrameCallbackF?
    private var unregister: MTRegisterContactFrameCallbackF?
    private var startDevice: MTDeviceStartF?
    private var stopDevice: MTDeviceStopF?

    private var lastFire: CFTimeInterval = 0
    private let fireLock = NSLock()

    private var observersInstalled = false
    private var pendingRestart: DispatchWorkItem?
    private var watchdogTimer: Timer?
    private var mouseMonitor: Any?
    private var framesAtLastCheck = 0
    private var lastMouseMove: CFTimeInterval = CACurrentMediaTime()

    // MARK: Lifecycle

    @discardableResult
    func start() -> Int {
        if deviceCount > 0 { return deviceCount }
        guard loadFramework() else { return 0 }
        return startDevices()
    }

    /// The private touch stream dies silently when the Mac sleeps (the device
    /// handles go stale), so tear everything down and re-create it.
    func restart() {
        guard loadFramework() else { return }
        stopDevices()
        startDevices()
        probeLog?("multitouch listeners restarted")
    }

    /// Auto-recovery, for app mode (not the probe): restart the listeners on
    /// wake, and run a watchdog that restarts them whenever the pointer is
    /// moving but no touch frames arrive.
    func installResilience() {
        guard !observersInstalled else { return }
        observersInstalled = true

        let center = NSWorkspace.shared.notificationCenter
        let wakeEvents: [Notification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification,
        ]
        for name in wakeEvents {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Give the trackpad a moment to come back before reattaching.
                self?.scheduleRestart(after: 1.5)
            }
        }

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.lastMouseMove = CACurrentMediaTime()
        }
        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.watchdogTick()
        }
    }

    private func scheduleRestart(after delay: TimeInterval) {
        pendingRestart?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.restart() }
        pendingRestart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func watchdogTick() {
        let framesNow = framesSeen
        defer { framesAtLastCheck = framesNow }
        let pointerActive = CACurrentMediaTime() - lastMouseMove < 30
        if pointerActive && framesNow == framesAtLastCheck && deviceCount > 0 {
            scheduleRestart(after: 0)
        }
    }

    // MARK: Devices

    private func loadFramework() -> Bool {
        if createList != nil { return true }
        guard
            let handle = dlopen(
                "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
                RTLD_NOW
            ),
            let createListSym = dlsym(handle, "MTDeviceCreateList"),
            let registerSym = dlsym(handle, "MTRegisterContactFrameCallback"),
            let unregisterSym = dlsym(handle, "MTUnregisterContactFrameCallback"),
            let startSym = dlsym(handle, "MTDeviceStart"),
            let stopSym = dlsym(handle, "MTDeviceStop")
        else { return false }
        createList = unsafeBitCast(createListSym, to: MTDeviceCreateListF.self)
        register = unsafeBitCast(registerSym, to: MTRegisterContactFrameCallbackF.self)
        unregister = unsafeBitCast(unregisterSym, to: MTRegisterContactFrameCallbackF.self)
        startDevice = unsafeBitCast(startSym, to: MTDeviceStartF.self)
        stopDevice = unsafeBitCast(stopSym, to: MTDeviceStopF.self)
        return true
    }

    @discardableResult
    private func startDevices() -> Int {
        guard let createList, let register, let startDevice else { return 0 }
        guard let listPtr = createList() else { return 0 }
        let list = unsafeBitCast(listPtr, to: CFArray.self)

        var devices: [UnsafeMutableRawPointer] = []
        for i in 0..<CFArrayGetCount(list) {
            if let d = CFArrayGetValueAtIndex(list, i) {
                devices.append(UnsafeMutableRawPointer(mutating: d))
            }
        }
        var freshDetectors: [UnsafeMutableRawPointer: ThreeFingerTapDetector] = [:]
        for d in devices { freshDetectors[d] = ThreeFingerTapDetector() }

        stateLock.lock()
        deviceListPtr = listPtr
        activeDevices = devices
        detectors = freshDetectors
        stateLock.unlock()

        for d in devices {
            register(d, mtCallback)
            startDevice(d, 0)
        }
        deviceCount = devices.count
        return deviceCount
    }

    private func stopDevices() {
        stateLock.lock()
        let devices = activeDevices
        let listPtr = deviceListPtr
        activeDevices = []
        deviceListPtr = nil
        stateLock.unlock()

        if let unregister, let stopDevice {
            for d in devices {
                unregister(d, mtCallback)
                stopDevice(d)
            }
        }
        // MTDeviceCreateList follows the CF Create rule; releasing the array
        // releases the (now stopped) device refs with it.
        if let listPtr {
            Unmanaged<CFArray>.fromOpaque(listPtr).release()
        }
        deviceCount = 0
    }

    // MARK: Frames

    func handleFrame(device: UnsafeMutableRawPointer, fingerCount: Int, cx: Float, cy: Float, timestamp: TimeInterval) {
        stateLock.lock()
        let detector = detectors[device]
        stateLock.unlock()
        guard let detector else { return }

        framesSeen &+= 1
        if let probeLog, fingerCount != detector.lastReportedCount {
            detector.lastReportedCount = fingerCount
            probeLog("fingers: \(fingerCount)")
        }
        if detector.process(fingerCount: fingerCount, cx: cx, cy: cy, timestamp: timestamp) {
            tapDetected()
        }
    }

    private func tapDetected() {
        fireLock.lock()
        let now = CACurrentMediaTime()
        let accepted = now - lastFire > 0.35
        if accepted { lastFire = now }
        fireLock.unlock()
        guard accepted else { return }
        probeLog?("★ three-finger tap")
        DispatchQueue.main.async { [self] in onTap?() }
    }
}

// MARK: - Probe mode

func runProbe(seconds: TimeInterval) -> Never {
    print("Copu trackpad probe — watching for \(Int(seconds))s")
    let monitor = MultitouchMonitor.shared
    monitor.probeLog = { print($0) }
    let n = monitor.start()
    if n == 0 {
        print("✗ No multitouch devices found (no trackpad, or the private framework is unavailable).")
        exit(1)
    }
    print("✓ Listening on \(n) multitouch device(s). Touch the trackpad; try a three-finger tap…")
    Thread.sleep(forTimeInterval: seconds)
    if monitor.framesSeen > 0 {
        print("Done — saw \(monitor.framesSeen) touch frames.")
    } else {
        print("Done — no touch frames seen. If you did touch the trackpad, grant Input Monitoring to Copu in System Settings → Privacy & Security.")
    }
    exit(0)
}
