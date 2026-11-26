import SwiftUI

@main struct MyApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var controller: MouseController

    init() {
        // Only one copy may run: two copies would both turn each tap into a click.
        if let bundleID = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains(where: { $0 != NSRunningApplication.current }) {
            exit(0)
        }
        _controller = State(initialValue: MouseController())
    }

    var body: some Scene {
        Window("TouchPilot", id: MainWindow.id) {
            ContentView(controller: controller)
                .modifier(MainWindow())
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 760, height: 900)

        MenuBarExtra("TouchPilot", systemImage: controller.isEnabled ? "magicmouse.fill" : "magicmouse") {
            MenuBarPanel(controller: controller)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Shows a Dock icon while the main window is open, and hides it again when it closes.
struct MainWindow: ViewModifier {
    static let id = "main"

    /// SwiftUI derives the window identifier from the scene id (for example "main-AppWindow-1").
    static var window: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(id) == true }
            ?? NSApp.windows.first { $0.canBecomeMain }
    }

    func body(content: Content) -> some View {
        content
            .onAppear {
                NSApp.setActivationPolicy(.regular)
                // The policy change only takes effect on the next run loop pass; activating and
                // making the window key before that leaves it inactive and ignoring clicks.
                DispatchQueue.main.async {
                    NSApp.activate()
                    Self.window?.makeKeyAndOrderFront(nil)
                }
            }
            .onDisappear {
                NSApp.setActivationPolicy(.accessory)
            }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var launchedAsLoginItem = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAsLoginItem = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // When started at login, stay quietly in the menu bar instead of opening the window.
        guard launchedAsLoginItem else { return }
        DispatchQueue.main.async {
            MainWindow.window?.close()
            NSApp.setActivationPolicy(.accessory)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
