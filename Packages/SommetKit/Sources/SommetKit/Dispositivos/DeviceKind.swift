/// Qué tipo de aparato es un dispositivo Bluetooth descubierto.
public enum DeviceKind: String, Sendable, CaseIterable {
    case trainer
    case controller
    case heartRate
    case other

    /// Clasifica por los servicios que anuncia y, si no anuncia ninguno conocido, por el nombre.
    public init(name: String?, advertisedServices: [String]) {
        let services = Set(advertisedServices.map { $0.uppercased() })
        if services.contains(FTMSUUID.service) {
            self = .trainer
        } else if services.contains(ZwiftClickUUID.service) {
            self = .controller
        } else if services.contains(HeartRateUUID.service) {
            self = .heartRate
        } else {
            let lower = (name ?? "").lowercased()
            if lower.contains("zwift click") || lower.contains("zwift ride") {
                self = .controller
            } else if lower.hasPrefix("kickr") {
                self = .trainer
            } else {
                self = .other
            }
        }
    }

    /// Nombre para mostrar.
    public var displayName: String {
        switch self {
        case .trainer: "Rodillo"
        case .controller: "Mando"
        case .heartRate: "Pulsómetro"
        case .other: "Otro"
        }
    }
}

/// Pulsómetros Bluetooth estándar (servicio Heart Rate). El parser llega en F2.2.
public enum HeartRateUUID {
    public static let service = "180D"
    /// Heart Rate Measurement (notify).
    public static let measurement = "2A37"
}
