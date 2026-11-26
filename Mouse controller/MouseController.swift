import AppKit
import ApplicationServices
import Observation
import OSLog
import ServiceManagement

/// A recognized tap, shown as live feedback in the interface.
struct RecognizedGesture: Equatable {
    let fingers: Int
    let action: GestureAction
    let date: Date
}

/// Owns the user settings and connects the touch engine to click actions.
@Observable
final class MouseController {
    // MARK: Settings (persisted in UserDefaults)

    var isEnabled: Bool { didSet { save(isEnabled, "isEnabled") } }
    var oneFingerTap: Bool { didSet { save(oneFingerTap, "oneFingerTap") } }
    var twoFingerTap: Bool { didSet { save(twoFingerTap, "twoFingerTap") } }
    var threeFingerTap: Bool { didSet { save(threeFingerTap, "threeFingerTap") } }
    var customGestures: Bool { didSet { save(customGestures, "customGestures") } }

    var oneFingerAction: GestureAction { didSet { save(oneFingerAction.rawValue, "oneFingerAction") } }
    var twoFingerAction: GestureAction { didSet { save(twoFingerAction.rawValue, "twoFingerAction") } }
    var threeFingerAction: GestureAction { didSet { save(threeFingerAction.rawValue, "threeFingerAction") } }

    var maxTapDuration: Double { didSet { save(maxTapDuration, "maxTapDuration"); pushConfiguration() } }
    var movementTolerance: Double { didSet { save(movementTolerance, "movementTolerance"); pushConfiguration() } }

    // MARK: Status

    private(set) var connectedMice = 0
    private(set) var hasAccessibility = AXIsProcessTrusted()
    private(set) var loginItemStatus = SMAppService.mainApp.status
    private(set) var loginItemError: String?
    private(set) var lastGesture: RecognizedGesture?
    private(set) var totalTaps: Int { didSet { save(totalTaps, "totalTaps") } }
    /// Normalized positions (0...1) of fingers currently on the mouse, while observed.
    private(set) var liveTouches: [CGPoint] = []
    let frameworkAvailable = MultitouchSupport.isAvailable

    /// On when registered, including while waiting for approval in System Settings.
    var launchAtLogin: Bool {
        loginItemStatus == .enabled || loginItemStatus == .requiresApproval
    }

    var loginItemNeedsApproval: Bool {
        loginItemStatus == .requiresApproval
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    /// Diagnostics, readable with: log show --predicate 'subsystem == "io.github.joaovmo.TouchPilot"'
    @ObservationIgnored private let log = Logger(subsystem: "io.github.joaovmo.TouchPilot", category: "taps")
    @ObservationIgnored private var lastPhysicalClick: TimeInterval = 0
    @ObservationIgnored private var monitorTask: Task<Void, Never>?
    @ObservationIgnored private var touchObservers = 0

    init() {
        defaults.register(defaults: [
            "isEnabled": true,
            "oneFingerTap": true,
            "twoFingerTap": true,
            "threeFingerTap": true,
            "customGestures": true,
            "maxTapDuration": 0.22,
            "movementTolerance": 0.04,
        ])
        isEnabled = defaults.bool(forKey: "isEnabled")
        oneFingerTap = defaults.bool(forKey: "oneFingerTap")
        twoFingerTap = defaults.bool(forKey: "twoFingerTap")
        threeFingerTap = defaults.bool(forKey: "threeFingerTap")
        customGestures = defaults.bool(forKey: "customGestures")
        oneFingerAction = Self.action(defaults, "oneFingerAction", fallback: .leftClick)
        twoFingerAction = Self.action(defaults, "twoFingerAction", fallback: .rightClick)
        threeFingerAction = Self.action(defaults, "threeFingerAction", fallback: .middleClick)
        maxTapDuration = defaults.double(forKey: "maxTapDuration")
        movementTolerance = defaults.double(forKey: "movementTolerance")
        totalTaps = defaults.integer(forKey: "totalTaps")

        start()
    }

    // MARK: Lifecycle

    private func start() {
        log.notice("launch: accessibility=\(AXIsProcessTrusted(), privacy: .public) postEvents=\(CGPreflightPostEventAccess(), privacy: .public)")
        pushConfiguration()
        TouchEngine.shared.onTap = { [weak self] fingers, start in
            self?.handleTap(fingers: fingers, startedAt: start)
        }
        TouchEngine.shared.onTouchesChanged = { [weak self] points in
            self?.liveTouches = points
        }
        reconnect()
        monitorPhysicalClicks()

        if !hasAccessibility {
            requestAccessibility()
        }

        // Re-attach after sleep, since Bluetooth devices reconnect with new device references.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconnect() }
        }

        // Periodically refresh permission and login item state, and pick up a newly connected mouse.
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }
                self.hasAccessibility = AXIsProcessTrusted()
                self.loginItemStatus = SMAppService.mainApp.status
                if MultitouchSupport.magicMice().devices.count != self.connectedMice {
                    self.reconnect()
                }
            }
        }
    }

    func reconnect() {
        connectedMice = TouchEngine.shared.restart()
    }

    /// Views showing live touches call this on appear/disappear, so tracking only runs when visible.
    func observeTouches(_ observing: Bool) {
        touchObservers = max(0, touchObservers + (observing ? 1 : -1))
        TouchEngine.shared.isObservingTouches = touchObservers > 0
        if touchObservers == 0 {
            liveTouches = []
        }
    }

    // MARK: Permissions

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        hasAccessibility = AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Launch at login

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
        }
        loginItemStatus = SMAppService.mainApp.status
        if loginItemStatus == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    // MARK: Gestures

    /// Action used for a finger count, honoring the per-gesture switches and customization toggle.
    func action(forFingers fingers: Int) -> GestureAction {
        switch fingers {
        case 1: oneFingerTap ? (customGestures ? oneFingerAction : .leftClick) : .none
        case 2: twoFingerTap ? (customGestures ? twoFingerAction : .rightClick) : .none
        case 3: threeFingerTap ? (customGestures ? threeFingerAction : .middleClick) : .none
        default: .none
        }
    }

    func resetStatistics() {
        totalTaps = 0
    }

    private func handleTap(fingers: Int, startedAt start: TimeInterval) {
        guard isEnabled else { return }
        // Wait briefly so a physical click that happened during the touch is seen first,
        // then skip the tap: the user pressed the button and doesn't need a second click.
        // Pressing the mouse shell can make the sensor report the finger again just after the
        // press, so the window reaches back before the contact started.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(40))
            let sinceClick = start - lastPhysicalClick
            guard NSEvent.pressedMouseButtons == 0,
                  lastPhysicalClick < start - Self.physicalClickWindow else {
                log.notice("tap \(fingers, privacy: .public) fingers skipped: physical click \(sinceClick, format: .fixed(precision: 3), privacy: .public)s before touch, buttons=\(NSEvent.pressedMouseButtons, privacy: .public)")
                return
            }
            let action = action(forFingers: fingers)
            guard action != .none else { return }
            log.notice("tap \(fingers, privacy: .public) fingers -> \(action.rawValue, privacy: .public), accessibility=\(AXIsProcessTrusted(), privacy: .public) postEvents=\(CGPreflightPostEventAccess(), privacy: .public)")
            ClickPoster.perform(action)
            lastGesture = RecognizedGesture(fingers: fingers, action: action, date: .now)
            totalTaps += 1
        }
    }

    /// Taps starting this soon after a physical button press or release are treated as part of it.
    private static let physicalClickWindow: TimeInterval = 0.3

    private func monitorPhysicalClicks() {
        // Both presses and releases count, so a slow physical click is covered from start to end.
        let buttons: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp]
        NSEvent.addGlobalMonitorForEvents(matching: buttons) { [weak self] event in
            self?.recordPhysicalClick(event)
        }
        NSEvent.addLocalMonitorForEvents(matching: buttons) { [weak self] event in
            self?.recordPhysicalClick(event)
            return event
        }
    }

    private func recordPhysicalClick(_ event: NSEvent) {
        guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != ClickPoster.eventMarker else {
            // Seeing our own event here proves the system delivered the synthetic click.
            log.notice("synthetic click delivered (type \(event.type.rawValue, privacy: .public))")
            return
        }
        log.notice("physical button event type \(event.type.rawValue, privacy: .public)")
        lastPhysicalClick = max(lastPhysicalClick, ProcessInfo.processInfo.systemUptime)
    }

    // MARK: Helpers

    private func pushConfiguration() {
        TouchEngine.shared.update(.init(maxTapDuration: maxTapDuration, maxMovement: Float(movementTolerance)))
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }

    private static func action(_ defaults: UserDefaults, _ key: String, fallback: GestureAction) -> GestureAction {
        defaults.string(forKey: key).flatMap(GestureAction.init(rawValue:)) ?? fallback
    }
}
