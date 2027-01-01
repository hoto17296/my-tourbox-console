import SwiftUI

/// Shows the state of the connections. In compact form only the icons are left.
struct Sidebar: View {
    let tourBox: TourBox
    let lightroom: Lightroom
    @Binding var isCompact: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: isCompact ? 4 : 10) {
                SidebarItem(
                    title: "TourBox Elite", icon: "dial.medium", color: tourBox.isReady ? .green : .orange,
                    status: tourBox.isReady ? String(localized: "Connected") : tourBox.status, isCompact: $isCompact)
                SidebarItem(
                    title: "Lightroom", icon: "photo", color: lightroomColor, status: lightroomStatus,
                    isCompact: $isCompact
                ) {
                    lightroomButton.controlSize(.small)
                }
            }
            .padding(isCompact ? 8 : 12)
        }
        .frame(width: isCompact ? 56 : 220)
        .background(Color.deckSidebar, ignoresSafeAreaEdges: [])  // not behind the title bar
    }

    private var lightroomColor: Color {
        switch lightroom.status {
        case .idle: .gray
        case .connecting: .orange
        case .connected: .green
        }
    }

    private var lightroomStatus: String {
        switch lightroom.status {
        case .idle: String(localized: "Not connected")
        case .connecting: String(localized: "Click “Pair” in Lightroom…")
        case .connected: String(localized: "Connected")
        }
    }

    @ViewBuilder private var lightroomButton: some View {
        switch lightroom.status {
        case .idle:
            Button("Connect") { Task { await lightroom.connect() } }
                .buttonStyle(.borderedProminent)
                .tint(.deckAccent)
        case .connecting:
            Button("Cancel") { lightroom.disconnect() }
        case .connected:
            Button("Disconnect") { lightroom.disconnect() }
        }
    }
}

/// One block of the sidebar. In compact form it is a button that expands the sidebar.
struct SidebarItem<Actions: View>: View {
    let title: String
    let icon: String
    let color: Color
    let status: String
    @Binding var isCompact: Bool
    @ViewBuilder var actions: Actions

    var body: some View {
        if isCompact {
            Button { isCompact = false } label: {
                Image(systemName: icon)
                    .font(.title3)
                    .frame(width: 40, height: 40)
                    .overlay(alignment: .bottomTrailing) { dot.padding(6) }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("\(title): \(status)")
            .accessibilityLabel("\(title): \(status)")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: icon).font(.headline).foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    dot
                    Text(status).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                actions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.deckSurface, in: .rect(cornerRadius: 8))
        }
    }

    private var dot: some View { Circle().fill(color).frame(width: 8, height: 8) }
}

extension SidebarItem where Actions == EmptyView {
    init(title: String, icon: String, color: Color, status: String, isCompact: Binding<Bool>) {
        self.init(title: title, icon: icon, color: color, status: status, isCompact: isCompact) { EmptyView() }
    }
}

#Preview(traits: .fixedLayout(width: 700, height: 320)) {
    let connected = Lightroom(previewValues: [:])
    HStack(alignment: .top, spacing: 24) {
        Sidebar(tourBox: TourBox(), lightroom: Lightroom(), isCompact: .constant(false))
        Sidebar(tourBox: TourBox(), lightroom: connected, isCompact: .constant(false))
        Sidebar(tourBox: TourBox(), lightroom: connected, isCompact: .constant(true))
    }
    .background(Color.deckBackground)
    .foregroundStyle(Color.deckText)
    .preferredColorScheme(.dark)
}
