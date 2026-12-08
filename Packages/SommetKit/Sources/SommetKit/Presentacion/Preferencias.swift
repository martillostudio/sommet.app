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
    /// Lunes en que empezó el plan; `nil` = aún no se ha dicho en qué semana estás.
    public var inicioPlan: Date? {
        didSet { defaults.set(inicioPlan?.timeIntervalSince1970, forKey: Clave.inicioPlan) }
    }
    /// Sesiones del plan movidas de día: «s1-Sáb-z2-90» → «Dom» (como en `taylor-zwift`).
    /// Lunes desde el que manda el motor de plan, si se pasó a él antes de acabar el invierno (F4.4).
    public var inicioMotor: Date? {
        didSet { defaults.set(inicioMotor?.timeIntervalSince1970, forKey: Clave.inicioMotor) }
    }
    public var sesionesMovidas: [String: String] {
        didSet { defaults.set(sesionesMovidas, forKey: Clave.movidas) }
    }
    /// Aviso con el entreno del día (notificación local).
    public var avisoDiario: Bool { didSet { defaults.set(avisoDiario, forKey: Clave.avisoDiario) } }
    /// Hora del aviso diario, en minutos desde medianoche (por defecto 8:00).
    public var minutoAviso: Int { didSet { defaults.set(minutoAviso, forKey: Clave.minutoAviso) } }
    /// Resumen de la semana el domingo por la tarde.
    public var resumenSemanal: Bool { didSet { defaults.set(resumenSemanal, forKey: Clave.resumen) } }
    /// Mandar los próximos 7 días del plan al calendario de intervals.icu (de ahí, al Edge). F4.5.
    public var planAlCalendario: Bool {
        didSet { defaults.set(planAlCalendario, forKey: Clave.planAlCalendario) }
    }
    /// Firma de lo último que se mandó al calendario (`EventoPlan.firma`): si no cambia, no se manda.
    public var firmaPlanCalendario: String? {
        didSet { defaults.set(firmaPlanCalendario, forKey: Clave.firmaPlan) }
    }
    /// Cómo nota el rodillo las marchas virtuales (mini-spike F3.3a).
    public var estrategiaMarchas: EstrategiaMarchas {
        didSet { defaults.set(estrategiaMarchas.rawValue, forKey: Clave.estrategia) }
    }
    /// Dientes del piñón del rodillo (el Kickr Core 2 trae el Zwift Cog).
    public var pinonRodillo: Int { didSet { defaults.set(pinonRodillo, forKey: Clave.pinonRodillo) } }
    /// El último modo de rodaje libre que se usó.
    public var modoLibre: ModoLibre {
        didSet { defaults.set(try? JSONEncoder().encode(modoLibre), forKey: Clave.modoLibre) }
    }

    /// Piñón del rodillo por defecto. Por confirmar con el Zwift Cog del Kickr Core 2.
    public static let pinonRodilloPorDefecto = 14

    @ObservationIgnored private let defaults: UserDefaults

    private enum Clave {
        static let tema = "tema"
        static let estacion = "estacionFijada"
        static let mapa = "mapaBotones"
        static let demo = "modoDemo"
        static let primera = "primeraConfiguracionHecha"
        static let sonidos = "sonidos"
        static let inicioPlan = "inicioPlan"
        static let movidas = "sesionesMovidas"
        static let inicioMotor = "inicioMotor"
        static let avisoDiario = "avisoDiario"
        static let minutoAviso = "minutoAviso"
        static let resumen = "resumenSemanal"
        static let estrategia = "estrategiaMarchas"
        static let pinonRodillo = "pinonRodillo"
        static let modoLibre = "modoLibre"
        static let planAlCalendario = "planAlCalendario"
        static let firmaPlan = "firmaPlanCalendario"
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
        inicioPlan = (defaults.object(forKey: Clave.inicioPlan) as? Double).map(Date.init(timeIntervalSince1970:))
        inicioMotor = (defaults.object(forKey: Clave.inicioMotor) as? Double).map(Date.init(timeIntervalSince1970:))
        sesionesMovidas = defaults.dictionary(forKey: Clave.movidas) as? [String: String] ?? [:]
        avisoDiario = defaults.bool(forKey: Clave.avisoDiario)
        minutoAviso = defaults.object(forKey: Clave.minutoAviso) as? Int ?? 8 * 60
        resumenSemanal = defaults.bool(forKey: Clave.resumen)
        planAlCalendario = defaults.bool(forKey: Clave.planAlCalendario)
        firmaPlanCalendario = defaults.string(forKey: Clave.firmaPlan)
        estrategiaMarchas =
            defaults.string(forKey: Clave.estrategia).flatMap(EstrategiaMarchas.init(rawValue:))
            ?? .pendienteEquivalente
        pinonRodillo = defaults.object(forKey: Clave.pinonRodillo) as? Int ?? Self.pinonRodilloPorDefecto
        modoLibre =
            defaults.data(forKey: Clave.modoLibre).flatMap { try? JSONDecoder().decode(ModoLibre.self, from: $0) }
            ?? .porDefecto
    }
}
