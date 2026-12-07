import Foundation

/// Una sesión del plan con su fecha, para el calendario de intervals.icu (y de ahí a Garmin Connect
/// y al Edge, con «Upload planned workouts» activado allí). F4.5.
public struct EventoPlan: Equatable, Sendable {
    /// Estable por semana y sesión («sommet-invierno-16-s3-Mar-tempo-3x10»): al volver a mandarla se
    /// sustituye, no se duplica. Es la misma clave con que se mueven las sesiones de día.
    public var idExterno: String
    /// El día (a las 00:00 en la zona del calendario).
    public var fecha: Date
    public var nombre: String
    public var descripcion: String
    /// `nil` = salida en exterior.
    public var workout: Workout?
    public var segundos: Int
    public var carga: Int?

    public init(
        idExterno: String, fecha: Date, nombre: String, descripcion: String, workout: Workout?, segundos: Int,
        carga: Int?
    ) {
        self.idExterno = idExterno
        self.fecha = fecha
        self.nombre = nombre
        self.descripcion = descripcion
        self.workout = workout
        self.segundos = segundos
        self.carga = carga
    }

    /// Lo que identifica un envío: si no cambia, no hace falta volver a mandarlo.
    public static func firma(_ eventos: [EventoPlan]) -> String {
        eventos.map { "\($0.idExterno)@\(Int($0.fecha.timeIntervalSince1970))" }.joined(separator: ",")
    }
}

extension TrainingPlan {
    /// Prefijo de los `external_id` que pone SOMMET en intervals.icu.
    public static let prefijoSommet = "sommet-"
    /// El que ponía `taylor-zwift` (mismo plan y mismas claves): SOMMET los sustituye.
    public static let prefijoTaylor = "taylorzwift-"
    /// Carga por hora de una salida en exterior (media de las salidas de gravel del usuario, jul–nov 2026,
    /// por pulso: sin potenciómetro).
    public static let cargaExteriorPorHora = 46.0

    /// Las sesiones de `dias` días desde `desde` (incluido), si el plan empezó la semana de `inicio`.
    public func eventos(
        inicio: Date, movidas: [String: String] = [:], desde: Date, dias: Int = 7, calendario: Calendar = .current
    ) -> [EventoPlan] {
        let primero = calendario.startOfDay(for: desde)
        guard let fin = calendario.date(byAdding: .day, value: dias, to: primero) else { return [] }
        let lunes = Self.monday(onOrBefore: inicio, calendar: calendario)
        return weeks.flatMap { semana -> [EventoPlan] in
            guard let movida = week(semana.number, moved: movidas),
                let lunesSemana = calendario.date(byAdding: .day, value: 7 * (semana.number - 1), to: lunes)
            else { return [] }
            return movida.sessions.compactMap { sesion in
                guard let n = Self.days.firstIndex(of: sesion.day),
                    let dia = calendario.date(byAdding: .day, value: n, to: lunesSemana), dia >= primero, dia < fin
                else { return nil }
                return evento(sesion, semana: movida, dia: dia)
            }
        }.sorted { $0.fecha < $1.fecha }
    }

    private func evento(_ sesion: PlanSession, semana: PlanWeek, dia: Date) -> EventoPlan {
        let w = sesion.workout.map(Self.paraCalendario)
        var texto = "Semana \(semana.number) · \(semana.block): \(semana.focus)."
        if let w { texto += "\n\n" + w.summary }
        if !sesion.note.isEmpty { texto += "\n\n" + sesion.note }
        let horas = Self.horasExterior(sesion.note)
        return EventoPlan(
            idExterno: "\(Self.prefijoSommet)\(id)-s\(semana.number)-\(sesion.id)", fecha: dia,
            nombre: w?.name ?? "Salida en exterior", descripcion: texto, workout: w,
            segundos: w?.durationSeconds ?? Int(horas * 3600),
            carga: w.map { Int($0.tss.rounded()) } ?? Int((horas * Self.cargaExteriorPorHora).rounded()))
    }

    /// El test de rampa sube hasta donde haga falta, pero casi todos paran hacia el 130 % del FTP:
    /// en el calendario se corta ahí (y 5' suaves) para que la duración y la carga previstas sean reales.
    public static func paraCalendario(_ w: Workout) -> Workout {
        guard w.ftpTest == .ramp else { return w }
        var pasos: [WorkoutStep] = []
        for paso in w.steps {
            if case .steady(_, let p) = paso, p > 1.31 { break }
            pasos.append(paso)
        }
        pasos.append(.ramp(seconds: 300, from: 0.50, to: 0.40))
        return Workout(
            id: w.id, name: w.name, category: w.category, summary: w.summary, tagline: w.tagline, ftpTest: w.ftpTest,
            steps: pasos)
    }

    /// Horas de una salida en exterior según su nota («3–3,5 h» → 3,25). Sin horas, 3.
    public static func horasExterior(_ nota: String) -> Double {
        guard let r = nota.range(of: #"[\d,–-]+(?= h)"#, options: .regularExpression) else { return 3 }
        let numeros = nota[r].split { $0 == "–" || $0 == "-" }
            .compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
        return numeros.isEmpty ? 3 : numeros.reduce(0, +) / Double(numeros.count)
    }
}
