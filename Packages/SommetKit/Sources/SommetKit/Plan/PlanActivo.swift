import Foundation

/// Una sesión del plan activo en su día, venga del plan de invierno o del motor.
public struct SesionDelDia: Identifiable, Equatable, Sendable {
    public var fecha: Date
    /// Entreno de `Workout.library`; `nil` = salida en exterior (ver `nota`).
    public var workoutID: String?
    public var nota: String
    /// Estable por semana y sesión: identifica la sesión en el calendario de intervals.icu.
    public var clave: String
    public var id: String { clave }

    public var workout: Workout? { workoutID.flatMap { id in Workout.library.first { $0.id == id } } }
}

/// Una semana del plan activo, lista para enseñar.
public struct SemanaDelPlan: Equatable, Sendable {
    public enum Fuente: Equatable, Sendable { case invierno, motor }

    public var fuente: Fuente
    /// 1 = la primera semana de su plan.
    public var numero: Int
    public var lunes: Date
    /// «Base 1», «Umbral · semana 2 de 3», «Descarga».
    public var titulo: String
    public var foco: String
    public var sesiones: [SesionDelDia]
    /// Lo que han cambiado las reglas esta semana, con su porqué (solo en la semana de hoy, con el motor).
    public var ajustes: [AjustePlan]
    public var tssPrevisto: Int
}

/// El plan que manda (F4.4): el de invierno mientras dura y, al acabar (o desde el lunes que se elija),
/// el motor de plan con sus reglas. Hoy, Plan, los avisos y el calendario de intervals.icu lo leen de aquí.
public struct PlanActivo: Sendable {
    public typealias Fuente = SemanaDelPlan.Fuente

    /// Lunes de la semana 1 del plan de invierno.
    public let inicioInvierno: Date?
    public let movidas: [String: String]
    /// Lunes en que empieza el motor: el elegido o, si no, el siguiente al fin del invierno.
    public let inicioMotor: Date?
    public let configuracion: ConfiguracionPlan
    /// Lo que ha pasado y cómo estás: con ella, las reglas ajustan la semana de `situacion.hoy`.
    public let situacion: SituacionPlan?
    public let calendario: Calendar
    /// Quién manda hoy.
    public let fuente: Fuente

    static let invierno = TrainingPlan.winter
    /// Id del motor en el calendario de intervals.icu.
    public static let idMotor = "motor"

    /// `nil` si no hay ni plan de invierno empezado ni fecha del motor.
    public static func elegir(
        inicioInvierno: Date?, movidas: [String: String] = [:], inicioMotor: Date?, hoy: Date,
        situacion: SituacionPlan? = nil, configuracion: ConfiguracionPlan = ConfiguracionPlan(),
        calendario: Calendar = .current
    ) -> PlanActivo? {
        let lunesInvierno = inicioInvierno.map { TrainingPlan.monday(onOrBefore: $0, calendar: calendario) }
        let fin = lunesInvierno.flatMap {
            calendario.date(byAdding: .day, value: 7 * invierno.weeks.count, to: $0)
        }
        let motor = inicioMotor.map { TrainingPlan.monday(onOrBefore: $0, calendar: calendario) } ?? fin
        guard lunesInvierno != nil || motor != nil else { return nil }
        let manda: Fuente = motor.map { hoy >= $0 } ?? false ? .motor : .invierno
        return PlanActivo(
            inicioInvierno: lunesInvierno, movidas: movidas, inicioMotor: motor, configuracion: configuracion,
            situacion: situacion, calendario: calendario, fuente: manda)
    }

    /// Lunes en que acabaría el plan de invierno (el siguiente a su última semana).
    public var finInvierno: Date? {
        inicioInvierno.flatMap { calendario.date(byAdding: .day, value: 7 * Self.invierno.weeks.count, to: $0) }
    }

    /// Lunes de la semana 1 del plan que manda.
    public var inicio: Date? { fuente == .motor ? inicioMotor : inicioInvierno }

    /// Nombre del plan que manda.
    public var nombre: String { fuente == .motor ? "Plan de SOMMET" : Self.invierno.name }

    /// Todas las semanas del plan de invierno (para su calendario de píxeles).
    public var semanas: [PlanWeek] { Self.invierno.weeks }

    // MARK: Semanas y días

    /// Quién manda el día `fecha`.
    func fuente(en fecha: Date) -> Fuente? {
        if let m = inicioMotor, fecha >= m { return .motor }
        guard let i = inicioInvierno, fecha >= i, let fin = finInvierno, fecha < fin else { return nil }
        return .invierno
    }

    /// La semana que contiene `fecha`.
    public func semana(en fecha: Date) -> SemanaDelPlan? {
        let lunes = TrainingPlan.monday(onOrBefore: fecha, calendar: calendario)
        switch fuente(en: lunes) ?? fuente(en: fecha) {
        case .invierno: return semanaInvierno(lunes)
        case .motor: return semanaMotor(lunes)
        case nil: return nil
        }
    }

    /// La sesión de ese día (`nil` = descanso o fuera del plan).
    public func sesion(en dia: Date) -> SesionDelDia? {
        semana(en: dia)?.sesiones.first { calendario.isDate($0.fecha, inSameDayAs: dia) }
    }

    /// La primera sesión después de `dia` (en las dos semanas siguientes).
    public func siguiente(despuesDe dia: Date) -> SesionDelDia? {
        let manana = calendario.startOfDay(for: calendario.date(byAdding: .day, value: 1, to: dia) ?? dia)
        for n in 0..<14 {
            guard let d = calendario.date(byAdding: .day, value: n, to: manana) else { continue }
            if let s = sesion(en: d) { return s }
        }
        return nil
    }

    private func semanaInvierno(_ lunes: Date) -> SemanaDelPlan? {
        guard let inicio = inicioInvierno,
            let n = Self.invierno.weekNumber(on: lunes, start: inicio, calendar: calendario),
            let semana = Self.invierno.week(n, moved: movidas)
        else { return nil }
        let sesiones = semana.sessions.compactMap { s -> SesionDelDia? in
            guard let i = TrainingPlan.days.firstIndex(of: s.day),
                let dia = calendario.date(byAdding: .day, value: i, to: lunes)
            else { return nil }
            return SesionDelDia(fecha: dia, workoutID: s.workoutID, nota: s.note, clave: "s\(n)-\(s.id)")
        }
        return SemanaDelPlan(
            fuente: .invierno, numero: n, lunes: lunes, titulo: semana.block, foco: semana.focus, sesiones: sesiones,
            ajustes: [], tssPrevisto: semana.plannedTSS)
    }

    private func semanaMotor(_ lunes: Date) -> SemanaDelPlan? {
        guard let inicio = inicioMotor else { return nil }
        let n = (calendario.dateComponents([.day], from: inicio, to: lunes).day ?? 0) / 7
        guard n >= 0 else { return nil }
        let motor = MotorPlan(configuracion: configuracion, calendario: calendario)
        var semana = motor.semana(n, inicio: lunes)
        var ajustes: [AjustePlan] = []
        if let situacion, TrainingPlan.monday(onOrBefore: situacion.hoy, calendar: calendario) == lunes {
            (semana, ajustes) = ReglasPlan.ajustar(semana, situacion: situacion, calendario: calendario)
        }
        let sesiones = semana.sesiones.map { s in
            let dia = TrainingPlan.day(of: s.fecha, calendar: calendario)
            return SesionDelDia(
                fecha: s.fecha, workoutID: s.workoutID, nota: "", clave: "s\(n + 1)-\(dia)-\(s.workoutID)")
        }
        return SemanaDelPlan(
            fuente: .motor, numero: n + 1, lunes: lunes, titulo: semana.nombre,
            foco: semana.descarga ? "Menos carga para asimilar lo hecho." : semana.bloque.foco, sesiones: sesiones,
            ajustes: ajustes, tssPrevisto: Int(semana.tss.rounded()))
    }

    // MARK: Calendario de intervals.icu (F4.5)

    /// Las sesiones de `dias` días desde `desde`, cada una del plan que mande ese día.
    public func eventos(desde: Date, dias: Int = 7) -> [EventoPlan] {
        let primero = calendario.startOfDay(for: desde)
        var resultado: [EventoPlan] = []
        if let inicio = inicioInvierno {
            resultado += Self.invierno.eventos(
                inicio: inicio, movidas: movidas, desde: primero, dias: dias, calendario: calendario
            ).filter { fuente(en: $0.fecha) == .invierno }
        }
        for n in 0..<dias {
            guard let dia = calendario.date(byAdding: .day, value: n, to: primero), fuente(en: dia) == .motor,
                let semana = semana(en: dia),
                let s = semana.sesiones.first(where: { calendario.isDate($0.fecha, inSameDayAs: dia) })
            else { continue }
            let w = s.workout.map(TrainingPlan.paraCalendario)
            var texto = "Semana \(semana.numero) · \(semana.titulo): \(semana.foco)"
            if let w { texto += "\n\n" + w.summary }
            resultado.append(
                EventoPlan(
                    idExterno: "\(TrainingPlan.prefijoSommet)\(Self.idMotor)-\(s.clave)", fecha: s.fecha,
                    nombre: w?.name ?? "Salida en exterior", descripcion: texto, workout: w,
                    segundos: w?.durationSeconds ?? 0, carga: w.map { Int($0.tss.rounded()) }))
        }
        return resultado.sorted { $0.fecha < $1.fecha }
    }
}

extension BloquePlan {
    /// Para qué sirve el bloque, en una frase.
    public var foco: String {
        switch self {
        case .base: "Fondo en Z2 y tempo: la base para todo lo demás."
        case .umbral: "Sweet spot y umbral: subir el FTP."
        case .fuerza: "Fuerza a cadencia baja para las subidas, con sweet spot."
        case .vo2: "VO2max: series cortas y duras para subir el techo."
        }
    }
}
