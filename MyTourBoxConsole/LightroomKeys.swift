import AppKit
import ApplicationServices

/// Sends arrow keys to Lightroom, whose API cannot move the selection up or down in the grid.
final class LightroomKeys {
    enum Arrow: CGKeyCode { case down = 125, up = 126 }

    struct NotAllowed: LocalizedError {
        var errorDescription: String? {
            String(localized: "To move up and down in the grid, allow this app in System Settings > Privacy & Security > Accessibility.")
        }
    }

    /// Adobe Lightroom (not Classic) from the App Store and from Creative Cloud.
    private static let bundleIDs = ["com.adobe.mas.lightroomCC", "com.adobe.lightroomCC"]
    private var hasAsked = false

    func press(_ arrow: Arrow) async throws {
        // macOS shows its dialog only for the first press; after that the message in the window is enough.
        let options = ["AXTrustedCheckOptionPrompt": !hasAsked] as CFDictionary
        hasAsked = true
        guard AXIsProcessTrustedWithOptions(options) else { throw NotAllowed() }

        let apps = Self.bundleIDs.flatMap(NSRunningApplication.runningApplications(withBundleIdentifier:))
        guard let app = apps.first else {
            throw LightroomError("Lightroom is not running")
        }
        try await focus(app.processIdentifier)
        for isDown in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: arrow.rawValue, keyDown: isDown)?.postToPid(app.processIdentifier)
        }
    }

    /// Lightroom ignores arrow keys unless one of its windows has the focus.
    private func focus(_ pid: pid_t) async throws {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        if hasFocus(app) { return }
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        // After pairing, Lightroom can be in front without any focused window.
        if let window = element(app, kAXMainWindowAttribute) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }
        for _ in 0..<50 {
            if hasFocus(app) { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw LightroomError("Could not switch to Lightroom")
    }

    private func hasFocus(_ app: AXUIElement) -> Bool {
        value(app, kAXFrontmostAttribute) as? Bool == true && element(app, kAXFocusedWindowAttribute) != nil
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = value(parent, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
