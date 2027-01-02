import AppKit
import ApplicationServices

/// Does what the API of Lightroom cannot do, with arrow keys and menu items.
final class LightroomKeys {
    enum Arrow: CGKeyCode { case down = 125, up = 126 }

    /// Items of the View menu, found by their shortcuts because the titles depend on the language.
    enum MenuItem: String { case filmstrip = "/", original = "\\" }

    struct NotAllowed: LocalizedError {
        var errorDescription: String? {
            String(localized: "To use this action, allow this app in System Settings > Privacy & Security > Accessibility.")
        }
    }

    /// Adobe Lightroom (not Classic) from the App Store and from Creative Cloud.
    private static let bundleIDs = ["com.adobe.mas.lightroomCC", "com.adobe.lightroomCC"]
    private var hasAsked = false

    /// Moves the selection up or down in the grid. Brings Lightroom to the front.
    func press(_ arrow: Arrow) async throws {
        let pid = try lightroom()
        try await focus(pid)
        for isDown in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: arrow.rawValue, keyDown: isDown)?.postToPid(pid)
        }
    }

    /// Chooses a menu item. Unlike a key, this works with any keyboard layout and while Lightroom is in the background.
    func choose(_ item: MenuItem) throws {
        let app = AXUIElementCreateApplication(try lightroom())
        AXUIElementSetMessagingTimeout(app, 0.5)
        let noCommandKey = 8  // kAXMenuItemModifierNoCommand
        let menus = element(app, kAXMenuBarAttribute).map(children)?.flatMap(children) ?? []
        let found = menus.lazy.flatMap(children).first {
            self.value($0, kAXMenuItemCmdCharAttribute) as? String == item.rawValue
                && self.value($0, kAXMenuItemCmdModifiersAttribute) as? Int == noCommandKey
        }
        guard let found, AXUIElementPerformAction(found, kAXPressAction as CFString) == .success else {
            throw LightroomError("Could not use the menu of Lightroom")
        }
    }

    /// Checks the permission and finds the process of Lightroom.
    private func lightroom() throws -> pid_t {
        // macOS shows its dialog only for the first press; after that the message in the window is enough.
        let options = ["AXTrustedCheckOptionPrompt": !hasAsked] as CFDictionary
        hasAsked = true
        guard AXIsProcessTrustedWithOptions(options) else { throw NotAllowed() }

        let apps = Self.bundleIDs.flatMap(NSRunningApplication.runningApplications(withBundleIdentifier:))
        guard let app = apps.first else {
            throw LightroomError("Lightroom is not running")
        }
        return app.processIdentifier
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

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = value(parent, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
