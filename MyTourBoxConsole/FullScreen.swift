import SwiftUI

/// Replaces the full screen menu item of macOS, whose shortcut is fn-F, with one that uses control-command-F.
struct FullScreenCommands: Commands {
    @State private var state = FullScreenState()

    init() {
        // Stops AppKit from adding its own item to the View menu.
        UserDefaults.standard.register(defaults: ["NSFullScreenMenuItemEverywhere": false])
    }

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(state.isFullScreen ? "Exit Full Screen" : "Enter Full Screen") {
                NSApp.sendAction(#selector(NSWindow.toggleFullScreen), to: nil, from: nil)
            }
            .keyboardShortcut("f", modifiers: [.control, .command])
        }
    }
}

/// Whether the window in front is in full screen.
@Observable
final class FullScreenState {
    private(set) var isFullScreen = false

    init() {
        let names = [
            NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
            NSWindow.didBecomeKeyNotification,
        ]
        // The app keeps this object until it quits, so the observers are never removed.
        for name in names {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isFullScreen = NSApp.keyWindow?.styleMask.contains(.fullScreen) ?? false
                }
            }
        }
    }
}
