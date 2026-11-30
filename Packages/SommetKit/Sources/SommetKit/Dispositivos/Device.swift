import Foundation

/// Lo que cuenta un dispositivo (real o simulado) a quien lo gestiona.
public enum DeviceEvent: Equatable, Sendable {
    /// Hay enlace Bluetooth; aún se está preparando (servicios, suscripciones, saludo).
    case linked
    /// Listo para usar.
    case ready
    case disconnected(error: String?)
    case battery(percent: Int)
    case trainerData(IndoorBikeData)
    /// Novedades del control del rodillo (concedido, otra app lo tiene, perdido…).
    case control(FTMSController.Notice)
    case heartRate(HeartRateMeasurement)
    /// Botones pulsados ahora mismo en **este** mando (sin filtrar ecos).
    case buttons(ZwiftButton)
}

/// Un dispositivo. Cada tipo tiene una implementación real (CoreBluetooth, en `SommetBluetooth`)
/// y otra simulada (modo demo).
@MainActor
public protocol Device: AnyObject {
    var id: UUID { get }
    var name: String { get }
    var kind: DeviceKind { get }
    var onEvent: (@MainActor (DeviceEvent) -> Void)? { get set }
    /// Conecta, o deja la conexión pendiente hasta que el dispositivo aparezca.
    func connect()
    func disconnect()
}

@MainActor
public protocol TrainerDevice: Device {
    /// Lo que debe hacer el rodillo (ERG o SIM). El dispositivo pide el control si hace falta.
    func apply(_ target: TrainerTarget)
}

@MainActor
public protocol HeartRateDevice: Device {}

@MainActor
public protocol ControllerDevice: Device {}

/// Un dispositivo encontrado al escanear.
public struct DiscoveredDevice: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let kind: DeviceKind
    public let rssi: Int

    public init(id: UUID, name: String, kind: DeviceKind, rssi: Int) {
        self.id = id
        self.name = name
        self.kind = kind
        self.rssi = rssi
    }
}

/// De dónde salen los dispositivos: Bluetooth de verdad o simulados.
@MainActor
public protocol DeviceProvider: AnyObject {
    var onDiscovered: (@MainActor (DiscoveredDevice) -> Void)? { get set }
    func startScan()
    func stopScan()
    /// El dispositivo con ese identificador (siempre el mismo objeto). `nil` si no se sabe usar.
    func device(id: UUID, name: String, kind: DeviceKind) -> (any Device)?
}
