import Foundation

/// Una sesión del plan: un entreno de la biblioteca o una salida en exterior.
public struct PlanSession: Identifiable, Equatable, Sendable {
    /// «Mar-tempo-3x10». Junto con la semana («s3-Mar-tempo-3x10») identifica la sesión al moverla.
    public var id: String { "\(originalDay)-\(workoutID ?? note)" }
    /// «Mar», «Jue», «Sáb»… (el día en que toca, ya movida si se movió).
    public var day: String
    /// El día que tenía en el plan original.
    public let originalDay: String
    /// Entreno de `Workout.library`; `nil` = salida en exterior o libre (ver `note`).
    public var workoutID: String?
    public var note: String

    public init(_ day: String, _ workoutID: String?, _ note: String = "") {
        self.day = day
        originalDay = day
        self.workoutID = workoutID
        self.note = note
    }

    public var workout: Workout? {
        workoutID.flatMap { id in Workout.library.first { $0.id == id } }
    }

    public var moved: Bool { day != originalDay }
}

public struct PlanWeek: Identifiable, Equatable, Sendable {
    public var number: Int
    public var block: String
    public var focus: String
    public var sessions: [PlanSession]
    public var id: Int { number }

    /// Semana de descarga (menos carga para asimilar).
    public var isRecovery: Bool { block.hasPrefix("Descarga") }

    /// TSS previsto de los entrenos del rodillo (sin contar las salidas en exterior).
    public var plannedTSS: Int {
        Int(sessions.compactMap(\.workout).filter { $0.ftpTest == nil }.reduce(0) { $0 + $1.tss }.rounded())
    }

    public var plannedSeconds: Int {
        sessions.compactMap(\.workout).reduce(0) { $0 + $1.durationSeconds }
    }
}

/// Lo que toca un día concreto.
public struct PlanDelDia: Equatable, Sendable {
    public var week: PlanWeek
    /// «Lun»…«Dom».
    public var day: String
    /// Sesión de ese día (`nil` = descanso).
    public var session: PlanSession?
    /// La siguiente sesión de la semana (para los días de descanso).
    public var next: PlanSession?
}

/// Plan fijo por semanas (el de `taylor-zwift`). El motor de plan adaptativo llega en la Fase 4;
/// hasta entonces la app sigue este plan tal cual, con las sesiones que se hayan movido de día.
public struct TrainingPlan: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var weeks: [PlanWeek]

    /// Días de la semana en orden, como se escriben en el plan.
    public static let days = ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"]

    /// «Lun»…«Dom» de una fecha.
    public static func day(of date: Date, calendar: Calendar = .current) -> String {
        let weekday = calendar.component(.weekday, from: date)  // 1 = domingo
        return days[(weekday + 5) % 7]
    }

    /// Semana del plan (1…) que toca en `date` si empezó el lunes `start`. `nil` si aún no ha
    /// empezado o ya ha terminado.
    public func weekNumber(on date: Date, start: Date, calendar: Calendar = .current) -> Int? {
        let lunes = Self.monday(onOrBefore: start, calendar: calendar)
        let days = calendar.dateComponents([.day], from: lunes, to: calendar.startOfDay(for: date)).day ?? 0
        guard days >= 0 else { return nil }
        let n = days / 7 + 1
        return n <= weeks.count ? n : nil
    }

    /// La semana `number` con las sesiones movidas de día. `moved` va de «s1-Sáb-z2-90» (semana y
    /// sesión original) al día nuevo («Dom»), como lo guardaba `taylor-zwift`.
    public func week(_ number: Int, moved: [String: String] = [:]) -> PlanWeek? {
        guard var week = weeks.first(where: { $0.number == number }) else { return nil }
        for i in week.sessions.indices {
            if let day = moved["s\(number)-\(week.sessions[i].id)"], Self.days.contains(day) {
                week.sessions[i].day = day
            }
        }
        week.sessions.sort { Self.days.firstIndex(of: $0.day) ?? 0 < Self.days.firstIndex(of: $1.day) ?? 0 }
        return week
    }

    /// Lo que toca en `date`. `nil` si el plan aún no ha empezado o ya ha terminado.
    public func plan(
        on date: Date, start: Date, moved: [String: String] = [:], calendar: Calendar = .current
    ) -> PlanDelDia? {
        guard let n = weekNumber(on: date, start: start, calendar: calendar), let week = week(n, moved: moved)
        else { return nil }
        let day = Self.day(of: date, calendar: calendar)
        let order = Self.days.firstIndex(of: day) ?? 0
        let session = week.sessions.first { $0.day == day }
        let next = week.sessions.first { (Self.days.firstIndex(of: $0.day) ?? 0) > order }
        return PlanDelDia(week: week, day: day, session: session, next: next)
    }

    /// El lunes de la semana de `date` (el mismo día si ya es lunes).
    public static func monday(onOrBefore date: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: start)  // 1 = domingo, 2 = lunes
        let back = (weekday + 5) % 7  // días desde el lunes
        return calendar.date(byAdding: .day, value: -back, to: start) ?? start
    }

    /// Inicio del plan para que `date` caiga en la semana `week`.
    public static func start(forWeek week: Int, on date: Date, calendar: Calendar = .current) -> Date {
        let lunes = monday(onOrBefore: date, calendar: calendar)
        return calendar.date(byAdding: .day, value: -7 * (week - 1), to: lunes) ?? lunes
    }
}

extension TrainingPlan {
    /// Plan de invierno de 16 semanas en el rodillo (el de `taylor-zwift`, mismos ids de entrenos).
    /// Semanas 1 y 2 de 3 sesiones; desde la 3, cuatro días: martes (calidad), miércoles (Z2 con
    /// juegos de cadencia o cambios de ritmo), viernes (calidad o fuerza) y domingo (la larga).
    /// Bloques de 3 semanas de carga + 1 de descarga, con test de FTP en las descargas 1, 2 y 4.
    public static let winter = TrainingPlan(
        id: "invierno-16",
        name: "Invierno en el rodillo (16 semanas)",
        summary:
            "Mantener y mejorar la forma en invierno para llegar a la primavera con más fondo, más fuerza en las subidas y más FTP. 4 días por semana (unas 4–6 h).",
        weeks: [
            PlanWeek(
                number: 1, block: "Base 1", focus: "Saber tu FTP y empezar suave",
                sessions: [
                    PlanSession("Mar", "test-rampa", "Test para fijar tu FTP: todo el plan va en % de él."),
                    PlanSession("Jue", "z2-60"),
                    PlanSession("Sáb", "z2-90"),
                ]),
            PlanWeek(
                number: 2, block: "Base 1", focus: "Fondo y primera fuerza",
                sessions: [
                    PlanSession("Mar", "fuerza-5x5"),
                    PlanSession("Jue", "z2-60"),
                    PlanSession("Sáb", "z2-90", "Si hace bueno, salida en exterior de 2 h sin pasar de Z2 de pulso."),
                ]),
            PlanWeek(
                number: 3, block: "Base 1", focus: "Cuatro días: tempo, cadencias y fondo",
                sessions: [
                    PlanSession("Mar", "tempo-3x10"),
                    PlanSession("Mié", "z2-cadencias-60"),
                    PlanSession(
                        "Vie", "z2-fuerza-75",
                        "Bloques de fuerza a 45–55 rpm: pedalea despacio, el rodillo pone la resistencia."),
                    PlanSession("Dom", "z2-120", Self.notaRuta),
                ]),
            PlanWeek(
                number: 4, block: "Descarga 1", focus: "Asimilar y volver a medir el FTP",
                sessions: [
                    PlanSession("Mar", "z2-60"),
                    PlanSession("Mié", "recuperacion-30"),
                    PlanSession("Vie", "test-rampa", "Llega descansado: acepta el FTP que te proponga al terminar."),
                    PlanSession("Dom", "z2-90", Self.notaRuta),
                ]),
            PlanWeek(
                number: 5, block: "Construcción 1", focus: "Sweet spot: subir el FTP",
                sessions: [
                    PlanSession("Mar", "ss-2x20"),
                    PlanSession("Mié", "z2-cadencias-60"),
                    PlanSession("Vie", "z2-fuerza-75"),
                    PlanSession("Dom", "z2-120-cadencias"),
                ]),
            PlanWeek(
                number: 6, block: "Construcción 1", focus: "Sweet spot y primeros intervalos cortos",
                sessions: [
                    PlanSession("Mar", "ss-3x15"),
                    PlanSession("Mié", "z2-cambios-60"),
                    PlanSession("Vie", "vo2-30-30"),
                    PlanSession("Dom", "z2-120", Self.notaRuta),
                ]),
            PlanWeek(
                number: 7, block: "Construcción 1", focus: "Fuerza-resistencia y VO2max",
                sessions: [
                    PlanSession("Mar", "fuerza-4x8"),
                    PlanSession("Mié", "z2-cadencias-60"),
                    PlanSession("Vie", "vo2-5x3"),
                    PlanSession("Dom", "z2-120-cadencias", "Si hace bueno, 2–2,5 h fuera en Z2."),
                ]),
            PlanWeek(
                number: 8, block: "Descarga 2", focus: "Asimilar y volver a medir",
                sessions: [
                    PlanSession("Mar", "z2-60"),
                    PlanSession("Mié", "recuperacion-30"),
                    PlanSession("Vie", "test-rampa", "Nuevo FTP: acepta el valor que te proponga al terminar."),
                    PlanSession("Dom", "z2-90", Self.notaRuta),
                ]),
            PlanWeek(
                number: 9, block: "Construcción 2", focus: "Umbral y VO2max",
                sessions: [
                    PlanSession("Mar", "umbral-3x12"),
                    PlanSession("Mié", "z2-cambios-60"),
                    PlanSession("Vie", "vo2-4x4"),
                    PlanSession("Dom", "z2-120", Self.notaRuta),
                ]),
            PlanWeek(
                number: 10, block: "Construcción 2", focus: "Cambios de ritmo y fuerza",
                sessions: [
                    PlanSession("Mar", "over-unders"),
                    PlanSession("Mié", "z2-cadencias-60"),
                    PlanSession("Vie", "fuerza-4x8"),
                    PlanSession("Dom", "z2-120", "Si hace bueno, 2,5–3 h fuera en Z2."),
                ]),
            PlanWeek(
                number: 11, block: "Construcción 2", focus: "La semana más dura",
                sessions: [
                    PlanSession("Mar", "umbral-3x12"),
                    PlanSession("Mié", "z2-cambios-60"),
                    PlanSession("Vie", "vo2-30-15"),
                    PlanSession("Dom", "z2-120-cadencias"),
                ]),
            PlanWeek(
                number: 12, block: "Descarga 3", focus: "Asimilar",
                sessions: [
                    PlanSession("Mar", "z2-60"),
                    PlanSession("Mié", "recuperacion-30"),
                    PlanSession("Vie", "z2-cadencias-60"),
                    PlanSession("Dom", "z2-90", Self.notaRuta),
                ]),
            PlanWeek(
                number: 13, block: "Hacia la primavera", focus: "Mantener la intensidad y alargar",
                sessions: [
                    PlanSession("Mar", "ss-3x15"),
                    PlanSession("Mié", "z2-cadencias-60"),
                    PlanSession("Vie", "vo2-4x4"),
                    PlanSession(
                        "Dom", "z2-120-tempo", "Si hace bueno, 3 h fuera: Z2 en llano y ritmo constante en las subidas."
                    ),
                ]),
            PlanWeek(
                number: 14, block: "Hacia la primavera", focus: "Fuerza para las subidas largas",
                sessions: [
                    PlanSession("Mar", "over-unders"),
                    PlanSession("Mié", "z2-cambios-60"),
                    PlanSession("Vie", "fuerza-4x8"),
                    PlanSession(
                        "Dom", "z2-120-cadencias",
                        "Si hace bueno, 3–3,5 h fuera con tus subidas habituales a ritmo de tempo."),
                ]),
            PlanWeek(
                number: 15, block: "Hacia la primavera", focus: "La semana más larga",
                sessions: [
                    PlanSession("Mar", "umbral-3x12"),
                    PlanSession("Mié", "z2-cadencias-60"),
                    PlanSession("Vie", "vo2-30-15"),
                    PlanSession(
                        "Dom", "z2-120-tempo", "Si hace bueno, 3,5–4 h fuera: come cada 45' y no te pases al principio."
                    ),
                ]),
            PlanWeek(
                number: 16, block: "Descarga 4", focus: "Test final y a disfrutar",
                sessions: [
                    PlanSession("Mar", "z2-60"),
                    PlanSession("Mié", "recuperacion-30"),
                    PlanSession("Vie", "test-rampa", "Compara con el de la semana 1."),
                    PlanSession(
                        "Dom", nil, "Salida libre en exterior (si hace frío, la larga en el rodillo también vale)."),
                ]),
        ]
    )

    private static let notaRuta = "O hazla fuera: lo que cuenta es el tiempo y el pulso bajo el tope de Z2."
}
