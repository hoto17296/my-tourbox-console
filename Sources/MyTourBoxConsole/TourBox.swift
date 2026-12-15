import CoreBluetooth
import Observation

/// Receives input from a TourBox Elite that is paired with macOS.
/// The protocol is unofficial (from AndyCappDev's reverse-engineering gist).
@Observable
final class TourBox: NSObject {
    private(set) var status = "Bluetooth を準備中…"
    private(set) var isReady = false
    private(set) var events: [TourBoxEvent] = []  // newest first

    @ObservationIgnored private var central: CBCentralManager!
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private var writeCharacteristic: CBCharacteristic?

    private static let maxEvents = 200
    private static let service = CBUUID(string: "FFF0")
    private static let notify = CBUUID(string: "FFF1")
    private static let write = CBUUID(string: "FFF2")

    // The device sends no input until it has received these packets.
    private static let unlock = Data([0x55, 0x00, 0x07, 0x88, 0x94, 0x00, 0x1A, 0xFE])
    private static let config: [Data] = [
        [0xB5, 0x00, 0x5D, 0x04, 0x00, 0x05, 0x00, 0x06, 0x00, 0x07, 0x00, 0x08, 0x00, 0x09, 0x00, 0x0B, 0x00, 0x0C, 0x00, 0x0D],
        [0x00, 0x0E, 0x00, 0x0F, 0x00, 0x26, 0x00, 0x27, 0x00, 0x28, 0x00, 0x29, 0x00, 0x3B, 0x00, 0x3C, 0x00, 0x3D, 0x00, 0x3E],
        [0x00, 0x3F, 0x00, 0x40, 0x00, 0x41, 0x00, 0x42, 0x00, 0x43, 0x00, 0x44, 0x00, 0x45, 0x00, 0x46, 0x00, 0x47, 0x00, 0x48],
        [0x00, 0x49, 0x00, 0x4A, 0x00, 0x4B, 0x00, 0x4C, 0x00, 0x4D, 0x00, 0x4E, 0x00, 0x4F, 0x00, 0x50, 0x00, 0x51, 0x00, 0x52],
        [0x00, 0x53, 0x00, 0x54, 0x00, 0xA8, 0x00, 0xA9, 0x00, 0xAA, 0x00, 0xAB, 0x00, 0xFE],
    ].map { Data($0) }

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func clearEvents() { events.removeAll() }

    /// Looks for a TourBox that macOS is connected to, until one appears.
    private func findDevice() async {
        status = "TourBox Elite を探しています…"
        while central.state == .poweredOn, peripheral == nil {
            let connected = central.retrieveConnectedPeripherals(withServices: [Self.service])
            if let found = connected.first(where: { $0.name?.hasPrefix("TourBox") == true }) {
                peripheral = found
                found.delegate = self
                status = "接続中…"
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
        for packet in Self.config {
            peripheral.writeValue(packet, for: characteristic, type: .withoutResponse)
            try? await Task.sleep(for: .milliseconds(10))
        }
        guard peripheral.state == .connected else { return }
        isReady = true
        status = "\(peripheral.name ?? "TourBox") に接続しました"
    }

    private func fail(_ message: String, _ error: Error?) {
        isReady = false
        status = [message, error?.localizedDescription].compactMap(\.self).joined(separator: ": ")
    }
}

extension TourBox: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        isReady = false
        peripheral = nil
        switch central.state {
        case .poweredOn: Task { await findDevice() }
        case .poweredOff: status = "Bluetooth がオフです"
        case .unauthorized: status = "システム設定で Bluetooth の使用を許可してください"
        default: status = "Bluetooth を利用できません"
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        fail("接続できませんでした", error)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isReady = false
        status = "切断されました。再接続を待っています…"
        central.connect(peripheral)  // never times out; completes when the device is back
    }
}

extension TourBox: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            return fail("TourBox のサービスが見つかりません", error)
        }
        peripheral.discoverCharacteristics([Self.notify, Self.write], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let notify = service.characteristics?.first(where: { $0.uuid == Self.notify }),
              let write = service.characteristics?.first(where: { $0.uuid == Self.write }) else {
            return fail("TourBox の入出力が見つかりません", error)
        }
        writeCharacteristic = write
        peripheral.setNotifyValue(true, for: notify)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let writeCharacteristic else { return fail("入力を受信できません", error) }
        Task { await activate(peripheral, writeCharacteristic) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        // Longer values are replies to the unlock packet, not input.
        guard let value = characteristic.value, value.count == 1 else { return }
        events.insert(TourBoxEvent(code: value[value.startIndex]), at: 0)
        if events.count > Self.maxEvents { events.removeLast() }
    }
}
