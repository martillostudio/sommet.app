import Foundation

/// Un dispositivo emparejado: se conecta solo al abrir la app.
public struct RememberedDevice: Codable, Equatable, Sendable {
    /// Identificador de CoreBluetooth (estable en este Mac/iPad/iPhone).
    public let id: UUID
    public let name: String
    public let kind: DeviceKind

    public init(id: UUID, name: String, kind: DeviceKind) {
        self.id = id
        self.name = name
        self.kind = kind
    }
}

/// Dónde se guardan los dispositivos recordados (en la app, `SwiftDataDeviceMemory`).
@MainActor
public protocol DeviceMemory: AnyObject {
    func load() -> [RememberedDevice]
    func save(_ devices: [RememberedDevice])
}

/// Para tests y modo demo.
@MainActor
public final class InMemoryDeviceMemory: DeviceMemory {
    private var devices: [RememberedDevice]

    public init(_ devices: [RememberedDevice] = []) {
        self.devices = devices
    }

    public func load() -> [RememberedDevice] { devices }
    public func save(_ devices: [RememberedDevice]) { self.devices = devices }
}
