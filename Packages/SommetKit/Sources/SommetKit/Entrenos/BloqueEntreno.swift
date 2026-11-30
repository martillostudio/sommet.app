/// Un tramo de un entreno estructurado. La potencia va en fracción del FTP (0,9 = 90 %);
/// si inicio y fin son distintos, es una rampa.
public struct BloqueEntreno: Codable, Equatable, Sendable {
    public enum Tipo: String, Codable, Sendable {
        case calentamiento
        case trabajo
        case recuperacion
        case enfriamiento
        case libre
    }

    public var tipo: Tipo
    public var segundos: Int
    public var potenciaInicio: Double
    public var potenciaFin: Double
    /// Cadencia objetivo (rpm), si la hay.
    public var cadencia: Int?

    public init(tipo: Tipo, segundos: Int, potenciaInicio: Double, potenciaFin: Double, cadencia: Int? = nil) {
        self.tipo = tipo
        self.segundos = segundos
        self.potenciaInicio = potenciaInicio
        self.potenciaFin = potenciaFin
        self.cadencia = cadencia
    }
}

/// Servicios a los que se sube una sesión.
public enum Conector: String, Codable, Sendable, CaseIterable {
    case intervals
    case strava
    case garmin
}
