import Foundation
import Observation

/// State of the deck: the connection, the slider values and the focused slider.
@Observable
final class Lightroom {
    enum Status { case idle, connecting, connected }
    /// Lightroom only gives slider values while a single photo is open.
    enum Mode { case grid, edit }

    private(set) var status = Status.idle
    private(set) var error: String?
    /// nil until the first poll. A missing key means that no photo is open.
    private(set) var values: [String: Double]?
    var mode: Mode { values?.isEmpty == true ? .grid : .edit }
    var focused = Param.all[0].id

    @ObservationIgnored private var client: (any LightroomConnection)?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private let syncs = Dictionary(uniqueKeysWithValues: Param.all.map { ($0.id, ParamSync($0)) })

    /// Counts switches of the mode or photo so that values read before a switch can be dropped.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private(set) var isSwitching = false

    /// Lightroom still gives the old values for about 20 ms after it has answered a change of the photo.
    @ObservationIgnored var photoDelay = Duration.milliseconds(100)

    @ObservationIgnored var pressArrow: (LightroomKeys.Arrow) async throws -> Void
    @ObservationIgnored var chooseMenuItem: (LightroomKeys.MenuItem) throws -> Void
    /// Arrow keys that are still to be sent, so that they are sent one after another.
    @ObservationIgnored private var arrows: [LightroomKeys.Arrow] = []

    init(previewValues: [String: Double]? = nil) {
        let keys = LightroomKeys()
        pressArrow = keys.press
        chooseMenuItem = keys.choose
        guard let previewValues else { return }
        values = previewValues
        status = .connected
    }

    func connect(_ client: any LightroomConnection = LightroomClient()) async {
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

    // MARK: Modes and photos

    func show(_ mode: Mode) {
        guard status == .connected, let client else { return }
        let command: LightroomCommand = mode == .grid ? .showGrid : .showLoupe
        if mode == .edit, self.mode == .edit {
            // Probably nothing to do, but the last poll may be out of date.
            run(client) { try await client.perform(command) }
            return
        }
        let generation = beginSwitching()
        values = [:]
        run(client) {
            defer { self.endSwitching(generation) }
            try await client.perform(command)
            try await self.waitFor(mode, client, generation: generation)
            guard self.client === client, self.generation == generation else { return }
            await self.refresh(client)
        }
    }

    func selectPhoto(_ command: LightroomCommand) {
        guard status == .connected, let client else { return }
        if mode == .grid {
            guard !isSwitching else { return }
            run(client) { try await client.perform(command) }
            return
        }
        // No slider may move until the values of the next photo are known. Until then the old ones stay visible.
        let generation = beginSwitching()
        run(client) {
            defer { self.endSwitching(generation) }
            try await client.perform(command)
            try await Task.sleep(for: self.photoDelay)
            try await self.waitFor(.edit, client, generation: generation)
            guard self.client === client, self.generation == generation else { return }
            await self.refresh(client)
        }
    }

    /// Moves the selection to another row of the grid. Brings Lightroom to the front.
    func movePhoto(_ arrow: LightroomKeys.Arrow) {
        guard status == .connected, let client, mode == .grid, !isSwitching else { return }
        arrows.append(arrow)
        guard arrows.count == 1 else { return }
        run(client) {
            defer { self.arrows.removeAll() }
            while let next = self.arrows.first, self.client === client, self.mode == .grid, !self.isSwitching {
                try await self.pressArrow(next)
                self.arrows.removeFirst()
            }
            self.clearPermissionError()
        }
    }

    /// Chooses an item of Lightroom's View menu that concerns the open photo.
    func choose(_ item: LightroomKeys.MenuItem) {
        guard status == .connected, let client, mode == .edit else { return }
        run(client) {
            try self.chooseMenuItem(item)
            self.clearPermissionError()
        }
    }

    func toggleReject() {
        guard status == .connected, let client else { return }
        run(client) { try await client.perform(.toggleReject) }
    }

    // MARK: Operations on sliders

    func setValue(_ param: Param, _ value: Double) {
        guard let client, let sync = syncs[param.id], sync.shown != nil else { return }
        let value = param.quantize(value)
        sync.shown = value
        sync.target = value
        values?[param.id] = value
        run(client) { try await sync.run(client) }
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

    /// An action that needs the permission has worked, so an earlier message about it is out of date.
    private func clearPermissionError() {
        if error == LightroomKeys.NotAllowed().errorDescription { error = nil }
    }

    /// Blocks the sliders and drops the readings that are under way. A later call replaces this one.
    private func beginSwitching() -> Int {
        generation += 1
        isSwitching = true
        for sync in syncs.values { sync.invalidate() }
        return generation
    }

    private func endSwitching(_ generation: Int) {
        if self.generation == generation { isSwitching = false }
    }

    private func run(_ client: any LightroomConnection, _ operation: @escaping () async throws -> Void) {
        Task {
            do {
                try await operation()
            } catch {
                // Errors after a disconnect are expected.
                if self.client === client { self.error = error.localizedDescription }
            }
        }
    }

    /// Lightroom does not push changes, so polling is the only way to follow them.
    private func poll(_ client: any LightroomConnection) async {
        while self.client === client {
            if !isSwitching { await refresh(client) }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Reads all the values. Gives up if the mode or photo is switched in the meantime.
    private func refresh(_ client: any LightroomConnection) async {
        let generation = generation
        for param in Param.all {
            let sync = syncs[param.id]!
            let revision = sync.revision
            guard !sync.isBusy else { continue }
            // On failure keep the last value; a lost connection is handled by reset().
            let reading: Double??
            do { reading = .some(try await client.getValue(param.id)) } catch { reading = .none }
            guard self.client === client, self.generation == generation else { return }
            // Drop the reading if the slider was moved in the meantime.
            if let value = reading, !sync.isBusy, sync.revision == revision { sync.shown = value }
        }
        let latest = syncs.compactMapValues(\.shown)
        if values != latest { values = latest }
    }

    /// Waits until Lightroom has switched, which takes about 0.1 s.
    /// Gives up after a while, e.g. because no photo is selected.
    private func waitFor(_ mode: Mode, _ client: any LightroomConnection, generation: Int) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while self.generation == generation, ContinuousClock.now < deadline {
            let isGrid = try await client.getValue(Param.all[0].id) == nil
            if isGrid == (mode == .grid) { return }
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    private func reset() {
        client = nil
        status = .idle
        values = nil
        generation += 1
        isSwitching = false
        for sync in syncs.values { sync.invalidate() }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}
