import SwiftUI

/// Shows TourBox Elite, and what the control under the mouse pointer does.
struct BindingsView: View {
    let settings: Settings
    /// Stays after the pointer leaves the control.
    @State var control: TourBoxControl?

    private let drawing = TourBoxDrawing.elite

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 16) {
                picture.frame(maxWidth: .infinity, maxHeight: .infinity)
                Text("The bindings are set in \(Settings.displayPath(of: Settings.fileURL()))")
                    .font(.callout)
                    .foregroundStyle(Color.deckTextMuted)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            ScrollView { details.padding(20).frame(maxWidth: .infinity, alignment: .leading) }
                .frame(width: 300)
                .background(Color.deckSidebar, ignoresSafeAreaEdges: [])
        }
        .frame(minWidth: 640, minHeight: 360)
        .background(Color.deckBackground, ignoresSafeAreaEdges: [])
        .background(Color.deckSurface)  // colors the title bar
        .foregroundStyle(Color.deckText)
        .preferredColorScheme(.dark)
    }

    private var picture: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / drawing.viewBox.width
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -drawing.viewBox.minX, y: -drawing.viewBox.minY)
                for item in drawing.items {
                    let isSelected = item.isShape && item.control == control
                    if let fill = isSelected ? .deckAccentDark : item.fill { context.fill(item.path, with: .color(fill)) }
                    if let stroke = item.stroke {
                        let style = StrokeStyle(lineWidth: item.lineWidth, lineCap: .round, lineJoin: .round)
                        context.stroke(item.path, with: .color(stroke), style: style)
                    }
                }
            }
            .onContinuousHover { phase in
                guard case .active(let location) = phase else { return }
                let point = CGPoint(
                    x: location.x / scale + drawing.viewBox.minX, y: location.y / scale + drawing.viewBox.minY)
                if let hovered = drawing.control(at: point), hovered != control { control = hovered }
            }
        }
        .aspectRatio(drawing.viewBox.size, contentMode: .fit)
        .accessibilityLabel("TourBox Elite")
    }

    @ViewBuilder private var details: some View {
        if let control {
            VStack(alignment: .leading, spacing: 12) {
                Text(control.title).font(.title2).foregroundStyle(.white)
                ForEach(control.inputs, id: \.self) { input in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(input.gesture).font(.headline).foregroundStyle(.white)
                            Spacer()
                            Text(input.rawValue).font(.caption.monospaced()).foregroundStyle(Color.deckTextMuted)
                        }
                        row("Edit mode", settings.action(for: input, in: .edit))
                        row("Grid mode", settings.action(for: input, in: .grid))
                    }
                    .padding(12)
                    .background(Color.deckSurface, in: .rect(cornerRadius: 8))
                }
            }
        } else {
            Text("Move the pointer over a button to see what it does.").foregroundStyle(Color.deckTextMuted)
        }
    }

    private func row(_ mode: LocalizedStringKey, _ action: Action?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(mode).font(.caption).foregroundStyle(Color.deckTextMuted)
            if let action {
                Text(action.title).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("None").foregroundStyle(Color.deckTextMuted)
            }
        }
    }
}

extension TourBoxControl {
    /// The names that TourBox uses for its controls.
    var title: LocalizedStringResource {
        switch self {
        case .side: "Side"
        case .scroll: "Scroll"
        case .top: "Top"
        case .c1: "C1"
        case .c2: "C2"
        case .tour: "Tour"
        case .knob: "Knob"
        case .dial: "Dial"
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .tall: "Tall"
        case .short: "Short"
        }
    }
}

extension TourBoxInput {
    var gesture: LocalizedStringResource {
        switch self {
        case .scrollUp: "Scroll up"
        case .scrollDown: "Scroll down"
        case .knobRight, .dialRight: "Turn right"
        case .knobLeft, .dialLeft: "Turn left"
        default: "Click"
        }
    }
}

extension Action {
    var title: LocalizedStringResource {
        switch self {
        case .focusUp: "Select the slider above"
        case .focusDown: "Select the slider below"
        case .focusLeft: "Select the slider on the left"
        case .focusRight: "Select the slider on the right"
        case .resetValue: "Reset the value"
        case .changeValue(let steps): "Change the value by \(steps.formatted(.number.sign(strategy: .always())))"
        case .toggleMode: "Switch between edit mode and grid mode"
        case .showGrid: "Switch to grid mode"
        case .showEdit: "Switch to edit mode"
        case .nextPhoto: "Select the next photo"
        case .previousPhoto: "Select the previous photo"
        case .photoUp: "Select the photo above"
        case .photoDown: "Select the photo below"
        case .toggleReject: "Set or remove the reject flag"
        case .toggleFilmstrip: "Show or hide the filmstrip"
        case .toggleOriginal: "Show or hide the original photo"
        }
    }
}

#Preview(traits: .fixedLayout(width: 900, height: 520)) {
    BindingsView(settings: .default, control: .knob)
}

#Preview("Nothing selected", traits: .fixedLayout(width: 900, height: 520)) {
    BindingsView(settings: .default)
}
