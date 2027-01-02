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

final class FakeTemperature: Adjuster {
    var value: Double
    init(value: Double) { self.value = value }

    func getValue(_ parameter: String) async throws -> Double? { value }

    func adjust(_ parameter: String, by delta: Double) async throws {
        let kelvin = Param.kelvin(value) + delta
        var (low, high) = (-10.0, 100.0)
        for _ in 0..<60 {
            let middle = (low + high) / 2
            if Param.kelvin(middle) < kelvin { low = middle } else { high = middle }
        }
        value = low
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

    /// Lightroom takes temperature changes in Kelvin, which is far from linear below 2000 K.
    @Test(arguments: [(0.0, -10.0), (-10, 0), (-9.5, -10), (0.5, -0.5), (35.5, -10), (35.5, 100)])
    func reachesTemperature(start: Double, target: Double) async throws {
        let param = Param.all.first { $0.id == "Temperature" }!
        let fake = FakeTemperature(value: start)
        let sync = ParamSync(param)
        sync.target = target
        try await sync.run(fake)
        #expect(abs(fake.value - target) <= param.precision)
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

    @Test(arguments: [(-11, 1500), (-10, 1500), (-5.5, 1656), (-1.25, 1882), (0, 2000), (14, 3400), (56, 7600), (82, 16250), (50, 7000), (62.0797, 8516), (79.4151, 14958), (92.4663, 34933), (100, 50000)])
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
        let temperature = Param.all.first { $0.id == "Temperature" }!
        #expect(temperature.quantize(-12) == -10)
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

struct SettingsTests {
    private func parse(_ text: String) throws -> Settings { try Settings(json5: Data(text.utf8)) }

    private func errorDetail(_ text: String) -> String? {
        do { _ = try parse(text) } catch { return (error as? DecodingError)?.detail }
        return nil
    }

    @Test func defaults() {
        let action = { Settings.default.action(for: TourBoxEvent(code: $0), in: .edit) }
        #expect(action(0x10) == .focusUp)
        #expect(action(0x90) == nil)  // release
        #expect(action(0x44) == .changeValue(1))
        #expect(action(0x4F) == .nextPhoto)
        #expect(action(0x0F) == .previousPhoto)
        #expect(action(0x2A) == .resetValue)
        #expect(action(0x01) == .toggleMode)
        #expect(action(0x02) == .toggleReject)
        #expect(action(0x22) == .showGrid)
        #expect(action(0x23) == .showEdit)
        #expect(action(0x00) == .toggleFilmstrip)
        #expect(action(0x03) == .toggleOriginal)
        #expect(action(0x0A) == nil)  // null
        #expect(action(0x7F) == nil)  // unknown code
    }

    @Test func gridDefaults() {
        let action = { Settings.default.action(for: TourBoxEvent(code: $0), in: .grid) }
        #expect(action(0x01) == .toggleMode)
        #expect(action(0x02) == .toggleReject)
        #expect(action(0x22) == .showGrid)
        #expect(action(0x23) == .showEdit)
        #expect(action(0x12) == .previousPhoto)
        #expect(action(0x44) == .nextPhoto)
        #expect(action(0x49) == .photoUp)
        #expect(action(0x09) == .photoDown)
        #expect(action(0x2A) == nil)
    }

    @Test func modesTakePrecedenceOverDefault() throws {
        let settings = try parse("""
            { bindings: {
                default: { 'c1.click': 'mode.grid', 'c2.click': 'mode.edit', 'tour.click': 'mode.toggle' },
                edit: { 'c1.click': 'value.reset', 'c2.click': null },
            } }
            """)
        let action = { settings.action(for: TourBoxEvent(code: $0), in: $1) }
        #expect(action(0x22, .edit) == .resetValue)
        #expect(action(0x22, .grid) == .showGrid)
        #expect(action(0x23, .edit) == nil)  // null turns the default off
        #expect(action(0x23, .grid) == .showEdit)
        #expect(action(0x2A, .edit) == .toggleMode)
        #expect(action(0x10, .edit) == nil)  // not listed
    }

    @Test func defaultSectionListsEveryInput() {
        let section = Settings.defaultFile.components(separatedBy: "\"edit\": {")[0]
        for input in TourBoxInput.allCases {
            #expect(section.contains("\"\(input.rawValue)\":"))
        }
    }

    /// The names are part of the file format, so they must not change by accident.
    @Test func inputNames() {
        #expect(TourBoxInput.allCases.map(\.rawValue) == [
            "up.click", "down.click", "left.click", "right.click", "scroll.up", "scroll.down", "scroll.click",
            "knob.right", "knob.left", "knob.click", "dial.right", "dial.left", "dial.click",
            "tall.click", "short.click", "top.click", "side.click", "c1.click", "c2.click", "tour.click",
        ])
        #expect(TourBoxEvent(code: 0x44).name == "knob.right")
    }

    @Test func actionNames() throws {
        let expected: [(String, Action)] = [
            ("'focus.up'", .focusUp), ("'focus.down'", .focusDown), ("'focus.left'", .focusLeft),
            ("'focus.right'", .focusRight), ("{ 'value.change': -5 }", .changeValue(-5)), ("'value.reset'", .resetValue),
            ("'mode.toggle'", .toggleMode), ("'mode.edit'", .showEdit), ("'mode.grid'", .showGrid),
            ("'photo.prev'", .previousPhoto), ("'photo.next'", .nextPhoto), ("'photo.up'", .photoUp),
            ("'photo.down'", .photoDown), ("'flag.toggleReject'", .toggleReject),
            ("'view.toggleFilmstrip'", .toggleFilmstrip), ("'view.toggleOriginal'", .toggleOriginal),
        ]
        for (name, action) in expected {
            let settings = try parse("{ bindings: { default: { 'c1.click': \(name) } } }")
            #expect(settings.action(for: TourBoxEvent(code: 0x22), in: .edit) == action)
        }
    }

    @Test func readsJSON5() throws {
        let settings = try parse("{ /* comment */ bindings: { edit: { 'c1.click': 'focus.left', }, }, } // end")
        #expect(settings.action(for: TourBoxEvent(code: 0x22), in: .edit) == .focusLeft)
        #expect(settings.action(for: TourBoxEvent(code: 0x22), in: .grid) == nil)
    }

    @Test func explainsMistakes() throws {
        #expect(try #require(errorDetail(#"{ "bindings": { "edit": { "foo": null } } }"#)).contains("foo"))
        #expect(try #require(errorDetail(#"{ "bindings": { "gird": {} } }"#)).contains("gird"))
        #expect(try #require(errorDetail(#"{ "keyBindings": {} }"#)).contains("bindings"))
        let action = try #require(errorDetail(#"{ "bindings": { "edit": { "c1.click": "jump" } } }"#))
        #expect(action.contains("edit > c1.click") && action.contains("jump"))
        #expect(try #require(errorDetail(#"{ "bindings": { "edit": { "c1.click": { "value.change": "x" } } } }"#)).contains("edit > c1.click > value.change"))
        #expect(try #require(errorDetail("{\n  \"bindings\": {\n    \"edit\" null\n  }\n}")).contains("line 3"))
    }

    @Test func hapticsOfModesTakePrecedence() throws {
        let settings = try parse("""
            { bindings: {}, haptics: {
                default: { knob: 'weak', dial: 'strong' },
                grid: { knob: 'off', scroll: 'weak' },
            } }
            """)
        let strengths = { mode in Haptics.Control.allCases.map { settings.haptics(in: mode)[$0] } }
        #expect(strengths(.edit) == [.weak, .off, .strong])
        #expect(strengths(.grid) == [.off, .weak, .strong])
    }

    @Test func hapticsAreOffByDefault() throws {
        #expect(Settings.default.haptics(in: .edit) == Haptics())
        #expect(try parse("{ bindings: {} }").haptics(in: .grid) == Haptics())
    }

    @Test func explainsMistakesInHaptics() throws {
        #expect(try #require(errorDetail("{ bindings: {}, haptics: { gird: {} } }")).contains("gird"))
        #expect(try #require(errorDetail("{ bindings: {}, haptics: { edit: { tall: 'weak' } } }")).contains("tall"))
        let strength = try #require(errorDetail("{ bindings: {}, haptics: { edit: { knob: 'max' } } }"))
        #expect(strength.contains("max") && strength.contains("knob"))
    }

    @Test func hapticsPackets() {
        var haptics = Haptics()
        let off = haptics.packets
        #expect(off.map(\.count) == [20, 20, 20, 20, 14])
        haptics[.knob] = .weak
        haptics[.scroll] = .strong
        haptics[.dial] = .strong
        let bytes = haptics.packets.flatMap { $0 }
        let changed = zip(off.flatMap { $0 }, bytes).enumerated().filter { $1.0 != $1.1 }.map(\.offset)
        #expect(changed == [4, 14, 24])
        #expect([bytes[4], bytes[14], bytes[24]] == [0x04, 0x08, 0x08])
    }

    @Test func fileLocation() {
        let path = { Settings.fileURL(environment: $0).path }
        let fallback = URL.homeDirectory.path + "/.config/my-tourbox-console/settings.json"
        #expect(path(["XDG_CONFIG_HOME": "/tmp/xdg"]) == "/tmp/xdg/my-tourbox-console/settings.json")
        #expect(path([:]) == fallback)
        #expect(path(["XDG_CONFIG_HOME": ""]) == fallback)
        #expect(path(["XDG_CONFIG_HOME": "relative"]) == fallback)
    }

    @Test func shortensHomeDirectory() {
        #expect(Settings.displayPath(of: URL.homeDirectory.appending(path: ".config/a.json")) == "~/.config/a.json")
        #expect(Settings.displayPath(of: URL(filePath: "/etc/a.json")) == "/etc/a.json")
    }

    @Test func createsFileOnlyWhenMissing() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "my-tourbox-console/settings.json")

        _ = try Settings.load(from: url)
        #expect(try String(contentsOf: url, encoding: .utf8) == Settings.defaultFile)

        for text in [#"{ "bindings": { "edit": { "c1.click": "focus.up" } } }"#, "broken"] {
            try Data(text.utf8).write(to: url)
            _ = try? Settings.load(from: url)
            #expect(try String(contentsOf: url, encoding: .utf8) == text)
        }
    }
}

struct ActionTests {
    @Test func movesFocus() {
        let lightroom = Lightroom()
        lightroom.perform(.focusDown)
        #expect(lightroom.focused == "Contrast2012")
        lightroom.perform(.focusRight)
        #expect(lightroom.focused == "Tint")
    }
}

/// Fake Lightroom app that switches views a little after answering, like the real one.
final class FakeConnection: LightroomConnection {
    var onClose: (() -> Void)?
    var isGrid = false
    var hasPhoto = true
    var photo = 0.0
    var commands: [LightroomCommand] = []
    /// The photo that each change was made to.
    var adjusted: [Double] = []

    func connect() async throws {}
    func close() { onClose?() }
    func getValue(_ parameter: String) async throws -> Double? { isGrid ? nil : photo }
    func adjust(_ parameter: String, by delta: Double) async throws { adjusted.append(photo) }

    func perform(_ command: LightroomCommand) async throws {
        commands.append(command)
        switch command {
        case .nextPhoto, .previousPhoto:
            Task {
                try? await Task.sleep(for: .milliseconds(20))
                photo += command == .nextPhoto ? 1 : -1
            }
        case .toggleReject: break
        case .showGrid, .showLoupe:
            Task {
                try? await Task.sleep(for: .milliseconds(80))
                isGrid = command == .showGrid || !hasPhoto
            }
        }
    }
}

struct ModeTests {
    private func connect(_ fake: FakeConnection) async throws -> Lightroom {
        let lightroom = Lightroom()
        await lightroom.connect(fake)
        try await wait { lightroom.values != nil }
        return lightroom
    }

    private func wait(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            try #require(ContinuousClock.now < deadline)
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func selectsPhotoInGridAndEditsIt() async throws {
        let fake = FakeConnection()
        let lightroom = try await connect(fake)
        #expect(lightroom.mode == .edit)

        lightroom.perform(.toggleMode)
        #expect(lightroom.mode == .grid)
        // The old values must not come back while Lightroom is still switching.
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(5))
            #expect(lightroom.mode == .grid)
        }
        try await wait { !lightroom.isSwitching }
        #expect(lightroom.mode == .grid)
        lightroom.perform(.nextPhoto)
        try await wait { fake.photo == 1 }
        lightroom.perform(.toggleMode)
        try await wait { lightroom.mode == .edit }
        #expect(lightroom.values?["Exposure2012"] == 1)
        #expect(fake.commands == [.showGrid, .nextPhoto, .showLoupe])
        lightroom.disconnect()
    }

    @Test func showingTheCurrentModeKeepsIt() async throws {
        let fake = FakeConnection()
        let lightroom = try await connect(fake)
        lightroom.perform(.showEdit)
        #expect(lightroom.mode == .edit)
        lightroom.perform(.showGrid)
        lightroom.perform(.showGrid)
        #expect(lightroom.mode == .grid)
        lightroom.disconnect()
    }

    @Test func changesPhotosInEditModeWithoutMixingValues() async throws {
        let fake = FakeConnection()
        let lightroom = try await connect(fake)
        lightroom.photoDelay = .milliseconds(600)  // far longer than the fake needs, even on a slow machine
        lightroom.perform(.nextPhoto)
        lightroom.perform(.nextPhoto)
        // The old values stay visible, but the sliders must not move yet.
        #expect(lightroom.mode == .edit)
        try await wait {
            if fake.photo < 2 { lightroom.perform(.changeValue(1)) }
            return fake.photo == 2
        }
        try await wait { lightroom.values?["Exposure2012"] == 2 }
        #expect(fake.commands == [.nextPhoto, .nextPhoto])
        lightroom.perform(.changeValue(1))
        try await wait { !fake.adjusted.isEmpty }
        #expect(fake.adjusted.allSatisfy { $0 == 2 })
        lightroom.disconnect()
    }

    @Test func movesUpAndDownOnlyInGrid() async throws {
        let fake = FakeConnection()
        let lightroom = try await connect(fake)
        var pressed: [LightroomKeys.Arrow] = []
        lightroom.pressArrow = {
            try await Task.sleep(for: .milliseconds(5))
            pressed.append($0)
        }
        lightroom.perform(.photoDown)
        try await Task.sleep(for: .milliseconds(30))
        #expect(pressed.isEmpty)

        fake.isGrid = true
        try await wait { lightroom.mode == .grid }
        for action in [Action.photoDown, .photoDown, .photoUp] { lightroom.perform(action) }
        try await wait { pressed == [.down, .down, .up] }
        lightroom.disconnect()
    }

    @Test func choosesMenuItemsOnlyInEditMode() async throws {
        let fake = FakeConnection()
        let lightroom = try await connect(fake)
        var chosen: [LightroomKeys.MenuItem] = []
        lightroom.chooseMenuItem = { chosen.append($0) }
        lightroom.perform(.toggleFilmstrip)
        lightroom.perform(.toggleOriginal)
        try await wait { chosen == [.filmstrip, .original] }

        fake.isGrid = true
        try await wait { lightroom.mode == .grid }
        lightroom.perform(.toggleFilmstrip)
        try await Task.sleep(for: .milliseconds(30))
        #expect(chosen.count == 2)
        lightroom.disconnect()
    }

    @Test func explainsMissingPermissionUntilItWorks() async throws {
        let fake = FakeConnection()
        fake.isGrid = true
        let lightroom = try await connect(fake)
        lightroom.pressArrow = { _ in throw LightroomKeys.NotAllowed() }
        lightroom.perform(.photoDown)
        try await wait { lightroom.error != nil }
        lightroom.pressArrow = { _ in }
        lightroom.perform(.photoDown)
        try await wait { lightroom.error == nil }
        lightroom.disconnect()
    }

    @Test func togglesRejectInBothModes() async throws {
        let fake = FakeConnection()
        let lightroom = try await connect(fake)
        lightroom.perform(.toggleReject)
        try await wait { fake.commands == [.toggleReject] }
        lightroom.perform(.showGrid)
        lightroom.perform(.toggleReject)
        try await wait { fake.commands == [.toggleReject, .showGrid, .toggleReject] }
        lightroom.disconnect()
    }

    @Test func staysInGridWithoutPhoto() async throws {
        let fake = FakeConnection()
        fake.isGrid = true
        fake.hasPhoto = false
        let lightroom = try await connect(fake)
        lightroom.perform(.showEdit)
        try await Task.sleep(for: .milliseconds(200))
        #expect(lightroom.mode == .grid)
        lightroom.disconnect()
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

struct BindingsViewTests {
    @Test func everyInputBelongsToOneControl() {
        let inputs = TourBoxControl.allCases.flatMap(\.inputs)
        #expect(inputs.count == TourBoxInput.allCases.count)
        #expect(Set(inputs) == Set(TourBoxInput.allCases))
    }

    @Test func drawingHasEveryControl() {
        let shapes = TourBoxDrawing.elite.items.filter(\.isShape)
        #expect(shapes.count == TourBoxControl.allCases.count)
        #expect(Set(shapes.compactMap(\.control)) == Set(TourBoxControl.allCases))
        #expect(TourBoxDrawing.elite.items.allSatisfy { TourBoxDrawing.elite.viewBox.contains($0.path.boundingRect) })
    }

    @Test func findsControlAtPoint() {
        let drawing = TourBoxDrawing.elite
        for item in drawing.items where item.isShape {
            let bounds = item.path.boundingRect
            #expect(drawing.control(at: CGPoint(x: bounds.midX, y: bounds.midY)) == item.control)
        }
        #expect(drawing.control(at: CGPoint(x: 404, y: 467)) == nil)  // between the D-pad buttons
        #expect(drawing.control(at: CGPoint(x: 375, y: 372)) == .knob)  // next to the Tour button
        #expect(drawing.control(at: .zero) == nil)
    }
}
