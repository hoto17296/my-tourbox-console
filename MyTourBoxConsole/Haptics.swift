import Foundation

/// How strongly TourBox vibrates when each of these controls is turned.
struct Haptics: Equatable {
    /// Raw values are the names in settings.json.
    enum Control: String, CaseIterable { case knob, scroll, dial }
    enum Strength: String, CaseIterable { case off, weak, strong }

    private var strengths: [Control: Strength] = [:]

    subscript(control: Control) -> Strength {
        get { strengths[control] ?? .off }
        set { strengths[control] = newValue }
    }

    static func == (a: Haptics, b: Haptics) -> Bool { Control.allCases.allSatisfy { a[$0] == b[$0] } }

    /// The packets that set up the device. It sends no input until it has received them.
    ///
    /// The message has one byte for each way of turning a control, alone or with a button held.
    /// The upper bits are the strength. The lower two are the distance between the steps, which also changes
    /// how many inputs are sent per turn, so it stays 0 (the finest).
    /// The layout is from AndyCappDev's tuxbox.
    var packets: [Data] {
        var message = Self.message
        for control in Control.allCases { message[control.offset] = self[control].byte }
        return stride(from: 0, to: message.count, by: 20).map { Data(message[$0..<min($0 + 20, message.count)]) }
    }

    private static let message: [UInt8] = [
        0xB5, 0x00, 0x5D, 0x04, 0x00, 0x05, 0x00, 0x06, 0x00, 0x07, 0x00, 0x08, 0x00, 0x09, 0x00, 0x0B, 0x00, 0x0C, 0x00, 0x0D,
        0x00, 0x0E, 0x00, 0x0F, 0x00, 0x26, 0x00, 0x27, 0x00, 0x28, 0x00, 0x29, 0x00, 0x3B, 0x00, 0x3C, 0x00, 0x3D, 0x00, 0x3E,
        0x00, 0x3F, 0x00, 0x40, 0x00, 0x41, 0x00, 0x42, 0x00, 0x43, 0x00, 0x44, 0x00, 0x45, 0x00, 0x46, 0x00, 0x47, 0x00, 0x48,
        0x00, 0x49, 0x00, 0x4A, 0x00, 0x4B, 0x00, 0x4C, 0x00, 0x4D, 0x00, 0x4E, 0x00, 0x4F, 0x00, 0x50, 0x00, 0x51, 0x00, 0x52,
        0x00, 0x53, 0x00, 0x54, 0x00, 0xA8, 0x00, 0xA9, 0x00, 0xAA, 0x00, 0xAB, 0x00, 0xFE,
    ]
}

private extension Haptics.Control {
    /// Where the message has the strength for turning the control with no button held.
    var offset: Int {
        switch self {
        case .knob: 4
        case .scroll: 14
        case .dial: 24
        }
    }
}

private extension Haptics.Strength {
    var byte: UInt8 {
        switch self {
        case .off: 0x00
        case .weak: 0x04
        case .strong: 0x08
        }
    }
}
