import Foundation

/// Lo duro que es un entreno, para repartir la semana (nunca dos días duros seguidos).
public enum IntensidadPlan: Int, Comparable, Sendable {
    case suave, moderada, dura

    public static func < (a: IntensidadPlan, b: IntensidadPlan) -> Bool { a.rawValue < b.rawValue }

    /// Por entreno de la biblioteca (no por categoría: el Z2 con fuerza es moderado, no duro).
    public static func de(_ workoutID: String) -> IntensidadPlan {
        if workoutID.hasPrefix("z2-fuerza") || workoutID == "tempo-3x10" || workoutID == "z2-120-tempo" {
            return .moderada
        }
        if workoutID.hasPrefix("z2-") || workoutID.hasPrefix("recuperacion") { return .suave }
        return .dura
    }
}

/// Los bloques del plan, en el orden en que se repiten (plan continuo, sin fecha objetivo).
public enum BloquePlan: String, CaseIterable, Sendable {
    case base, umbral, fuerza, vo2

    public var nombre: String {
        switch self {
        case .base: "Base"
        case .umbral: "Umbral"
        case .fuerza: "Fuerza"
        case .vo2: "VO2max"
        }
    }

    /// Entrenos de calidad de cada semana de carga (3 semanas; la 4.ª es de descarga).
    var calidad: [[String]] {
        switch self {
        case .base: [["tempo-3x10"], ["tempo-3x10"], ["ss-3x15"]]
        case .umbral: [["ss-3x15", "tempo-3x10"], ["ss-2x20", "ss-3x15"], ["umbral-3x12", "ss-2x20"]]
        case .fuerza: [["fuerza-4x8", "ss-3x15"], ["fuerza-5x5", "ss-2x20"], ["fuerza-5x5", "umbral-3x12"]]
        case .vo2: [["vo2-5x3", "ss-2x20"], ["vo2-4x4", "umbral-3x12"], ["vo2-30-15", "over-unders"]]
        }
    }
}

/// Una sesión del plan en su día.
public struct SesionPlan: Equatable, Sendable {
    public var fecha: Date
    public var workoutID: String

    public init(fecha: Date, workoutID: String) {
        self.fecha = fecha
        self.workoutID = workoutID
    }

    public var workout: Workout? { Workout.library.first { $0.id == workoutID } }
    public var intensidad: IntensidadPlan { IntensidadPlan.de(workoutID) }
    /// Carga prevista; los tests de FTP no cuentan (su TSS supone llegar al final de la rampa).
    public var tss: Double { workout.map { $0.ftpTest == nil ? $0.tss : 0 } ?? 0 }
}

/// Una semana del plan (de lunes a domingo).
public struct SemanaPlanificada: Equatable, Sendable {
    /// 0 = la primera semana del plan.
    public var numero: Int
    /// Lunes de la semana (inicio del día).
    public var inicio: Date
    public var bloque: BloquePlan
    /// 0, 1, 2 = carga; 3 = descarga.
    public var semanaEnBloque: Int
    public var sesiones: [SesionPlan]
    /// Días en que se puede entrenar (`Calendar.weekday`), para recolocar sesiones.
    public var diasEntreno: [Int] = [2, 3, 4, 5, 6]

    public var descarga: Bool { semanaEnBloque == MotorPlan.semanasPorBloque - 1 }
    public var tss: Double { sesiones.reduce(0) { $0 + $1.tss } }
    public var nombre: String {
        descarga ? "Descarga" : "\(bloque.nombre) · semana \(semanaEnBloque + 1) de \(MotorPlan.semanasPorBloque - 1)"
    }
}

/// Lo que decide el usuario del plan.
public struct ConfiguracionPlan: Equatable, Sendable {
    /// Sesiones por semana (3 a 5).
    public var sesiones: Int
    /// Días en que se puede entrenar, como `Calendar.weekday` (1 = domingo, 2 = lunes … 7 = sábado).
    /// Por defecto de lunes a viernes: el fin de semana queda libre para salir.
    public var dias: [Int]

    public init(sesiones: Int = 4, dias: [Int] = [2, 3, 4, 5, 6]) {
        self.sesiones = min(max(sesiones, 3), 5)
        self.dias = dias.sorted()
    }
}

/// Genera las semanas del plan: bloques de 4 semanas (3 de carga y 1 de descarga) que se repiten
/// (base → umbral → fuerza → VO2max → base…), con las reglas de reparto del plan:
/// nunca dos días duros seguidos, nada por debajo de 60' salvo la recuperación (y el test de rampa),
/// la carga de una semana no sube más de un 10 % sobre la anterior y un test de FTP al empezar cada
/// bloque (cada 4 semanas).
public struct MotorPlan: Sendable {
    public static let semanasPorBloque = 4
    /// Máximo que sube la carga de una semana de carga sobre la anterior.
    public static let subidaMaxima = 0.10
    /// Entrenos suaves para rellenar, en orden de preferencia.
    static let suaves = ["z2-cadencias-60", "z2-60", "z2-fuerza-75", "z2-cambios-60", "z2-90"]
    static let descarga = ["z2-60", "recuperacion-30", "z2-cadencias-60", "z2-cambios-60"]
    /// Más cortos para bajar la carga si sube demasiado.
    static let acortar = ["z2-90": "z2-60", "z2-fuerza-75": "z2-60", "z2-120": "z2-90"]
    /// Si acortar no basta, una sesión de calidad más llevadera del mismo tipo.
    static let rebajar = [
        "ss-3x15": "ss-2x20", "umbral-3x12": "ss-2x20", "over-unders": "umbral-3x12", "ss-2x20": "tempo-3x10",
        "fuerza-4x8": "fuerza-5x5", "vo2-5x3": "vo2-4x4", "vo2-4x4": "vo2-30-30", "vo2-30-15": "vo2-30-30",
    ]

    public let configuracion: ConfiguracionPlan
    public let calendario: Calendar

    public init(configuracion: ConfiguracionPlan = ConfiguracionPlan(), calendario: Calendar = .current) {
        self.configuracion = configuracion
        self.calendario = calendario
    }

    /// La semana `numero` del plan, que empieza el lunes `inicio`.
    public func semana(_ numero: Int, inicio: Date) -> SemanaPlanificada {
        // Se generan en orden desde la primera: el tope de carga depende de las anteriores.
        var anteriores: [SemanaPlanificada] = []
        for n in 0...max(numero, 0) {
            anteriores.append(generar(n, inicio: inicio, anteriores: anteriores))
        }
        return anteriores[anteriores.count - 1]
    }

    private func generar(_ numero: Int, inicio: Date, anteriores: [SemanaPlanificada]) -> SemanaPlanificada {
        let bloques = BloquePlan.allCases
        let bloque = bloques[(numero / Self.semanasPorBloque) % bloques.count]
        let enBloque = numero % Self.semanasPorBloque
        let lunes = calendario.startOfDay(for: inicio)
        var semana = SemanaPlanificada(
            numero: numero, inicio: lunes, bloque: bloque, semanaEnBloque: enBloque, sesiones: [],
            diasEntreno: configuracion.dias)
        semana.sesiones = colocar(entrenos(numero: numero, bloque: bloque, enBloque: enBloque), lunes: lunes)

        // La carga no sube más de un 10 % sobre la de las dos últimas semanas de carga (la mayor: así
        // una semana con test, que cuenta poco, no deja la siguiente sin margen).
        let referencia = anteriores.filter { !$0.descarga }.suffix(2).map(\.tss).max()
        if !semana.descarga, let referencia, referencia > 0 {
            semana.sesiones = limitar(semana.sesiones, tope: referencia * (1 + Self.subidaMaxima))
        }
        return semana
    }

    /// Qué entrenos tocan (sin día todavía).
    private func entrenos(numero: Int, bloque: BloquePlan, enBloque: Int) -> [String] {
        let n = configuracion.sesiones
        if enBloque == Self.semanasPorBloque - 1 {
            return Array(Self.descarga.prefix(max(3, n - 1)))
        }
        var calidad = bloque.calidad[enBloque]
        // Test de FTP al empezar cada bloque, en el sitio de la primera sesión de calidad.
        if enBloque == 0, numero > 0 { calidad[0] = "test-rampa" }
        let suaves = Self.suaves.filter { !calidad.contains($0) }
        return Array((calidad + suaves).prefix(n))
    }

    /// Reparte los entrenos por los días: primero los duros, separados; luego el resto.
    private func colocar(_ ids: [String], lunes: Date) -> [SesionPlan] {
        let dias = configuracion.dias.compactMap { dia(weekday: $0, lunes: lunes) }
        let duros = ids.filter { IntensidadPlan.de($0) == .dura }
        let resto = ids.filter { IntensidadPlan.de($0) != .dura }
        var ocupado: [Date: String] = [:]

        // Duros: empezando por el segundo día disponible, sin dos seguidos.
        let orden = Array(dias.dropFirst()) + dias.prefix(1)
        for id in duros {
            guard
                let d = orden.first(where: { d in
                    ocupado[d] == nil
                        && !ocupado.contains { o, w in
                            IntensidadPlan.de(w) == .dura
                                && abs(calendario.dateComponents([.day], from: o, to: d).day ?? 9) == 1
                        }
                })
            else { continue }  // no cabe sin juntar dos duros: se suelta
            ocupado[d] = id
        }
        // Resto: el primer día libre, en orden.
        for id in resto {
            guard let d = dias.first(where: { ocupado[$0] == nil }) else { break }
            ocupado[d] = id
        }
        return ocupado.map { SesionPlan(fecha: $0.key, workoutID: $0.value) }.sorted { $0.fecha < $1.fecha }
    }

    /// Acorta los suaves más largos y, si no basta, rebaja la sesión de calidad más cargada, hasta que
    /// la carga quede por debajo del tope (o no se pueda más).
    private func limitar(_ sesiones: [SesionPlan], tope: Double) -> [SesionPlan] {
        var s = sesiones
        while s.reduce(0, { $0 + $1.tss }) > tope {
            let cambio = [Self.acortar, Self.rebajar].lazy.compactMap { mapa -> (Int, String)? in
                let candidatos = s.indices.filter { mapa[s[$0].workoutID] != nil }
                guard let i = candidatos.max(by: { s[$0].tss < s[$1].tss }), let otro = mapa[s[i].workoutID] else {
                    return nil
                }
                return (i, otro)
            }.first
            guard let (i, otro) = cambio else { break }
            s[i].workoutID = otro
        }
        return s
    }

    /// El día de la semana del lunes `lunes` con ese `weekday` (2 = lunes … 1 = domingo).
    func dia(weekday: Int, lunes: Date) -> Date? {
        let desplazamiento = (weekday + 5) % 7  // lunes 0 … domingo 6
        return calendario.date(byAdding: .day, value: desplazamiento, to: lunes)
    }
}
