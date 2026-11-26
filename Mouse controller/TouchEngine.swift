import CoreGraphics
import Foundation

// MARK: - MultitouchSupport bridging

// Layout of the private MultitouchSupport structs (96 bytes per touch on 64-bit).
nonisolated struct MTPoint {
    var x: Float
    var y: Float
}

nonisolated struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

nonisolated struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var identifier: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalized: MTVector
    var size: Float
    var zero1: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absolute: MTVector
    var zero2: (Int32, Int32)
    var unknown2: Float
}

typealias MTDeviceRef = UnsafeMutableRawPointer
/// Touches arrive as a raw pointer to `MTTouch` values, since Swift structs can't appear in C signatures.
typealias MTContactCallback = @convention(c) (MTDeviceRef?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

/// Loads MultitouchSupport.framework at runtime, so the app doesn't link against a private framework.
nonisolated enum MultitouchSupport {
    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    private typealias RegisterFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
    private typealias StartFn = @convention(c) (MTDeviceRef, Int32) -> Void
    private typealias StopFn = @convention(c) (MTDeviceRef) -> Void
    private typealias FamilyFn = @convention(c) (MTDeviceRef, UnsafeMutablePointer<Int32>) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    private static let createListFn = symbol("MTDeviceCreateList", as: CreateListFn.self)
    private static let registerFn = symbol("MTRegisterContactFrameCallback", as: RegisterFn.self)
    private static let unregisterFn = symbol("MTUnregisterContactFrameCallback", as: RegisterFn.self)
    private static let startFn = symbol("MTDeviceStart", as: StartFn.self)
    private static let stopFn = symbol("MTDeviceStop", as: StopFn.self)
    private static let familyIDFn = symbol("MTDeviceGetFamilyID", as: FamilyFn.self)

    static var isAvailable: Bool { createListFn != nil && registerFn != nil && startFn != nil }

    /// Family IDs reported by Magic Mouse models.
    private static let magicMouseFamilies: ClosedRange<Int32> = 112...113

    /// Returns the connected Magic Mouse devices. The array must be kept alive while the devices are used.
    static func magicMice() -> (devices: [MTDeviceRef], storage: CFArray?) {
        guard let list = createListFn?()?.takeRetainedValue() else { return ([], nil) }
        let devices = (list as [AnyObject])
            .map { Unmanaged.passUnretained($0).toOpaque() }
            .filter { device in
                var family: Int32 = 0
                _ = familyIDFn?(device, &family)
                return magicMouseFamilies.contains(family)
            }
        return (devices, list)
    }

    static func start(_ device: MTDeviceRef, callback: MTContactCallback) {
        registerFn?(device, callback)
        startFn?(device, 0)
    }

    static func stop(_ device: MTDeviceRef, callback: MTContactCallback) {
        unregisterFn?(device, callback)
        stopFn?(device)
    }
}

// MARK: - Tap detection

/// Turns raw touch frames into tap gestures. Touch frames arrive on a private background thread.
nonisolated final class TouchEngine: @unchecked Sendable {
    struct Configuration {
        var maxTapDuration: TimeInterval = 0.22
        var maxMovement: Float = 0.04
    }

    static let shared = TouchEngine()

    /// Called on the main queue with the finger count and the time the tap started.
    var onTap: (@MainActor (Int, TimeInterval) -> Void)?

    /// Called on the main queue with normalized finger positions while `isObservingTouches` is on.
    var onTouchesChanged: (@MainActor ([CGPoint]) -> Void)?

    private let lock = NSLock()
    private var configuration = Configuration()
    private var devices: [MTDeviceRef] = []
    private var deviceStorage: CFArray?
    private var observingTouches = false
    private var lastTouchPublish: TimeInterval = 0
    private var lastTouchCount = 0

    /// A finger currently on the surface.
    private struct Contact {
        let start: TimeInterval
        let origin: MTPoint
        var maxDistance: Float = 0
    }

    // Per-finger tracking, so fingers resting on the mouse don't block taps from other fingers.
    private var contacts: [Int32: Contact] = [:]
    /// Start times of quick contacts that ended and belong to the tap being assembled.
    private var pendingTaps: [TimeInterval] = []
    /// Last time a physical mouse button was seen held down.
    private var lastButtonPress: TimeInterval = -.infinity

    /// Touches starting this soon after a physical press belong to that click, not to a tap:
    /// pressing the shell can make the sensor report the finger again just after the press.
    private static let physicalClickWindow: TimeInterval = 0.3

    /// Reads the hardware button state directly. Watching click events with a global NSEvent
    /// monitor instead stops this app's own windows from receiving clicks.
    static func isPhysicalButtonDown() -> Bool {
        [CGMouseButton.left, .right, .center].contains { CGEventSource.buttonState(.hidSystemState, button: $0) }
    }

    private static let callback: MTContactCallback = { _, touches, count, _, _ in
        TouchEngine.shared.handle(touches: touches, count: Int(count))
        return 0
    }

    var deviceCount: Int {
        lock.withLock { devices.count }
    }

    /// Live touch updates are only sent while a view is showing them.
    var isObservingTouches: Bool {
        get { lock.withLock { observingTouches } }
        set { lock.withLock { observingTouches = newValue } }
    }

    func update(_ configuration: Configuration) {
        lock.withLock { self.configuration = configuration }
    }

    /// (Re)attaches to all connected Magic Mouse devices. Returns the number found.
    @discardableResult
    func restart() -> Int {
        stop()
        let found = MultitouchSupport.magicMice()
        lock.withLock {
            devices = found.devices
            deviceStorage = found.storage
        }
        found.devices.forEach { MultitouchSupport.start($0, callback: Self.callback) }
        return found.devices.count
    }

    func stop() {
        let current = lock.withLock {
            let current = devices
            devices = []
            deviceStorage = nil
            contacts = [:]
            pendingTaps = []
            lastButtonPress = -.infinity
            return current
        }
        current.forEach { MultitouchSupport.stop($0, callback: Self.callback) }
    }

    private func handle(touches: UnsafeMutableRawPointer?, count: Int) {
        // States 3 (make touch) and 4 (touching) mean a finger is on the surface.
        let active = touches.map { pointer in
            UnsafeBufferPointer(start: pointer.assumingMemoryBound(to: MTTouch.self), count: count).filter { (3...4).contains($0.state) }
        } ?? []
        let now = ProcessInfo.processInfo.systemUptime
        let buttonDown = Self.isPhysicalButtonDown()

        var tap: (fingers: Int, start: TimeInterval)?
        var livePositions: [CGPoint]?
        lock.withLock {
            // Throttle live updates to ~30 per second, but always send finger count changes.
            if observingTouches, active.count != lastTouchCount || now - lastTouchPublish > 1.0 / 30 {
                lastTouchCount = active.count
                lastTouchPublish = now
                livePositions = active.map { CGPoint(x: CGFloat($0.normalized.position.x), y: CGFloat($0.normalized.position.y)) }
            }

            if buttonDown {
                lastButtonPress = now
            }

            // Track every finger on the surface and how far it has moved.
            for touch in active {
                let position = touch.normalized.position
                if var contact = contacts[touch.identifier] {
                    contact.maxDistance = max(contact.maxDistance, hypotf(position.x - contact.origin.x, position.y - contact.origin.y))
                    contacts[touch.identifier] = contact
                } else {
                    contacts[touch.identifier] = Contact(start: now, origin: position)
                }
            }

            // A finger that lifted quickly without sliding is a tap; long or moving contacts are ignored.
            let activeIDs = Set(active.map(\.identifier))
            for (id, contact) in contacts where !activeIDs.contains(id) {
                contacts[id] = nil
                if isTapCandidate(contact, now: now) {
                    pendingTaps.append(contact.start)
                }
            }

            // Fingers tapped together form one gesture: emit it once no finger on the surface
            // could still turn out to be part of it.
            let stillPossible = contacts.values.contains { isTapCandidate($0, now: now) }
            if !pendingTaps.isEmpty, !stillPossible, let start = pendingTaps.min() {
                tap = (pendingTaps.count, start)
                pendingTaps = []
            }
        }

        if let livePositions {
            DispatchQueue.main.async { [onTouchesChanged] in
                MainActor.assumeIsolated { onTouchesChanged?(livePositions) }
            }
        }
        if let tap {
            DispatchQueue.main.async { [onTap] in
                MainActor.assumeIsolated { onTap?(tap.fingers, tap.start) }
            }
        }
    }

    private func isTapCandidate(_ contact: Contact, now: TimeInterval) -> Bool {
        now - contact.start <= configuration.maxTapDuration
            && contact.maxDistance <= configuration.maxMovement
            && lastButtonPress < contact.start - Self.physicalClickWindow
    }
}
