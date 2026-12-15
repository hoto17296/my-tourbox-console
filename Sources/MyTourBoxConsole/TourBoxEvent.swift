import Foundation

/// One input from the device. TourBox sends a single byte per input.
struct TourBoxEvent: Identifiable {
    let id = UUID()
    let date = Date()
    let code: UInt8

    var hex: String { String(format: "0x%02X", code) }

    var name: String {
        if let rotation = Self.rotations[code] { return rotation }
        // For buttons, the top bit tells release from press.
        guard let button = Self.buttons[code & 0x7F] else { return "Unknown" }
        return "\(button) \(code & 0x80 == 0 ? "press" : "release")"
    }

    private static let buttons: [UInt8: String] = [
        0x00: "Tall", 0x01: "Side", 0x02: "Top", 0x03: "Short", 0x0A: "Scroll",
        0x10: "Up", 0x11: "Down", 0x12: "Left", 0x13: "Right",
        0x22: "C1", 0x23: "C2", 0x2A: "Tour", 0x37: "Knob", 0x38: "Dial",
    ]

    private static let rotations: [UInt8: String] = [
        0x49: "Scroll up", 0x09: "Scroll down",
        0x44: "Knob cw", 0x04: "Knob ccw",
        0x4F: "Dial cw", 0x0F: "Dial ccw",
    ]
}
