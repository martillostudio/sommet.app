import Foundation

/// Pone al día la semana del plan con lo que se ha hecho, sin que haya que tocar nada:
///
/// - **Hecha**: una sesión cuenta como hecha si se hizo su entreno cualquier día de la semana (antes
///   de su día también: así se adelanta), o si ese día (o después) se entrenó otra cosa en su lugar.
/// - **Atrasada**: lo que no se hizo sigue, en el mismo orden, desde hoy (o desde mañana si hoy ya se
///   entrenó); lo que viene detrás se corre lo justo para que haya una sesión por día.
/// - Nunca dos días duros seguidos, solo en días permitidos (con el motor, los que se eligieron) y sin
///   pasar a la semana siguiente: si algo no cabe antes del domingo, se suelta lo más suave. No se acumula.
public enum PuestaAlDia {
    /// Una sesión de la semana en el día que tiene previsto (ya movido a mano si se movió).
    public struct Pieza: Equatable, Sendable {
        public var fecha: Date
        /// `nil` = salida en exterior.
        public var workoutID: String?

        public init(fecha: Date, workoutID: String?) {
            self.fecha = fecha
            self.workoutID = workoutID
        }

        public var intensidad: IntensidadPlan { workoutID.map(IntensidadPlan.de) ?? .moderada }
        var segundos: Int { workoutID.flatMap { id in Workout.library.first { $0.id == id } }?.durationSeconds ?? 0 }
    }

    public enum Estado: Equatable, Sendable {
        /// Por hacer, el día que toca ahora (`fecha`).
        case pendiente
        /// Hecha ese día.
        case hecha(Date)
        /// No cabe esta semana: se suelta.
        case soltada
    }

    /// El resultado de una pieza: dónde queda y en qué estado.
    public struct Resultado: Equatable, Sendable {
        /// Día en que toca (pendiente), en que se hizo (hecha) o el que tenía (soltada).
        public var fecha: Date
        public var estado: Estado
    }

    /// Pone al día `piezas` (las sesiones de la semana del lunes `lunes`). Devuelve un resultado por pieza,
    /// en el mismo orden. Una semana que aún no ha empezado no cambia; una que ya pasó solo dice qué se hizo.
    public static func calcular(
        _ piezas: [Pieza], lunes: Date, hoy: Date, situacion: SituacionPlan, dias: Set<Int>? = nil,
        calendario cal: Calendar = .current
    ) -> [Resultado] {
        let lunes = cal.startOfDay(for: lunes)
        guard let fin = cal.date(byAdding: .day, value: 7, to: lunes) else { return sinCambios(piezas) }
        let hoy = cal.startOfDay(for: hoy)
        guard hoy >= lunes else { return sinCambios(piezas) }

        // Lo hecho esta semana: sesiones de la app y salidas de fuera, hasta hoy.
        let actividades: [(fecha: Date, workoutID: String?)] =
            (situacion.hechas.map { ($0.fecha, $0.workoutID) } + situacion.salidas.map { ($0.fecha, nil) })
            .filter { $0.fecha >= lunes && $0.fecha < fin && cal.startOfDay(for: $0.fecha) <= hoy }
            .sorted { $0.fecha < $1.fecha }
        let orden = piezas.indices.sorted { piezas[$0].fecha < piezas[$1].fecha }
        var estados = [Estado](repeating: .pendiente, count: piezas.count)

        // 1. El mismo entreno, cualquier día de la semana (antes de su día = adelantado).
        var usadas = Set<Int>()
        for i in orden {
            guard let id = piezas[i].workoutID,
                let a = actividades.indices.first(where: { !usadas.contains($0) && actividades[$0].workoutID == id })
            else { continue }
            usadas.insert(a)
            estados[i] = .hecha(actividades[a].fecha)
        }
        // 2. Otra cosa un día sin entreno reconocido: cuenta por la primera pendiente que ya tocaba ese día.
        //    Una sola por día (Garmin duplica las sesiones de la app como salidas).
        let diasReconocidos = Set(usadas.map { cal.startOfDay(for: actividades[$0].fecha) })
        var diasContados = Set<Date>()
        for (a, act) in actividades.enumerated() where !usadas.contains(a) {
            let dia = cal.startOfDay(for: act.fecha)
            guard !diasReconocidos.contains(dia), !diasContados.contains(dia),
                let i = orden.first(where: {
                    estados[$0] == .pendiente && cal.startOfDay(for: piezas[$0].fecha) <= dia
                })
            else { continue }
            diasContados.insert(dia)
            estados[i] = .hecha(act.fecha)
        }

        // Una semana que ya pasó no se recoloca: lo que no se hizo, no se hizo.
        func resultado(_ i: Int) -> Resultado {
            if case .hecha(let f) = estados[i] { return Resultado(fecha: f, estado: estados[i]) }
            return Resultado(fecha: piezas[i].fecha, estado: estados[i])
        }
        guard hoy < fin else { return piezas.indices.map(resultado) }

        // 3. Recolocar lo pendiente. Si algo no cabe, se suelta lo más suave (y lo más corto) y se repite.
        let entrenoHoy = actividades.contains { cal.isDate($0.fecha, inSameDayAs: hoy) }
        let desde = entrenoHoy ? (cal.date(byAdding: .day, value: 1, to: hoy) ?? hoy) : hoy
        let hechas = piezas.indices.compactMap { i -> (dia: Date, intensidad: IntensidadPlan)? in
            guard case .hecha(let f) = estados[i] else { return nil }
            return (cal.startOfDay(for: f), piezas[i].intensidad)
        }
        while true {
            let pendientes = orden.filter { estados[$0] == .pendiente }
            if let fechas = colocar(
                pendientes.map { piezas[$0] }, desde: desde, fin: fin, hechas: hechas, dias: dias, calendario: cal)
            {
                var resultados = piezas.indices.map(resultado)
                for (i, f) in zip(pendientes, fechas) { resultados[i].fecha = f }
                return resultados
            }
            guard
                let suave = pendientes.min(by: {
                    (piezas[$0].intensidad, piezas[$0].segundos) < (piezas[$1].intensidad, piezas[$1].segundos)
                })
            else { return sinCambios(piezas) }
            estados[suave] = .soltada
        }
    }

    /// Coloca las pendientes en orden, desde `desde`: cada una en su día o, si ya pasó o está ocupado,
    /// en el primero libre después de la anterior. `nil` si alguna no cabe antes de `fin`.
    static func colocar(
        _ pendientes: [Pieza], desde: Date, fin: Date, hechas: [(dia: Date, intensidad: IntensidadPlan)],
        dias: Set<Int>?, calendario cal: Calendar
    ) -> [Date]? {
        var ocupados = hechas
        var cursor = desde
        var fechas: [Date] = []
        for pieza in pendientes {
            let prevista = cal.startOfDay(for: pieza.fecha)
            var dia = max(prevista, cursor)
            func vale(_ d: Date) -> Bool {
                if ocupados.contains(where: { $0.dia == d }) { return false }
                if d != prevista, let dias, !dias.contains(cal.component(.weekday, from: d)) { return false }
                guard pieza.intensidad == .dura else { return true }
                return !ocupados.contains {
                    $0.intensidad == .dura && abs(cal.dateComponents([.day], from: $0.dia, to: d).day ?? 9) == 1
                }
            }
            while dia < fin && !vale(dia) { dia = cal.date(byAdding: .day, value: 1, to: dia) ?? fin }
            guard dia < fin else { return nil }
            // Conserva la hora de la pieza (las del plan van a las 00:00).
            let hora = pieza.fecha.timeIntervalSince(prevista)
            fechas.append(dia.addingTimeInterval(hora))
            ocupados.append((dia, pieza.intensidad))
            cursor = cal.date(byAdding: .day, value: 1, to: dia) ?? fin
        }
        return fechas
    }

    private static func sinCambios(_ piezas: [Pieza]) -> [Resultado] {
        piezas.map { Resultado(fecha: $0.fecha, estado: .pendiente) }
    }

    // MARK: Lo que se cuenta

    /// Los cambios con su porqué, para Hoy y Plan.
    public static func ajustes(
        _ piezas: [Pieza], _ resultados: [Resultado], hoy: Date, calendario cal: Calendar = .current
    ) -> [AjustePlan] {
        let hoy = cal.startOfDay(for: hoy)
        let pares = zip(piezas, resultados).sorted { $0.0.fecha < $1.0.fecha }
        let atrasadas = pares.filter { $0.1.estado == .pendiente && cal.startOfDay(for: $0.0.fecha) < hoy }
        return pares.compactMap { pieza, r -> AjustePlan? in
            let nombre = nombre(pieza.workoutID)
            let de = ReglasPlan.diaSemana(pieza.fecha, cal)
            let id = pieza.workoutID ?? ""
            switch r.estado {
            case .soltada:
                return AjustePlan(
                    regla: "al-dia", cambio: .quitar(fecha: pieza.fecha, workoutID: id),
                    texto: "Suelto \(nombre) del \(de): no cabe esta semana. No se acumula.")
            case .hecha(let f):
                guard cal.startOfDay(for: f) < cal.startOfDay(for: pieza.fecha) else { return nil }
                return AjustePlan(
                    regla: "al-dia", cambio: .mover(de: pieza.fecha, a: cal.startOfDay(for: f), workoutID: id),
                    texto:
                        "\(mayuscula(nombre)) adelantado: hecho el \(ReglasPlan.diaSemana(f, cal)) (tocaba el \(de)).")
            case .pendiente:
                guard !cal.isDate(r.fecha, inSameDayAs: pieza.fecha) else { return nil }
                let a = ReglasPlan.diaSemana(r.fecha, cal)
                let porque =
                    if cal.startOfDay(for: pieza.fecha) < hoy {
                        "no se hizo"
                    } else if let primera = atrasadas.first {
                        "va detrás de \(Self.nombre(primera.0.workoutID)), que quedó pendiente"
                    } else {
                        "un entreno por día y sin dos días duros seguidos"
                    }
                return AjustePlan(
                    regla: "al-dia", cambio: .mover(de: pieza.fecha, a: cal.startOfDay(for: r.fecha), workoutID: id),
                    texto: "\(mayuscula(nombre)) pasa del \(de) al \(a): \(porque).")
            }
        }
    }

    static func nombre(_ workoutID: String?) -> String {
        workoutID.map(ReglasPlan.nombre) ?? "la salida en exterior"
    }

    private static func mayuscula(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}
