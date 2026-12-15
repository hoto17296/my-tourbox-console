import SwiftUI

struct ParamGrid: View {
    let lightroom: Lightroom

    @State private var wheel = WheelInput()
    @FocusState private var hasKeyboard: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(Param.columns.indices, id: \.self) { column in
                        VStack(spacing: 12) {
                            ForEach(Param.columns[column], content: slider)
                        }
                    }
                }
                .frame(maxWidth: 1100)
                .padding(EdgeInsets(top: 20, leading: 24, bottom: 20, trailing: 24))
                .frame(maxWidth: .infinity)
            }
            .onChange(of: lightroom.focused) { _, focused in
                // Scrolling under the pointer would move the focus again.
                if wheel.hovered?.id != focused { proxy.scrollTo(focused) }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($hasKeyboard)
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear {
            hasKeyboard = true
            wheel.start { param, steps in
                lightroom.focused = param.id
                lightroom.nudge(param, steps: steps)
            }
        }
        .onDisappear { wheel.stop() }
    }

    private func slider(_ param: Param) -> some View {
        ParamSlider(
            param: param,
            value: lightroom.values?[param.id],
            isFocused: lightroom.focused == param.id,
            onChange: { lightroom.setValue(param, $0) },
            onReset: { lightroom.reset(param) },
            onDragging: { lightroom.setDragging(param, $0) }
        )
        .id(param.id)
        .onHover { isInside in
            if isInside {
                wheel.hovered = param
                lightroom.focused = param.id
            } else if wheel.hovered?.id == param.id {
                wheel.hovered = nil
            }
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .upArrow: lightroom.moveFocus(.up)
        case .downArrow: lightroom.moveFocus(.down)
        case .leftArrow: lightroom.moveFocus(.left)
        case .rightArrow: lightroom.moveFocus(.right)
        case .escape: lightroom.resetFocused()
        default:
            switch press.characters {
            case "+", "=": lightroom.nudgeFocused(steps: 1)
            case "-", "_": lightroom.nudgeFocused(steps: -1)
            default: return .ignored
            }
        }
        return .handled
    }
}

/// Turns wheel events over a slider into steps. SwiftUI has no wheel modifier.
final class WheelInput {
    var hovered: Param? { didSet { if hovered?.id != oldValue?.id { distance = 0 } } }

    /// Trackpads send many small deltas, so they are added up to this many points per step.
    private static let pointsPerStep = 40.0
    private var distance = 0.0
    private var monitor: Any?

    func start(_ onSteps: @escaping (Param, Int) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let hovered else { return event }
            let steps = steps(event)
            if steps != 0 { onSteps(hovered, steps) }
            return nil  // do not scroll the window
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        hovered = nil
    }

    /// Wheel down increases the value, as in Lightroom Deck.
    private func steps(_ event: NSEvent) -> Int {
        guard event.momentumPhase.isEmpty else { return 0 }
        let delta = -event.scrollingDeltaY
        guard event.hasPreciseScrollingDeltas else {
            return delta == 0 ? 0 : Int(delta.sign == .minus ? min(-1, delta.rounded()) : max(1, delta.rounded()))
        }
        distance += delta
        let steps = (distance / Self.pointsPerStep).rounded(.towardZero)
        distance -= steps * Self.pointsPerStep
        return Int(steps)
    }
}

#Preview(traits: .fixedLayout(width: 1148, height: 480)) {
    let zeros = Dictionary(uniqueKeysWithValues: Param.all.map { ($0.id, 0.0) })
    let values: [String: Double] = ["Temperature": 35, "Tint": 60, "Vibrance": 25, "Dehaze": 80]
    ParamGrid(lightroom: Lightroom(previewValues: zeros.merging(values) { $1 }))
        .background(Color.deckBackground)
        .preferredColorScheme(.dark)
}
