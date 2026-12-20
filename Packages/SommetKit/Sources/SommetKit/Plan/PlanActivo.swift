import Foundation

/// Una sesión del plan activo en su día, venga del plan de invierno o del motor.
public struct SesionDelDia: Identifiable, Equatable, Sendable {
    /// El día en que toca ahora (ya puesta al día) o, si está hecha, el día en que se hizo.
    public var fecha: Date
    /// Entreno de `Workout.library`; `nil` = salida en exterior (ver `nota`).
    public var workoutID: String?
    public var nota: String
    /// Estable por semana y sesión: identifica la sesión en el calendario de intervals.icu y al moverla
    /// de día («s5-Mié-z2-cadencias-60»).
    public var clave: String
    /// El día que tenía en el plan («Mié»), antes de moverla a mano o de ponerla al día.
    public var diaOriginal: String
    /// El día que tiene previsto: el del plan o el que se eligió a mano.
    public var prevista: Date
    /// Cuándo se hizo; `nil` = por hacer.
    public var hecha: Date?
    public var id: String { clave }

    public init(
        fecha: Date, workoutID: String?, nota: String, clave: String, diaOriginal: String, prevista: Date? = nil,
        hecha: Date? = nil
    ) {
        self.fecha = fecha
        self.workoutID = workoutID
        self.nota = nota
        self.clave = clave
        self.diaOriginal = diaOriginal
        self.prevista = prevista ?? fecha
        self.hecha = hecha
    }

    public var workout: Workout? { workoutID.flatMap { id in Workout.library.first { $0.id == id } } }
    public var estaHecha: Bool { hecha != nil }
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

    /// La sesión de ese día, por hacer o ya hecha (`nil` = descanso o fuera del plan).
    public func sesion(en dia: Date) -> SesionDelDia? {
        semana(en: dia)?.sesiones.first { calendario.isDate($0.fecha, inSameDayAs: dia) }
    }

    /// La primera sesión por hacer después de `dia` (en las dos semanas siguientes).
    public func siguiente(despuesDe dia: Date) -> SesionDelDia? {
        let manana = calendario.startOfDay(for: calendario.date(byAdding: .day, value: 1, to: dia) ?? dia)
        for n in 0..<14 {
            guard let d = calendario.date(byAdding: .day, value: n, to: manana) else { continue }
            if let s = sesion(en: d), !s.estaHecha { return s }
        }
        return nil
    }

    /// La siguiente sesión por hacer de la misma semana que `hoy`, si hoy no queda nada por hacer: la que
    /// se puede adelantar a hoy (al hacerla cuenta como hecha y su día queda libre).
    public func adelantable(hoy: Date) -> SesionDelDia? {
        if let s = sesion(en: hoy), !s.estaHecha { return nil }
        guard let s = siguiente(despuesDe: hoy),
            TrainingPlan.monday(onOrBefore: s.fecha, calendar: calendario)
                == TrainingPlan.monday(onOrBefore: hoy, calendar: calendario)
        else { return nil }
        return s
    }

    /// Días a los que se puede mover a mano una sesión de la semana de `hoy`: de hoy (o del lunes) al
    /// domingo, sin contar el que ya tiene.
    public func diasParaMover(_ sesion: SesionDelDia, hoy: Date) -> [Date] {
        let lunes = TrainingPlan.monday(onOrBefore: sesion.prevista, calendar: calendario)
        let desde = max(lunes, calendario.startOfDay(for: hoy))
        return (0..<7).compactMap { calendario.date(byAdding: .day, value: $0, to: lunes) }
            .filter { $0 >= desde && !calendario.isDate($0, inSameDayAs: sesion.fecha) }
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
            return SesionDelDia(
                fecha: dia, workoutID: s.workoutID, nota: s.note, clave: "s\(n)-\(s.id)", diaOriginal: s.originalDay)
        }
        let (alDia, ajustes) = ponerAlDia(sesiones, lunes: lunes, dias: nil)
        return SemanaDelPlan(
            fuente: .invierno, numero: n, lunes: lunes, titulo: semana.block, foco: semana.focus, sesiones: alDia,
            ajustes: ajustes, tssPrevisto: semana.plannedTSS)
    }

    private func semanaMotor(_ lunes: Date) -> SemanaDelPlan? {
        guard let inicio = inicioMotor else { return nil }
        let n = (calendario.dateComponents([.day], from: inicio, to: lunes).day ?? 0) / 7
        guard n >= 0 else { return nil }
        let motor = MotorPlan(configuracion: configuracion, calendario: calendario)
        let generada = motor.semana(n, inicio: lunes)
        // Las movidas a mano, con la misma clave que el invierno («s2-Mar-ss-2x20» → «Jue»).
        let sesiones = generada.sesiones.map { s -> SesionDelDia in
            let dia = TrainingPlan.day(of: s.fecha, calendar: calendario)
            let clave = "s\(n + 1)-\(dia)-\(s.workoutID)"
            let fecha =
                movidas[clave].flatMap { TrainingPlan.days.firstIndex(of: $0) }
                .flatMap { calendario.date(byAdding: .day, value: $0, to: lunes) } ?? s.fecha
            return SesionDelDia(fecha: fecha, workoutID: s.workoutID, nota: "", clave: clave, diaOriginal: dia)
        }.sorted { $0.fecha < $1.fecha }
        var (alDia, ajustes) = ponerAlDia(sesiones, lunes: lunes, dias: Set(generada.diasEntreno))
        // Las demás reglas, solo en la semana de hoy y sobre lo que queda por hacer.
        if let situacion, TrainingPlan.monday(onOrBefore: situacion.hoy, calendar: calendario) == lunes {
            var pendiente = generada
            pendiente.sesiones = alDia.filter { !$0.estaHecha }.compactMap { s in
                s.workoutID.map { SesionPlan(fecha: s.fecha, workoutID: $0) }
            }
            let (ajustada, mas) = ReglasPlan.ajustar(pendiente, situacion: situacion, calendario: calendario)
            for i in alDia.indices where !alDia[i].estaHecha {
                if let s = ajustada.sesiones.first(where: { calendario.isDate($0.fecha, inSameDayAs: alDia[i].fecha) })
                {
                    alDia[i].workoutID = s.workoutID
                }
            }
            ajustes += mas
        }
        let tss = alDia.compactMap { s in s.workoutID.map { SesionPlan(fecha: s.fecha, workoutID: $0).tss } }
            .reduce(0, +)
        return SemanaDelPlan(
            fuente: .motor, numero: n + 1, lunes: lunes, titulo: generada.nombre,
            foco: generada.descarga ? "Menos carga para asimilar lo hecho." : generada.bloque.foco, sesiones: alDia,
            ajustes: ajustes, tssPrevisto: Int(tss.rounded()))
    }

    /// Pone la semana al día con lo hecho (`PuestaAlDia`): sin situación, tal cual. Los ajustes, solo en
    /// la semana de hoy.
    private func ponerAlDia(
        _ sesiones: [SesionDelDia], lunes: Date, dias: Set<Int>?
    ) -> ([SesionDelDia], [AjustePlan]) {
        guard let situacion else { return (sesiones, []) }
        let piezas = sesiones.map { PuestaAlDia.Pieza(fecha: $0.fecha, workoutID: $0.workoutID) }
        let resultados = PuestaAlDia.calcular(
            piezas, lunes: lunes, hoy: situacion.hoy, situacion: situacion, dias: dias, calendario: calendario)
        var alDia: [SesionDelDia] = []
        for (s, r) in zip(sesiones, resultados) {
            var nueva = s
            nueva.fecha = r.fecha
            switch r.estado {
            case .pendiente: break
            case .hecha(let f): nueva.hecha = f
            case .soltada: continue
            }
            alDia.append(nueva)
        }
        alDia.sort { $0.fecha < $1.fecha }
        let deHoy = TrainingPlan.monday(onOrBefore: situacion.hoy, calendar: calendario) == lunes
        let ajustes = deHoy ? PuestaAlDia.ajustes(piezas, resultados, hoy: situacion.hoy, calendario: calendario) : []
        return (alDia, ajustes)
    }

    // MARK: Calendario de intervals.icu (F4.5)

    /// Las sesiones de `dias` días desde `desde`, cada una del plan que mande ese día y ya puestas al día.
    public func eventos(desde: Date, dias: Int = 7) -> [EventoPlan] {
        let primero = calendario.startOfDay(for: desde)
        var resultado: [EventoPlan] = []
        for n in 0..<dias {
            guard let dia = calendario.date(byAdding: .day, value: n, to: primero), let fuente = fuente(en: dia),
                let semana = semana(en: dia),
                let s = semana.sesiones.first(where: { calendario.isDate($0.fecha, inSameDayAs: dia) })
            else { continue }
            switch fuente {
            case .invierno:
                guard let movida = Self.invierno.week(semana.numero, moved: movidas),
                    let original = movida.sessions.first(where: { "s\(semana.numero)-\($0.id)" == s.clave })
                else { continue }
                resultado.append(Self.invierno.evento(original, semana: movida, dia: dia))
            case .motor:
                let w = s.workout.map(TrainingPlan.paraCalendario)
                var texto = "Semana \(semana.numero) · \(semana.titulo): \(semana.foco)"
                if let w { texto += "\n\n" + w.summary }
                resultado.append(
                    EventoPlan(
                        idExterno: "\(TrainingPlan.prefijoSommet)\(Self.idMotor)-\(s.clave)", fecha: dia,
                        nombre: w?.name ?? "Salida en exterior", descripcion: texto, workout: w,
                        segundos: w?.durationSeconds ?? 0, carga: w.map { Int($0.tss.rounded()) }))
            }
        }
        return resultado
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
