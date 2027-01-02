import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    static let deckBackground = Color(hex: 0x1C1C1C)
    static let deckSidebar = Color(hex: 0x232323)
    static let deckSurface = Color(hex: 0x2D2D2D)
    static let deckSurfaceFocused = Color(hex: 0x3A3A3A)
    static let deckText = Color(hex: 0xD0D0D0)
    static let deckTextMuted = Color(hex: 0xA0A0A0)
    static let deckThumb = Color(hex: 0xE8E8E8)
    static let deckAccent = Color(hex: 0x378EF0)
    static let deckAccentDark = Color(hex: 0x2B5A8C)
}
