import Foundation
import Observation

/// State of the deck: the connection, the slider values and the focused slider.
@Observable
final class Lightroom {
    enum Status { case idle, connecting, connected }

    private(set) var status = Status.idle
    private(set) var error: String?
    /// nil until the first poll. A missing key means that no photo is open.
    private(set) var values: [String: Double]?
    var focused = Param.all[0].id

    @ObservationIgnored private var client: LightroomClient?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private let syncs = Dictionary(uniqueKeysWithValues: Param.all.map { ($0.id, ParamSync($0)) })

    init(previewValues: [String: Double]? = nil) {
        guard let previewValues else { return }
        values = previewValues
        status = .connected
    }

    func connect(_ client: LightroomClient = LightroomClient()) async {
        guard status == .idle else { return }
        status = .connecting
        error = nil
        self.client = client
        client.onClose = { [weak self] in self?.reset() }
        do {
            try await client.connect()
            status = .connected
            // Without this, App Nap slows the app down while Lightroom is in front.
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Controlling Lightroom")
            Task { await poll(client) }
        } catch is CancellationError {
            // The user canceled; disconnect() has already cleaned up.
        } catch {
            client.close()
            self.error = String(localized: "Could not connect to Lightroom: \(error.localizedDescription)")
        }
    }

    func disconnect() { client?.close() }

    // MARK: Operations on sliders

    func setValue(_ param: Param, _ value: Double) {
        guard let client, let sync = syncs[param.id], sync.shown != nil else { return }
        let value = param.quantize(value)
        sync.shown = value
        sync.target = value
        values?[param.id] = value
        Task {
            do {
                try await sync.run(client)
            } catch {
                // Errors after a disconnect are expected.
                if self.client === client { self.error = error.localizedDescription }
            }
        }
    }

    func nudge(_ param: Param, steps: Int) {
        guard let shown = syncs[param.id]?.shown else { return }
        setValue(param, shown + Double(steps) * param.step)
    }

    func reset(_ param: Param) {
        if let value = param.defaultValue { setValue(param, value) }
    }

    func setDragging(_ param: Param, _ isDragging: Bool) { syncs[param.id]?.isDragging = isDragging }

    // MARK: Operations on the focused slider

    private var focusedParam: Param { Param.all.first { $0.id == focused }! }

    func nudgeFocused(steps: Int) { nudge(focusedParam, steps: steps) }
    func resetFocused() { reset(focusedParam) }

    func moveFocus(_ direction: Direction) {
        let columns = Param.columns.map { $0.map(\.id) }
        if let next = direction.move(from: focused, in: columns) { focused = next }
    }

    // MARK: Private

    /// Lightroom does not push changes, so polling is the only way to follow them.
    private func poll(_ client: LightroomClient) async {
        while self.client === client {
            for param in Param.all {
                let sync = syncs[param.id]!
                let revision = sync.revision
                guard !sync.isBusy else { continue }
                do {
                    let value = try await client.getValue(param.id)
                    // Drop the reading if the slider was moved in the meantime.
                    if !sync.isBusy, sync.revision == revision { sync.shown = value }
                } catch {
                    continue  // keep the last value; a lost connection ends the loop
                }
            }
            guard self.client === client else { return }
            let latest = syncs.compactMapValues(\.shown)
            if values != latest { values = latest }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func reset() {
        client = nil
        status = .idle
        values = nil
        for sync in syncs.values { sync.shown = nil }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}
