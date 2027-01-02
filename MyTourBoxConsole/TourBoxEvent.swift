import Foundation

/// The TourBox controls. Raw values are the key names in settings.json.
enum TourBoxInput: String, CaseIterable {
    case up = "dpad.up", down = "dpad.down", left = "dpad.left", right = "dpad.right"
    case scrollUp = "scroll.up", scrollDown = "scroll.down", scrollPress = "scroll.press"
    case knobRight = "knob.right", knobLeft = "knob.left", knobPress = "knob.press"
    case dialRight = "dial.right", dialLeft = "dial.left", dialPress = "dial.press"
    case tall, short, top, side
    case c1, c2, tour

    var code: UInt8 {
        switch self {
        case .up: 0x10
        case .down: 0x11
        case .left: 0x12
        case .right: 0x13
        case .scrollUp: 0x49
        case .scrollDown: 0x09
        case .scrollPress: 0x0A
        case .knobRight: 0x44
        case .knobLeft: 0x04
        case .knobPress: 0x37
        case .dialRight: 0x4F
        case .dialLeft: 0x0F
        case .dialPress: 0x38
        case .tall: 0x00
        case .short: 0x03
        case .top: 0x02
        case .side: 0x01
        case .c1: 0x22
        case .c2: 0x23
        case .tour: 0x2A
        }
    }
}

/// One input from the device. TourBox sends a single byte per input.
struct TourBoxEvent: Identifiable {
    let id = UUID()
    let date = Date()
    let code: UInt8

    /// nil for an unknown code.
    var input: TourBoxInput? { TourBoxInput.allCases.first { $0.code == code & 0x7F } }
    /// The top bit tells release from press.
    var isRelease: Bool { code & 0x80 != 0 }

    var hex: String { String(format: "0x%02X", code) }

    var name: String {
        guard let input else { return "Unknown" }
        return isRelease ? "\(input.rawValue) (release)" : input.rawValue
    }
}
