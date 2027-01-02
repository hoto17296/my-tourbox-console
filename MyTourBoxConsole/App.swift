import SwiftUI

@main
struct MyTourBoxConsoleApp: App {
    @State private var tourBox: TourBox
    @State private var lightroom: Lightroom
    private let settings: Settings
    private let settingsError: String?

    init() {
        let tourBox = TourBox()
        let lightroom = Lightroom()
        // Unit tests and previews run inside the app; keep them away from the device and the user's settings.
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] == nil, environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" {
            let (settings, error) = Self.loadSettings()
            self.settings = settings
            settingsError = error
            tourBox.onInput = { event in
                if let action = settings.action(for: event, in: lightroom.mode) { lightroom.perform(action) }
            }
            tourBox.haptics = settings.haptics(in: lightroom.mode)
            tourBox.start()
            Task {
                for await haptics in Observations({ settings.haptics(in: lightroom.mode) }) { tourBox.haptics = haptics }
            }
        } else {
            settings = .default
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
            let path = Settings.displayPath(of: url)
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

        Window("TourBox Bindings", id: "bindings") {
            BindingsView(settings: settings)
        }
        .defaultSize(width: 900, height: 540)
        .defaultLaunchBehavior(.suppressed)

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

    @AppStorage("isSidebarCompact") private var isSidebarCompact = false

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(tourBox: tourBox, lightroom: lightroom, isCompact: $isSidebarCompact.animation(.snappy(duration: 0.2)))
            VStack(spacing: 0) {
                ForEach([settingsError, lightroom.error].compactMap(\.self), id: \.self) { error in
                    Text(error).foregroundStyle(.red).padding([.top, .horizontal])
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 560, minHeight: 320)
        .clipped()  // keeps scrolled sliders out of the title bar
        .background(Color.deckBackground, ignoresSafeAreaEdges: [])
        // Colors the title bar. With toolbarBackground(_:for:) the window could not be dragged by it.
        .background(Color.deckSurface)
        .foregroundStyle(Color.deckText)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(isSidebarCompact ? "Expand Sidebar" : "Shrink Sidebar", systemImage: "sidebar.left") {
                    withAnimation(.snappy(duration: 0.2)) { isSidebarCompact.toggle() }
                }
                .keyboardShortcut("s", modifiers: [.control, .command])
            }
        }
        .preferredColorScheme(.dark)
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
            Text("2. Click “Connect” under Lightroom in the sidebar, then click “Pair” in the dialog shown by Lightroom")
            Text("3. In Lightroom, select a photo and switch to Detail view")
            Text("This is an unofficial tool. It is not affiliated with Adobe Inc. or TourBox.")
                .font(.callout)
                .foregroundStyle(Color.deckTextMuted)
                .padding(.top, 10)
        }
        .padding(24)
    }
}

#Preview(traits: .fixedLayout(width: 1148, height: 540)) {
    let values = Dictionary(uniqueKeysWithValues: Param.all.map { ($0.id, 0.0) })
    ContentView(tourBox: TourBox(), lightroom: Lightroom(previewValues: values), settingsError: nil)
}
