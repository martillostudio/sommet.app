import Foundation
import Observation

/// Tema de la app.
public enum Tema: String, CaseIterable, Codable, Sendable {
    case auto
    case dia
    case noche

    public var nombre: String {
        switch self {
        case .auto: "Automático"
        case .dia: "Día"
        case .noche: "Noche"
        }
    }
}

/// Preferencias de la app en este dispositivo (no son secretos ni datos de entreno).
@MainActor
@Observable
public final class Preferencias {
    public var tema: Tema { didSet { defaults.set(tema.rawValue, forKey: Clave.tema) } }
    /// Estación fijada a mano; `nil` = la de la fecha.
    public var estacionFijada: Estacion? {
        didSet { defaults.set(estacionFijada?.rawValue, forKey: Clave.estacion) }
    }
    public var mapaBotones: MapaBotones {
        didSet { defaults.set(try? JSONEncoder().encode(mapaBotones), forKey: Clave.mapa) }
    }
    public var modoDemo: Bool { didSet { defaults.set(modoDemo, forKey: Clave.demo) } }
    public var primeraConfiguracionHecha: Bool {
        didSet { defaults.set(primeraConfiguracionHecha, forKey: Clave.primera) }
    }
    /// Cuenta atrás y avisos sonoros durante el rodaje.
    public var sonidos: Bool { didSet { defaults.set(sonidos, forKey: Clave.sonidos) } }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Clave {
        static let tema = "tema"
        static let estacion = "estacionFijada"
        static let mapa = "mapaBotones"
        static let demo = "modoDemo"
        static let primera = "primeraConfiguracionHecha"
        static let sonidos = "sonidos"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tema = defaults.string(forKey: Clave.tema).flatMap(Tema.init(rawValue:)) ?? .auto
        estacionFijada = defaults.string(forKey: Clave.estacion).flatMap(Estacion.init(rawValue:))
        mapaBotones =
            defaults.data(forKey: Clave.mapa).flatMap { try? JSONDecoder().decode(MapaBotones.self, from: $0) }
            ?? .porDefecto
        modoDemo = defaults.bool(forKey: Clave.demo)
        primeraConfiguracionHecha = defaults.bool(forKey: Clave.primera)
        sonidos = defaults.object(forKey: Clave.sonidos) as? Bool ?? true
    }
}
