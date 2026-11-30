import Foundation
import SommetKit

/// Servicio estándar de batería (lo tienen muchas bandas de pecho).
enum BatteryUUID {
    static let service = "180F"
    static let level = "2A19"
}

/// Dispositivos de verdad por CoreBluetooth. Comparte un `BluetoothCentral` y reparte sus
/// eventos al dispositivo que toque.
@MainActor
public final class BluetoothDeviceProvider: DeviceProvider {
    public var onDiscovered: (@MainActor (DiscoveredDevice) -> Void)?

    private let central = BluetoothCentral(services: [
        FTMSUUID.service, ZwiftClickUUID.service, HeartRateUUID.service, BatteryUUID.service,
    ])
    private let log = Registro.logger(.bluetooth)
    private var devices: [UUID: BluetoothDevice] = [:]
    /// Conexiones pedidas con el Bluetooth apagado: se hacen al encenderse.
    private var pendingConnects: Set<UUID> = []
    private var wantsScan = false

    public init() {
        central.onEvent = { [weak self] event in self?.handle(event) }
    }

    public var power: BluetoothPower { central.power }

    public func startScan() {
        wantsScan = true
        central.scan()
    }

    public func stopScan() {
        wantsScan = false
        central.stopScan()
    }

    public func device(id: UUID, name: String, kind: DeviceKind) -> (any Device)? {
        if let existing = devices[id] { return existing }
        let device: BluetoothDevice
        switch kind {
        case .trainer: device = BluetoothTrainer(id: id, name: name, kind: kind, provider: self)
        case .heartRate: device = BluetoothHeartRate(id: id, name: name, kind: kind, provider: self)
        case .controller: device = BluetoothController(id: id, name: name, kind: kind, provider: self)
        case .other: return nil
        }
        devices[id] = device
        return device
    }

    // MARK: Para los dispositivos

    func connect(_ id: UUID) {
        guard central.power == .on else {
            pendingConnects.insert(id)
            return
        }
        central.connect(id)
    }

    func disconnect(_ id: UUID) {
        pendingConnects.remove(id)
        central.disconnect(id)
    }

    func subscribe(_ id: UUID, _ characteristic: String) {
        central.subscribe(id, characteristic: characteristic)
    }

    func read(_ id: UUID, _ characteristic: String) {
        central.read(id, characteristic: characteristic)
    }

    @discardableResult
    func write(_ bytes: [UInt8], to id: UUID, _ characteristic: String) -> Bool {
        let ok = central.write(bytes, to: id, characteristic: characteristic)
        log.debug(
            "→ \(characteristic, privacy: .public) [\(bytes.hexString, privacy: .public)]\(ok ? "" : " (no enviado)", privacy: .public)"
        )
        return ok
    }

    // MARK: Eventos

    private func handle(_ event: BluetoothEvent) {
        switch event {
        case .power(let power):
            log.notice("Bluetooth: \(power.message, privacy: .public)")
            if power == .on {
                let pending = pendingConnects
                pendingConnects = []
                pending.forEach { central.connect($0) }
                if wantsScan { central.scan() }
            } else {
                // Con el Bluetooth apagado CoreBluetooth no avisa de cada desconexión.
                for device in devices.values { device.bluetoothDidTurnOff(power) }
            }

        case .discovered(let ad):
            let kind = DeviceKind(name: ad.name, advertisedServices: ad.services)
            guard kind != .other else { return }
            onDiscovered?(DiscoveredDevice(id: ad.id, name: ad.name ?? kind.displayName, kind: kind, rssi: ad.rssi))

        case .connected(let id):
            devices[id]?.didConnect()

        case .failedToConnect(let id, let error):
            devices[id]?.didDisconnect(error: error ?? "No se pudo conectar")

        case .disconnected(let id, let error):
            devices[id]?.didDisconnect(error: error)

        case .characteristics(let id, let service, let found):
            devices[id]?.didFind(found, in: service)

        case .subscribed(let id, let characteristic):
            devices[id]?.didSubscribe(characteristic)

        case .subscriptionFailed(let id, let characteristic, let error):
            log.error(
                "No se pudo suscribir a \(characteristic, privacy: .public) de \(id.uuidString.prefix(4), privacy: .public): \(error, privacy: .public)"
            )

        case .value(let id, let characteristic, let bytes):
            devices[id]?.didReceive(bytes, from: characteristic)

        case .writeFailed(let id, let characteristic, let error):
            log.error(
                "Error al escribir en \(characteristic, privacy: .public) de \(id.uuidString.prefix(4), privacy: .public): \(error, privacy: .public)"
            )
        }
    }
}

/// Base de los dispositivos reales: enlace, batería estándar y reparto de eventos.
@MainActor
class BluetoothDevice: Device {
    let id: UUID
    let name: String
    let kind: DeviceKind
    var onEvent: (@MainActor (DeviceEvent) -> Void)?

    unowned let provider: BluetoothDeviceProvider
    let log = Registro.logger(.bluetooth)
    private(set) var isLinked = false

    init(id: UUID, name: String, kind: DeviceKind, provider: BluetoothDeviceProvider) {
        self.id = id
        self.name = name
        self.kind = kind
        self.provider = provider
    }

    func connect() { provider.connect(id) }
    func disconnect() { provider.disconnect(id) }

    func emit(_ event: DeviceEvent) { onEvent?(event) }

    func didConnect() {
        isLinked = true
        emit(.linked)
    }

    func didDisconnect(error: String?) {
        isLinked = false
        reset()
        emit(.disconnected(error: error))
    }

    func bluetoothDidTurnOff(_ power: BluetoothPower) {
        guard isLinked else { return }
        didDisconnect(error: power.message)
    }

    func didFind(_ characteristics: [String], in service: String) {
        if service == BatteryUUID.service, characteristics.contains(BatteryUUID.level) {
            provider.subscribe(id, BatteryUUID.level)
            provider.read(id, BatteryUUID.level)
        }
    }

    func didSubscribe(_ characteristic: String) {}

    func didReceive(_ bytes: [UInt8], from characteristic: String) {
        if characteristic == BatteryUUID.level, let level = bytes.first, level <= 100 {
            emit(.battery(percent: Int(level)))
        }
    }

    /// Para las subclases: olvidar lo de la conexión anterior.
    func reset() {}
}
