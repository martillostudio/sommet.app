import Foundation
import SommetKit

/// Lo que se manda de una sesión.
public struct DatosSubida: Equatable, Sendable {
    public let id: UUID
    public let nombre: String
    public let descripcion: String

    public init(id: UUID, nombre: String, descripcion: String) {
        self.id = id
        self.nombre = nombre
        self.descripcion = descripcion
    }
}

/// Si un conector se puede usar ahora.
public enum Disponibilidad: Equatable, Sendable {
    case listo
    /// No se puede usar; el motivo se enseña en Ajustes.
    case desactivado(String)
}

/// Por qué falló una subida.
public enum ErrorSubida: Error, Equatable, Sendable {
    case sinRed
    case claveIncorrecta
    /// El servidor falló (5xx) o pide esperar (429).
    case servidor(Int)
    /// El servidor no acepta el archivo (otro 4xx).
    case rechazada(Int, String)
    case noConectado

    /// Si la cola la reintenta sola.
    public var reintentable: Bool {
        switch self {
        case .sinRed, .servidor: true
        case .claveIncorrecta, .rechazada, .noConectado: false
        }
    }

    /// Qué pasa y qué hacer.
    public func mensaje(_ conector: Conector) -> String {
        let nombre = conector.nombre
        switch self {
        case .sinRed:
            return "Sin conexión. Se subirá sola a \(nombre) cuando vuelva la red."
        case .claveIncorrecta:
            return "\(nombre) no acepta la clave. Cópiala de nuevo en Ajustes → \(nombre)."
        case .servidor(let codigo):
            return "\(nombre) no responde (\(codigo)). Se volverá a intentar más tarde."
        case .rechazada(let codigo, let texto):
            return "\(nombre) no acepta la sesión (\(codigo)): \(texto.prefix(120)). Expórtala en .fit y súbela a mano."
        case .noConectado:
            return "\(nombre) no está conectado. Conéctalo en Ajustes."
        }
    }
}

extension Conector {
    public var nombre: String {
        switch self {
        case .intervals: "intervals.icu"
        case .strava: "Strava"
        case .garmin: "Garmin Connect"
        }
    }
}

/// Un servicio al que se suben las sesiones (en `.fit`).
@MainActor
public protocol ConectorSubida {
    var conector: Conector { get }
    var disponibilidad: Disponibilidad { get }
    /// Sube el `.fit` y devuelve el id de la actividad en el servicio.
    func subir(fit: Data, datos: DatosSubida) async throws -> String
}

/// Conectores definidos pero que hoy no se pueden usar (decisión del 23-nov).
public struct ConectorDesactivado: ConectorSubida {
    public let conector: Conector
    public let motivo: String

    public var disponibilidad: Disponibilidad { .desactivado(motivo) }

    public func subir(fit: Data, datos: DatosSubida) async throws -> String {
        throw ErrorSubida.noConectado
    }

    public static let strava = ConectorDesactivado(
        conector: .strava,
        motivo:
            "Strava exige una suscripción de pago del desarrollador para usar su API. De momento, exporta el .fit y súbelo a mano."
    )
    public static let garmin = ConectorDesactivado(
        conector: .garmin,
        motivo:
            "La API personal de Garmin Connect solo permite leer. intervals.icu ya trae tus salidas de Garmin; el .fit se puede importar a mano."
    )
}

/// Cuánto esperar antes de reintentar una subida fallida.
public struct PoliticaReintentos: Sendable {
    public var esperas: [Double] = [60, 300, 900, 3600]
    public var maximo: Double = 21_600
    /// A partir de aquí ya no se reintenta sola.
    public var maxIntentos = 20

    public init() {}

    /// Segundos de espera tras `intentos` intentos fallidos (empezando en 1).
    public func espera(intentos: Int) -> Double {
        let i = max(intentos, 1) - 1
        return i < esperas.count ? esperas[i] : maximo
    }
}
