import SwiftUI

@main
struct MyTourBoxConsoleApp: App {
    @State private var tourBox: TourBox
    @State private var lightroom: Lightroom
    private let settingsError: String?

    init() {
        let tourBox = TourBox()
        let lightroom = Lightroom()
        // Unit tests run inside the app; keep them away from the device and the user's settings.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            let (settings, error) = Self.loadSettings()
            settingsError = error
            tourBox.onInput = { event in
                if let action = settings.action(for: event, in: lightroom.mode) { lightroom.perform(action) }
            }
            tourBox.start()
        } else {
            settingsError = nil
        }
        _tourBox = State(initialValue: tourBox)
        _lightroom = State(initialValue: lightroom)
    }

    private static func loadSettings() -> (Settings, error: String?) {
        let url = Settings.fileURL()
        do {
            return (try Settings.load(from: url), nil)
        } catch {
            let path = (url.path as NSString).abbreviatingWithTildeInPath
            let detail = (error as? DecodingError)?.detail ?? error.localizedDescription
            let message = String(localized: "Using the default key bindings because \(path) could not be loaded. \(detail)")
            return (.default, message)
        }
    }

    var body: some Scene {
        Window("My TourBox Console", id: "main") {
            ContentView(tourBox: tourBox, lightroom: lightroom, settingsError: settingsError)
        }
        .defaultSize(width: 1148, height: 540)
        .commands { FullScreenCommands() }

        Window("TourBox Input Monitor", id: "monitor") {
            InputMonitorView(tourBox: tourBox)
        }
        .defaultSize(width: 420, height: 520)
        .defaultLaunchBehavior(.suppressed)
    }
}

struct ContentView: View {
    let tourBox: TourBox
    let lightroom: Lightroom
    let settingsError: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            ForEach([settingsError, lightroom.error].compactMap(\.self), id: \.self) { error in
                Text(error).foregroundStyle(.red).padding([.top, .horizontal])
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 480, minHeight: 320)
        .background(Color.deckBackground)
        .foregroundStyle(Color.deckText)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            Circle()
                .fill(tourBox.isReady ? .green : .orange)
                .frame(width: 8, height: 8)
            Text(tourBox.status).lineLimit(1)
            Spacer()
            switch lightroom.status {
            case .idle:
                Button("Connect to Lightroom") { Task { await lightroom.connect() } }
                    .buttonStyle(.borderedProminent)
                    .tint(.deckAccent)
            case .connecting:
                Text("Click “Pair” in Lightroom…").foregroundStyle(Color.deckTextMuted)
                Button("Cancel") { lightroom.disconnect() }
            case .connected:
                Button("Disconnect") { lightroom.disconnect() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.deckSurface)
    }

    @ViewBuilder private var content: some View {
        if lightroom.status != .connected {
            intro
        } else if let values = lightroom.values {
            if values.isEmpty {
                VStack(spacing: 10) {
                    Label("Grid mode", systemImage: "square.grid.3x3").font(.title2).foregroundStyle(.white)
                    Text("Select a photo in Lightroom, then switch to edit mode.")
                        .foregroundStyle(Color.deckTextMuted)
                }
            } else {
                ParamGrid(lightroom: lightroom)
            }
        } else {
            ProgressView()
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Getting started").font(.title2).foregroundStyle(.white)
            Text("1. In Lightroom, turn on “Enable external controllers” under Preferences > Interface")
            Text("2. Click “Connect to Lightroom” at the top right, then click “Pair” in the dialog shown by Lightroom")
            Text("3. In Lightroom, select a photo and switch to Detail view")
            Text("This is an unofficial tool. It is not affiliated with Adobe Inc. or TourBox.")
                .font(.callout)
                .foregroundStyle(Color.deckTextMuted)
                .padding(.top, 10)
        }
        .padding(24)
    }
}
