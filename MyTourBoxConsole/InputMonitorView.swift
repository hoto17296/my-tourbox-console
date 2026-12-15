import SwiftUI

/// Shows raw TourBox inputs, for checking codes.
struct InputMonitorView: View {
    let tourBox: TourBox

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Circle()
                    .fill(tourBox.isReady ? .green : .orange)
                    .frame(width: 8, height: 8)
                Text(tourBox.status)
                Spacer()
                Button("Clear") { tourBox.clearEvents() }
                    .disabled(tourBox.events.isEmpty)
            }
            .padding()

            VStack(spacing: 4) {
                Text(tourBox.events.first?.hex ?? "—")
                    .font(.system(size: 56, weight: .semibold, design: .monospaced))
                Text(tourBox.events.first?.name ?? String(localized: "Press a button"))
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom)

            Divider()

            List(tourBox.events) { event in
                HStack {
                    Text(event.hex).monospaced()
                    Text(event.name)
                    Spacer()
                    Text(event.date, format: .dateTime.hour().minute().second().secondFraction(.fractional(3)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(minWidth: 360, minHeight: 360)
    }
}
