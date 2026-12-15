/// What each TourBox input does. See TourBoxEvent for the codes.
extension Lightroom {
    func handle(_ event: TourBoxEvent) {
        switch event.code {
        case 0x10, 0x49: moveFocus(.up)  // Up, Scroll up
        case 0x11, 0x09: moveFocus(.down)  // Down, Scroll down
        case 0x12: moveFocus(.left)
        case 0x13: moveFocus(.right)
        case 0x44: nudgeFocused(steps: 1)  // Knob: fine
        case 0x04: nudgeFocused(steps: -1)
        case 0x4F: nudgeFocused(steps: 5)  // Dial: coarse
        case 0x0F: nudgeFocused(steps: -5)
        case 0x2A: resetFocused()  // Tour
        default: break
        }
    }
}
