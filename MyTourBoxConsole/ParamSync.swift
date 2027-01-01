import Foundation

/// Pushes one slider's value to Lightroom, which only accepts relative changes.
final class ParamSync {
    /// Give up after this many rounds that do not converge on the same target.
    static let maxRounds = 6

    /// Latest value shown in the UI. nil when no photo is open.
    var shown: Double?
    var isDragging = false
    /// Value that Lightroom should have. Counts changes so that stale polls can be dropped.
    var target: Double? { didSet { revision += 1 } }
    private(set) var revision = 0
    private(set) var isSyncing = false
    /// Learned (change in value) / (increment amount).
    private(set) var scale: Double

    private let param: Param

    init(_ param: Param) {
        self.param = param
        scale = param.amountScale
    }

    var isBusy: Bool { isSyncing || isDragging }

    /// Forgets the value, which belongs to a photo that is being closed. Stops a running sync.
    func invalidate() {
        shown = nil
        target = nil
        isDragging = false
    }

    /// Moves Lightroom's value to `target`, reading it back after each change.
    /// Keeps chasing if `target` changes meanwhile, e.g. during a drag.
    func run(_ client: any Adjuster) async throws {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        // Start from a fresh value: the last poll may be out of date.
        guard var applied = try await client.getValue(param.id) else { return }
        var lastTarget: Double?
        var rounds = 0
        while let target {
            if target != lastTarget {
                lastTarget = target
                rounds = 0
            } else {
                rounds += 1
                if rounds >= Self.maxRounds { return }
            }
            let delta = target - applied
            if abs(delta) < param.precision / 2 { return }

            let amount = delta / scale
            try await client.adjust(param.id, by: amount)
            guard let next = try await client.getValue(param.id) else { return }

            // Learn how far Lightroom really moves per unit of amount.
            let moved = next - applied
            if moved * delta > 0, abs(moved) > 1e-9 { scale = moved / amount }
            applied = next
        }
    }
}
