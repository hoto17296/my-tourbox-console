import SwiftUI

struct ParamSlider: View {
    let param: Param
    /// nil disables the slider.
    let value: Double?
    let isFocused: Bool
    let onChange: (Double) -> Void
    let onReset: () -> Void
    let onDragging: (Bool) -> Void

    private static let thumbSize = 20.0

    private struct Drag {
        /// Distance from the pointer to the thumb's center, kept while dragging.
        let offset: Double
        let grabbedThumb: Bool
    }
    @GestureState private var drag: Drag?

    var body: some View {
        let surface = isFocused ? Color.deckSurfaceFocused : .deckSurface
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(param.label)
                    .font(.system(size: 16))
                    .foregroundStyle(isFocused ? .white : .deckText)
                Spacer()
                Text(value.map(param.format) ?? "—")
                    .font(.system(size: 14.5))
                    .monospacedDigit()
                    .foregroundStyle(Color.deckTextMuted)
            }
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(gradient: param.track, startPoint: .leading, endPoint: .trailing))
                        .frame(height: 3)
                    Circle()
                        .fill(surface)
                        .strokeBorder(isFocused ? Color.deckAccent : .deckThumb, lineWidth: 3)
                        .frame(width: Self.thumbSize, height: Self.thumbSize)
                        .offset(x: thumbCenter(width) - Self.thumbSize / 2)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(dragGesture(width))
                .simultaneousGesture(TapGesture(count: 2).onEnded(onReset))
            }
            .frame(height: Self.thumbSize)
        }
        .padding(EdgeInsets(top: 11, leading: 14.5, bottom: 9.5, trailing: 14.5))
        .background(surface)
        .overlay(alignment: .leading) {
            if isFocused { Color.deckAccent.frame(width: 3) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .opacity(value == nil ? 0.4 : 1)
        .disabled(value == nil)
        .onChange(of: drag != nil) { _, isDragging in onDragging(isDragging) }
        .accessibilityElement()
        .accessibilityLabel(param.label)
        .accessibilityValue(value.map(param.format) ?? "")
        .accessibilityAdjustableAction { direction in
            guard let value else { return }
            onChange(value + (direction == .increment ? param.step : -param.step))
        }
    }

    private func thumbCenter(_ width: Double) -> Double {
        let (low, high) = (param.range.lowerBound, param.range.upperBound)
        let fraction = ((value ?? (low + high) / 2) - low) / (high - low)
        return Self.thumbSize / 2 + fraction * (width - Self.thumbSize)
    }

    private func dragGesture(_ width: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($drag) { gesture, state, _ in
                if state == nil { state = startDrag(at: gesture.startLocation.x, width) }
            }
            .onChanged { gesture in
                let drag = drag ?? startDrag(at: gesture.startLocation.x, width)
                // Only pressing the thumb must not change the value.
                if drag.grabbedThumb, gesture.translation == .zero { return }
                let fraction = (gesture.location.x + drag.offset - Self.thumbSize / 2) / (width - Self.thumbSize)
                let range = param.range
                onChange(range.lowerBound + min(1, max(0, fraction)) * (range.upperBound - range.lowerBound))
            }
    }

    private func startDrag(at x: Double, _ width: Double) -> Drag {
        let distance = thumbCenter(width) - x
        let grabbed = abs(distance) <= Self.thumbSize / 2
        return Drag(offset: grabbed ? distance : 0, grabbedThumb: grabbed)
    }
}
