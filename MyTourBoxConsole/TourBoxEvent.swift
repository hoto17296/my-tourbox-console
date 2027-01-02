import Foundation

/// The TourBox controls. Raw values are the key names in settings.json.
enum TourBoxInput: String, CaseIterable {
    case up = "up.click", down = "down.click", left = "left.click", right = "right.click"
    case scrollUp = "scroll.up", scrollDown = "scroll.down", scrollClick = "scroll.click"
    case knobRight = "knob.right", knobLeft = "knob.left", knobClick = "knob.click"
    case dialRight = "dial.right", dialLeft = "dial.left", dialClick = "dial.click"
    case tall = "tall.click", short = "short.click", top = "top.click", side = "side.click"
    case c1 = "c1.click", c2 = "c2.click", tour = "tour.click"

    var code: UInt8 {
        switch self {
        case .up: 0x10
        case .down: 0x11
        case .left: 0x12
        case .right: 0x13
        case .scrollUp: 0x49
        case .scrollDown: 0x09
        case .scrollClick: 0x0A
        case .knobRight: 0x44
        case .knobLeft: 0x04
        case .knobClick: 0x37
        case .dialRight: 0x4F
        case .dialLeft: 0x0F
        case .dialClick: 0x38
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

/// The parts of TourBox that can be operated. Raw values are the first part of the input names,
/// and the IDs in TourBoxElite.svg.
enum TourBoxControl: String, CaseIterable {
    case side, scroll, top, c1, c2, tour, knob, dial, up, down, left, right, tall, short

    var inputs: [TourBoxInput] { TourBoxInput.allCases.filter { $0.rawValue.hasPrefix(rawValue + ".") } }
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
