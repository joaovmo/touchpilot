# TouchPilot

Advanced gesture customization for Apple Magic Mouse.

TouchPilot is a lightweight native macOS app that adds trackpad-style tap gestures to the Magic Mouse.

## Features

| Feature | Description |
|---|---|
| Tap to click (1 finger) | A light tap performs a left click. Consecutive taps become double/triple clicks. |
| 2-finger tap | Right click |
| 3-finger tap | Middle click |
| Gesture customization | Assign any action to each tap: left, right, middle or double click, Back, Forward, or Mission Control. Tap duration and movement tolerance are adjustable. |
| Launch at login | Starts automatically with macOS |

| Live preview | See your fingers on the mouse surface in real time and the last recognized gesture |
| Statistics | Count of recognized taps |
| Pause | One switch to turn all gestures on or off |

The app has a main window built with Liquid Glass and a compact menu bar panel. Every feature can be toggled from either one.

## Requirements

- macOS 27 or later
- Apple Magic Mouse
- Xcode 27 or later (to build)

## Installation

1. Clone the repository and open `Mouse controller.xcodeproj` in Xcode.
2. Select the **Mouse controller** scheme and choose **Product → Archive**, or build with **Product → Build** using the Release configuration.
3. Copy **TouchPilot.app** to `/Applications` and open it.
4. When prompted, allow the app under **System Settings → Privacy & Security → Accessibility**. This permission is required to generate clicks.

Opening the app shows the main window. Closing it keeps the app running in the menu bar (look for the mouse icon). When started at login, it stays in the menu bar without opening the window.

## How it works

- Raw touch data is read from the system's private `MultitouchSupport` framework, loaded at runtime.
- A touch session that is short and barely moves is recognized as a tap. The number of fingers selects the action.
- Taps that happen during a physical button press are ignored, so a real click never produces an extra one.
- Clicks are posted as `CGEvent`s at the current cursor position.
- The app reattaches to the mouse after sleep or when it reconnects.
- Only one instance runs at a time.

## Notes

- Because it relies on a private framework and posts system events, the app cannot be sandboxed or distributed on the Mac App Store, and future macOS updates may break it.
- When rebuilding from Xcode, macOS may reset the Accessibility permission. If taps stop working, remove the app from the Accessibility list and add it again.

## Project structure

| File | Purpose |
|---|---|
| `Mouse controller/TouchEngine.swift` | MultitouchSupport bridge and tap detection |
| `Mouse controller/GestureAction.swift` | Gesture actions and synthetic click events |
| `Mouse controller/MouseController.swift` | Settings, permissions, and launch at login |
| `Mouse controller/ContentView.swift` | Main window |
| `Mouse controller/MenuBarPanel.swift` | Menu bar panel |
| `Mouse controller/GlassComponents.swift` | Reusable Liquid Glass components and the live touch view |
| `Mouse controller/MyApp.swift` | App entry point |

## Disclaimer

TouchPilot is an independent project and is not affiliated with, endorsed by, or sponsored by Apple Inc. Apple, Magic Mouse, and macOS are trademarks of Apple Inc.
