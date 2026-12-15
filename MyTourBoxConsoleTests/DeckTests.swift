import Foundation
import Testing

@testable import MyTourBoxConsole

/// Fake Lightroom parameter: an increment moves the value by amount × ratio.
final class FakeLightroom: Adjuster {
    var value: Double?
    let ratio: Double
    var amounts: [Double] = []
    var onAdjust: (() -> Void)?

    init(value: Double, ratio: Double = 1) {
        self.value = value
        self.ratio = ratio
    }

    func getValue(_ parameter: String) async throws -> Double? { value }

    func adjust(_ parameter: String, by delta: Double) async throws {
        amounts.append(delta)
        value = value.map { $0 + delta * ratio }
        onAdjust?()
    }
}

struct ParamSyncTests {
    private func sync(to target: Double, precision: Double = 1) -> ParamSync {
        let sync = ParamSync(Param(id: "X", label: "X", precision: precision))
        sync.target = target
        return sync
    }

    @Test func reachesTargetInOneStep() async throws {
        let fake = FakeLightroom(value: 10)
        try await sync(to: -5).run(fake)
        #expect(fake.value == -5)
        #expect(fake.amounts == [-15])
    }

    @Test func doesNothingWithinPrecision() async throws {
        let fake = FakeLightroom(value: 10)
        try await sync(to: 10.4).run(fake)
        #expect(fake.amounts.isEmpty)
    }

    @Test func learnsRatio() async throws {
        let fake = FakeLightroom(value: 14, ratio: 0.01)
        let sync = sync(to: 30, precision: 0.01)
        try await sync.run(fake)
        #expect(abs(fake.value! - 30) < 0.01)
        #expect(abs(sync.scale - 0.01) < 1e-6)
        #expect(fake.amounts.count == 2)
    }

    @Test func followsChangingTarget() async throws {
        let fake = FakeLightroom(value: 0)
        let sync = sync(to: 10)
        fake.onAdjust = { sync.target = 40 }
        try await sync.run(fake)
        #expect(fake.amounts == [10, 30])
    }

    @Test func stopsWhenPhotoCloses() async throws {
        let fake = FakeLightroom(value: 0)
        fake.onAdjust = { fake.value = nil }
        try await sync(to: 10).run(fake)
        #expect(fake.amounts.count == 1)
    }

    @Test func givesUpWhenLightroomDoesNotMove() async throws {
        let fake = FakeLightroom(value: 0, ratio: 0)
        let sync = sync(to: 10)
        try await sync.run(fake)
        #expect(fake.amounts.count == ParamSync.maxRounds)
        #expect(!sync.isBusy)
    }
}

struct ParamTests {
    private func format(_ id: String, _ value: Double) -> String {
        Param.all.first { $0.id == id }!.format(value)
    }

    @Test(arguments: [(0, 2000), (14, 3400), (50, 7000), (62.0797, 8516), (79.4151, 14958), (92.4663, 34933), (100, 50000)])
    func kelvin(value: Double, expected: Double) {
        #expect(abs(Param.kelvin(value) - expected) <= 5)
    }

    @Test func formats() {
        #expect(format("Temperature", 35) == "5,500")
        #expect(format("Tint", 54) == "+ 12")
        #expect(format("Tint", 0) == "- 150")
        #expect(format("Exposure2012", 0.74) == "+ 0.74")
        #expect(format("straightenAngle", -0.04) == "0.0")
    }

    @Test func quantize() {
        let tint = Param.all.first { $0.id == "Tint" }!
        #expect(abs(tint.quantize(54.3) - (54 + 1.0 / 3)) < 1e-9)
        #expect(tint.quantize(120) == 100)
    }
}

struct DirectionTests {
    private let columns = [["a1", "a2", "a3"], ["b1", "b2"], ["c1"]]

    @Test func upAndDownFollowReadingOrder() {
        #expect(Direction.down.move(from: "a3", in: columns) == "b1")
        #expect(Direction.up.move(from: "b1", in: columns) == "a3")
        #expect(Direction.up.move(from: "a1", in: columns) == nil)
        #expect(Direction.down.move(from: "c1", in: columns) == nil)
    }

    @Test func leftAndRightKeepTheRow() {
        #expect(Direction.right.move(from: "a3", in: columns) == "b2")
        #expect(Direction.left.move(from: "b2", in: columns) == "a2")
        #expect(Direction.left.move(from: "a1", in: columns) == nil)
        #expect(Direction.right.move(from: "c1", in: columns) == nil)
    }
}

struct TourBoxMappingTests {
    @Test func movesFocus() {
        let lightroom = Lightroom()
        lightroom.handle(TourBoxEvent(code: 0x11))
        #expect(lightroom.focused == "Contrast2012")
        lightroom.handle(TourBoxEvent(code: 0x91))  // release
        #expect(lightroom.focused == "Contrast2012")
        lightroom.handle(TourBoxEvent(code: 0x13))
        #expect(lightroom.focused == "Tint")
    }
}

struct ConnectionTests {
    /// Nothing listens on this port, so connecting fails. Never use Lightroom's real port here.
    private let client = LightroomClient(url: URL(string: "ws://localhost:1")!)

    @Test func cancelingShowsNoError() async {
        let lightroom = Lightroom()
        let connecting = Task { await lightroom.connect(client) }
        while lightroom.status != .connecting { await Task.yield() }
        lightroom.disconnect()
        await connecting.value
        #expect(lightroom.status == .idle)
        #expect(lightroom.error == nil)
    }

    @Test func failingShowsError() async {
        let lightroom = Lightroom()
        await lightroom.connect(client)
        #expect(lightroom.status == .idle)
        #expect(lightroom.error != nil)
    }
}
