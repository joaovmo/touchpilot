import AppKit
import CoreGraphics

/// Action performed when a tap gesture is recognized.
enum GestureAction: String, CaseIterable, Identifiable {
    case none
    case leftClick
    case rightClick
    case middleClick
    case doubleClick
    case back
    case forward
    case missionControl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Nenhuma"
        case .leftClick: "Clique esquerdo"
        case .rightClick: "Clique direito"
        case .middleClick: "Clique do meio"
        case .doubleClick: "Clique duplo"
        case .back: "Voltar"
        case .forward: "Avançar"
        case .missionControl: "Mission Control"
        }
    }

    var systemImage: String {
        switch self {
        case .none: "nosign"
        case .leftClick: "cursorarrow.click"
        case .rightClick: "contextualmenu.and.cursorarrow"
        case .middleClick: "computermouse"
        case .doubleClick: "cursorarrow.click.2"
        case .back: "chevron.backward"
        case .forward: "chevron.forward"
        case .missionControl: "rectangle.3.group"
        }
    }
}

/// Posts synthetic mouse events at the current cursor position.
enum ClickPoster {
    /// Marks events posted by this app so the physical-click monitor can ignore them.
    static let eventMarker: Int64 = 0x4D4D_4354

    private static var lastLeftClick: (time: TimeInterval, location: CGPoint, count: Int64)?

    static func perform(_ action: GestureAction) {
        switch action {
        case .none:
            break
        case .leftClick:
            leftClick()
        case .rightClick:
            click(down: .rightMouseDown, up: .rightMouseUp, button: .right)
        case .middleClick:
            click(down: .otherMouseDown, up: .otherMouseUp, button: .center)
        case .doubleClick:
            click(down: .leftMouseDown, up: .leftMouseUp, button: .left, clickState: 1)
            click(down: .leftMouseDown, up: .leftMouseUp, button: .left, clickState: 2)
        case .back:
            click(down: .otherMouseDown, up: .otherMouseUp, button: CGMouseButton(rawValue: 3) ?? .center)
        case .forward:
            click(down: .otherMouseDown, up: .otherMouseUp, button: CGMouseButton(rawValue: 4) ?? .center)
        case .missionControl:
            let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    /// Left click that turns consecutive taps into double/triple clicks, like a physical button.
    private static func leftClick() {
        let now = ProcessInfo.processInfo.systemUptime
        let location = currentLocation
        var count: Int64 = 1
        if let last = lastLeftClick,
           now - last.time <= NSEvent.doubleClickInterval,
           hypot(location.x - last.location.x, location.y - last.location.y) < 5 {
            count = last.count % 3 + 1
        }
        lastLeftClick = (now, location, count)
        click(down: .leftMouseDown, up: .leftMouseUp, button: .left, clickState: count)
    }

    private static var currentLocation: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private static func click(down: CGEventType, up: CGEventType, button: CGMouseButton, clickState: Int64 = 1) {
        let location = currentLocation
        for type in [down, up] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location, mouseButton: button) else { continue }
            event.setIntegerValueField(.mouseEventClickState, value: clickState)
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button.rawValue))
            event.setIntegerValueField(.eventSourceUserData, value: eventMarker)
            event.post(tap: .cghidEventTap)
        }
    }
}
