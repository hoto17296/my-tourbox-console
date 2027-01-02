import CoreBluetooth
import Observation

/// Receives input from a TourBox Elite that is paired with macOS.
/// The protocol is unofficial (from AndyCappDev's reverse-engineering gist).
@Observable
final class TourBox: NSObject {
    private(set) var status = String(localized: "Preparing Bluetooth…")
    private(set) var isReady = false
    private(set) var events: [TourBoxEvent] = []  // newest first
    @ObservationIgnored var onInput: ((TourBoxEvent) -> Void)?
    /// Can be changed at any time.
    @ObservationIgnored var haptics = Haptics() {
        didSet { if isReady, haptics != oldValue { Task { await sendHaptics() } } }
    }

    @ObservationIgnored private var central: CBCentralManager!
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private var writeCharacteristic: CBCharacteristic?
    @ObservationIgnored private var isSendingHaptics = false

    private static let maxEvents = 200
    private static let service = CBUUID(string: "FFF0")
    private static let notify = CBUUID(string: "FFF1")
    private static let write = CBUUID(string: "FFF2")

    // The device sends no input until it has received this and the packets of `Haptics`.
    private static let unlock = Data([0x55, 0x00, 0x07, 0x88, 0x94, 0x00, 0x1A, 0xFE])

    func start() {
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func clearEvents() { events.removeAll() }

    /// Looks for a TourBox that macOS is connected to, until one appears.
    private func findDevice() async {
        status = String(localized: "Looking for TourBox Elite…")
        while central.state == .poweredOn, peripheral == nil {
            let connected = central.retrieveConnectedPeripherals(withServices: [Self.service])
            if let found = connected.first(where: { $0.name?.hasPrefix("TourBox") == true }) {
                peripheral = found
                found.delegate = self
                status = String(localized: "Connecting…")
                central.connect(found)
                return
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func activate(_ peripheral: CBPeripheral, _ characteristic: CBCharacteristic) async {
        try? await Task.sleep(for: .milliseconds(100))
        peripheral.writeValue(Self.unlock, for: characteristic, type: .withoutResponse)
        try? await Task.sleep(for: .milliseconds(500))
        await sendHaptics()
        guard peripheral.state == .connected else { return }
        isReady = true
        status = String(localized: "Connected to \(peripheral.name ?? "TourBox")")
    }

    /// Sends one message at a time, because its packets must not mix with those of another.
    private func sendHaptics() async {
        guard !isSendingHaptics else { return }  // the loop below sends the latest value
        isSendingHaptics = true
        defer { isSendingHaptics = false }
        var sent: Haptics
        repeat {
            sent = haptics
            for packet in sent.packets {
                guard let peripheral, let writeCharacteristic, peripheral.state == .connected else { return }
                peripheral.writeValue(packet, for: writeCharacteristic, type: .withoutResponse)
                try? await Task.sleep(for: .milliseconds(10))
            }
        } while sent != haptics
    }

    private func fail(_ message: LocalizedStringResource, _ error: Error?) {
        isReady = false
        status = [String(localized: message), error?.localizedDescription].compactMap(\.self).joined(separator: ": ")
    }
}

extension TourBox: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        isReady = false
        peripheral = nil
        switch central.state {
        case .poweredOn: Task { await findDevice() }
        case .poweredOff: status = String(localized: "Bluetooth is off")
        case .unauthorized: status = String(localized: "Allow Bluetooth access in System Settings")
        default: status = String(localized: "Bluetooth is unavailable")
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        fail("Could not connect", error)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isReady = false
        status = String(localized: "Disconnected. Waiting to reconnect…")
        central.connect(peripheral)  // never times out; completes when the device is back
    }
}

extension TourBox: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            return fail("TourBox service not found", error)
        }
        peripheral.discoverCharacteristics([Self.notify, Self.write], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let notify = service.characteristics?.first(where: { $0.uuid == Self.notify }),
              let write = service.characteristics?.first(where: { $0.uuid == Self.write }) else {
            return fail("TourBox input/output not found", error)
        }
        writeCharacteristic = write
        peripheral.setNotifyValue(true, for: notify)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let writeCharacteristic else { return fail("Cannot receive input", error) }
        Task { await activate(peripheral, writeCharacteristic) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        // Longer values are replies to the unlock packet, not input.
        guard let value = characteristic.value, value.count == 1 else { return }
        let event = TourBoxEvent(code: value[value.startIndex])
        events.insert(event, at: 0)
        if events.count > Self.maxEvents { events.removeLast() }
        onInput?(event)
    }
}
