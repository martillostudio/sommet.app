import Foundation

/// La carga (TSS) de una sesión o salida en un instante.
public struct Carga: Equatable, Sendable {
    public var fecha: Date
    public var tss: Double

    public init(fecha: Date, tss: Double) {
        self.fecha = fecha
        self.tss = tss
    }
}

/// Forma física en un momento: CTL (forma, 42 días) y ATL (fatiga, 7 días).
public struct Forma: Equatable, Sendable {
    public var ctl: Double
    public var atl: Double
    /// Equilibrio: forma menos fatiga.
    public var tsb: Double { ctl - atl }

    public init(ctl: Double, atl: Double) {
        self.ctl = ctl
        self.atl = atl
    }
}

/// Un día de la serie de forma: la carga de ese día y cómo quedan CTL, ATL y TSB al acabarlo.
public struct DiaForma: Equatable, Sendable {
    public var fecha: Date
    public var tss: Double
    public var forma: Forma
    public var ctl: Double { forma.ctl }
    public var atl: Double { forma.atl }
    public var tsb: Double { forma.tsb }
    public var estado: EstadoForma { EstadoForma(tsb: tsb) }
}

/// En qué punto estás según el TSB (los tramos de intervals.icu).
public enum EstadoForma: String, Equatable, Sendable, CaseIterable {
    /// Más de 25: llevas tiempo descansando y se pierde forma.
    case transicion
    /// 5 a 25: descansado, buen momento para un test o una salida importante.
    case fresco
    /// −10 a 5.
    case neutro
    /// −30 a −10: cargando, la zona en la que se gana forma.
    case optimo
    /// Menos de −30: demasiada fatiga.
    case riesgoAlto

    public init(tsb: Double) {
        switch tsb {
        case 25...: self = .transicion
        case 5..<25: self = .fresco
        case -10..<5: self = .neutro
        case -30 ..< -10: self = .optimo
        default: self = .riesgoAlto
        }
    }

    /// Qué significa, en una frase.
    public var explicacion: String {
        switch self {
        case .transicion: "Llevas días descansando: empiezas a perder forma."
        case .fresco: "Descansado: buen momento para un test o una salida importante."
        case .neutro: "Ni cargado ni descansado."
        case .optimo: "Cargando: es la zona en la que se gana forma."
        case .riesgoAlto: "Mucha fatiga acumulada: toca suavizar unos días."
        }
    }

    public var nombre: String {
        switch self {
        case .transicion: "Transición"
        case .fresco: "Fresco"
        case .neutro: "Neutro"
        case .optimo: "Óptimo"
        case .riesgoAlto: "Riesgo alto"
        }
    }
}

/// CTL, ATL y TSB con medias exponenciales diarias, como intervals.icu:
/// `CTL(hoy) = CTL(ayer) · e^(−1/42) + TSS(hoy) · (1 − e^(−1/42))` (y lo mismo con 7 días para la ATL).
public enum CargaForma {
    public static let diasCTL = 42.0
    public static let diasATL = 7.0

    /// Un día por fecha de `desde` a `hasta` (ambos incluidos, en días del calendario). Las cargas de
    /// antes de `desde` cuentan para llegar al primer día; `inicial` es la forma de partida justo antes
    /// de la primera carga (o de `desde`, si no hay cargas antes).
    public static func serie(
        cargas: [Carga], desde: Date, hasta: Date, calendario: Calendar = .current,
        inicial: Forma = Forma(ctl: 0, atl: 0)
    ) -> [DiaForma] {
        let primerDia = calendario.startOfDay(for: desde)
        let ultimoDia = calendario.startOfDay(for: hasta)
        guard primerDia <= ultimoDia else { return [] }

        var porDia: [Date: Double] = [:]
        for c in cargas { porDia[calendario.startOfDay(for: c.fecha), default: 0] += c.tss }
        let inicio = min(primerDia, porDia.keys.min() ?? primerDia)

        let kCTL = 1 - exp(-1 / diasCTL)
        let kATL = 1 - exp(-1 / diasATL)
        var forma = inicial
        var serie: [DiaForma] = []
        var dia = inicio
        while dia <= ultimoDia {
            let tss = porDia[dia] ?? 0
            forma.ctl += (tss - forma.ctl) * kCTL
            forma.atl += (tss - forma.atl) * kATL
            if dia >= primerDia { serie.append(DiaForma(fecha: dia, tss: tss, forma: forma)) }
            guard let siguiente = calendario.date(byAdding: .day, value: 1, to: dia) else { break }
            dia = siguiente
        }
        return serie
    }
}

/// Una actividad de intervals.icu (lo que hace falta para la carga).
public struct ActividadExterna: Equatable, Sendable {
    public var id: String
    public var inicio: Date
    public var nombre: String
    public var tipo: String
    public var segundos: Double
    /// Carga que calculó intervals.icu (`icu_training_load`).
    public var carga: Double?
    /// `external_id`: las que subió SOMMET llevan «sommet-<id>».
    public var idExterno: String?

    public init(
        id: String, inicio: Date, nombre: String, tipo: String, segundos: Double, carga: Double?, idExterno: String?
    ) {
        self.id = id
        self.inicio = inicio
        self.nombre = nombre
        self.tipo = tipo
        self.segundos = segundos
        self.carga = carga
        self.idExterno = idExterno
    }

    /// Una actividad que empieza a menos de esto de una sesión de la app es esa misma sesión
    /// (subida por SOMMET, por taylor-zwift o llegada por Garmin Connect).
    public static let margenMismaSesion: TimeInterval = 5 * 60

    /// Las que son salidas de verdad fuera de la app: con carga, no subidas por SOMMET y sin una sesión
    /// de la app que empiece a la vez (así no se cuenta dos veces la misma carga).
    public static func exteriores(_ actividades: [ActividadExterna], iniciosSesiones: [Date]) -> [ActividadExterna] {
        actividades.filter { a in
            guard let carga = a.carga, carga > 0 else { return false }
            if a.idExterno?.hasPrefix("sommet-") == true { return false }
            return !iniciosSesiones.contains { abs($0.timeIntervalSince(a.inicio)) < margenMismaSesion }
        }
    }
}
