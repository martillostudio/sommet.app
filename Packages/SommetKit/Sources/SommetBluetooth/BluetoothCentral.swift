@preconcurrency import CoreBluetooth
import Foundation
import SommetKit

/// Estado del Bluetooth del dispositivo.
public enum BluetoothPower: Equatable, Sendable {
    case on
    case off
    case unauthorized
    case unsupported
    case resetting
    case unknown

    /// Texto para el usuario: qué pasa y qué hacer.
    public var message: String {
        switch self {
        case .on: "Bluetooth encendido."
        case .off: "Enciende el Bluetooth para conectar el rodillo y los mandos."
        case .unauthorized:
            "Da permiso de Bluetooth a SOMMET en Ajustes del Sistema → Privacidad y seguridad → Bluetooth."
        case .unsupported: "Este dispositivo no tiene Bluetooth LE."
        case .resetting: "El Bluetooth se está reiniciando; espera unos segundos."
        case .unknown: "Comprobando el Bluetooth…"
        }
    }
}

/// Lo que anuncia un dispositivo al escanear.
public struct Advertisement: Equatable, Sendable {
    public let id: UUID
    public let name: String?
    public let services: [String]
    public let rssi: Int
}

/// Todo lo que pasa en Bluetooth, ya traducido a tipos sin CoreBluetooth.
public enum BluetoothEvent: Sendable {
    case power(BluetoothPower)
    case discovered(Advertisement)
    case connected(UUID)
    case failedToConnect(UUID, error: String?)
    case disconnected(UUID, error: String?)
    /// Características encontradas en un servicio de interés.
    case characteristics(UUID, service: String, [String])
    case subscribed(UUID, characteristic: String)
    case subscriptionFailed(UUID, characteristic: String, error: String)
    case value(UUID, characteristic: String, [UInt8])
    case writeFailed(UUID, characteristic: String, error: String)
}

/// Capa fina sobre `CBCentralManager`: escanea, conecta, se suscribe, escribe y avisa con
/// `BluetoothEvent`. **No decide nada**: qué conectar o qué mandar lo decide quien la usa,
/// con la lógica de `SommetKit`.
@MainActor
public final class BluetoothCentral: NSObject {
    /// Recibe todos los eventos (en el hilo principal).
    public var onEvent: (@MainActor (BluetoothEvent) -> Void)?

    public private(set) var power: BluetoothPower = .unknown

    private var central: CBCentralManager?
    private let servicesOfInterest: [CBUUID]
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var characteristics: [UUID: [String: CBCharacteristic]] = [:]

    /// - Parameter services: servicios cuyas características se descubren al conectar
    ///   (p. ej. `[FTMSUUID.service, ZwiftClickUUID.service]`).
    public init(services: [String]) {
        servicesOfInterest = services.map { CBUUID(string: $0) }
        super.init()
        // Cola principal: los delegados pueden saltar al MainActor sin esperas.
        central = CBCentralManager(delegate: self, queue: .main)
    }

    public func scan() {
        guard let central, central.state == .poweredOn else { return }
        // Sin filtro: algunos mandos no anuncian su servicio y se reconocen por el nombre.
        central.scanForPeripherals(withServices: nil, options: nil)
    }

    public func stopScan() {
        central?.stopScan()
    }

    /// Dispositivos que ya están conectados al sistema (por otra app o por macOS):
    /// dejan de anunciarse y el escaneo no los ve.
    public func connectedToSystem(withService service: String) -> [Advertisement] {
        guard let central, central.state == .poweredOn else { return [] }
        return central.retrieveConnectedPeripherals(withServices: [CBUUID(string: service)]).map { p in
            peripherals[p.identifier] = p
            return Advertisement(id: p.identifier, name: p.name, services: [service], rssi: 0)
        }
    }

    /// Conecta (o deja la conexión pendiente: CoreBluetooth conecta en cuanto el dispositivo vuelve).
    public func connect(_ id: UUID) {
        guard let central, let p = peripheral(id) else { return }
        central.connect(p, options: nil)
    }

    public func disconnect(_ id: UUID) {
        guard let central, let p = peripherals[id] else { return }
        central.cancelPeripheralConnection(p)
    }

    public func name(of id: UUID) -> String? {
        peripherals[id]?.name
    }

    public func subscribe(_ id: UUID, characteristic: String) {
        guard let p = peripherals[id], let c = characteristics[id]?[characteristic] else { return }
        p.setNotifyValue(true, for: c)
    }

    /// Pide leer una característica; el valor llega como `.value`.
    public func read(_ id: UUID, characteristic: String) {
        guard let p = peripherals[id], let c = characteristics[id]?[characteristic] else { return }
        p.readValue(for: c)
    }

    /// Escribe con respuesta si la característica lo admite; si no, sin respuesta.
    /// Devuelve `false` si el dispositivo no está conectado o no tiene esa característica.
    @discardableResult
    public func write(_ bytes: [UInt8], to id: UUID, characteristic: String) -> Bool {
        guard let p = peripherals[id], p.state == .connected, let c = characteristics[id]?[characteristic] else {
            return false
        }
        let type: CBCharacteristicWriteType = c.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(Data(bytes), for: c, type: type)
        return true
    }

    public func hasCharacteristic(_ characteristic: String, on id: UUID) -> Bool {
        characteristics[id]?[characteristic] != nil
    }

    private func peripheral(_ id: UUID) -> CBPeripheral? {
        if let p = peripherals[id] { return p }
        // Un dispositivo recordado de otra sesión: CoreBluetooth lo encuentra por su identificador.
        guard let p = central?.retrievePeripherals(withIdentifiers: [id]).first else { return nil }
        peripherals[id] = p
        return p
    }

    private func emit(_ event: BluetoothEvent) {
        onEvent?(event)
    }

    // MARK: Eventos de CoreBluetooth (siempre en el hilo principal)

    fileprivate func handleState(_ state: CBManagerState) {
        power =
            switch state {
            case .poweredOn: .on
            case .poweredOff: .off
            case .unauthorized: .unauthorized
            case .unsupported: .unsupported
            case .resetting: .resetting
            default: .unknown
            }
        emit(.power(power))
    }

    fileprivate func handleDiscovery(_ p: CBPeripheral, localName: String?, services: [String], rssi: Int) {
        peripherals[p.identifier] = p
        emit(.discovered(Advertisement(id: p.identifier, name: p.name ?? localName, services: services, rssi: rssi)))
    }

    fileprivate func handleConnect(_ p: CBPeripheral) {
        p.delegate = self
        characteristics[p.identifier] = [:]
        p.discoverServices(servicesOfInterest)
        emit(.connected(p.identifier))
    }

    fileprivate func handleDisconnect(_ p: CBPeripheral, error: Error?) {
        characteristics[p.identifier] = nil
        emit(.disconnected(p.identifier, error: error?.localizedDescription))
    }

    fileprivate func handleServices(_ p: CBPeripheral) {
        for s in p.services ?? [] {
            p.discoverCharacteristics(nil, for: s)
        }
    }

    fileprivate func handleCharacteristics(_ p: CBPeripheral, service: CBService) {
        let found = service.characteristics ?? []
        for c in found {
            characteristics[p.identifier, default: [:]][c.uuid.uuidString] = c
        }
        emit(.characteristics(p.identifier, service: service.uuid.uuidString, found.map(\.uuid.uuidString)))
    }
}

// MARK: - Delegados de CoreBluetooth
// CoreBluetooth llama en la cola principal (ver `init`), así que se puede asumir el MainActor.

extension BluetoothCentral: CBCentralManagerDelegate {
    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        MainActor.assumeIsolated { handleState(state) }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi: NSNumber
    ) {
        let rssiValue = rssi.intValue
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let services = ((advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map(\.uuidString)
        MainActor.assumeIsolated {
            handleDiscovery(peripheral, localName: localName, services: services, rssi: rssiValue)
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { handleConnect(peripheral) }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?
    ) {
        let id = peripheral.identifier
        let message = error?.localizedDescription
        MainActor.assumeIsolated { emit(.failedToConnect(id, error: message)) }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?
    ) {
        MainActor.assumeIsolated { handleDisconnect(peripheral, error: error) }
    }
}

extension BluetoothCentral: CBPeripheralDelegate {
    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil else { return }
        MainActor.assumeIsolated { handleServices(peripheral) }
    }

    nonisolated public func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?
    ) {
        guard error == nil else { return }
        MainActor.assumeIsolated { handleCharacteristics(peripheral, service: service) }
    }

    nonisolated public func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?
    ) {
        let id = peripheral.identifier
        let uuid = characteristic.uuid.uuidString
        let message = error?.localizedDescription
        MainActor.assumeIsolated {
            if let message {
                emit(.subscriptionFailed(id, characteristic: uuid, error: message))
            } else {
                emit(.subscribed(id, characteristic: uuid))
            }
        }
    }

    nonisolated public func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard error == nil else { return }
        let id = peripheral.identifier
        let uuid = characteristic.uuid.uuidString
        let bytes = [UInt8](characteristic.value ?? Data())
        MainActor.assumeIsolated { emit(.value(id, characteristic: uuid, bytes)) }
    }

    nonisolated public func peripheral(
        _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard let error else { return }
        let id = peripheral.identifier
        let uuid = characteristic.uuid.uuidString
        let message = error.localizedDescription
        MainActor.assumeIsolated { emit(.writeFailed(id, characteristic: uuid, error: message)) }
    }
}
