import Foundation

/// Una notificación local ya decidida: cuándo y qué dice.
public struct AvisoProgramado: Equatable, Sendable {
    public var id: String
    public var fecha: Date
    public var titulo: String
    public var cuerpo: String
}

/// Qué avisos tocan (F4.6): el entreno del día a la hora elegida y un resumen el domingo por la tarde.
/// Solo decide fechas y textos; programarlos es cosa de la app.
public enum AvisosPlan {
    /// Todos los avisos de SOMMET empiezan así (para borrarlos antes de reprogramar).
    public static let prefijo = "sommet-aviso-"
    /// Domingo a las 19:00.
    public static let horaResumen = 19

    /// Un aviso por cada día con sesión de los próximos `dias` (desde `desde`, sin los que ya pasaron).
    public static func diarios(
        plan: TrainingPlan, inicio: Date, movidas: [String: String] = [:], desde: Date, dias: Int = 7, hora: Int,
        minuto: Int, ftp: Int, calendario: Calendar = .current
    ) -> [AvisoProgramado] {
        let hoy = calendario.startOfDay(for: desde)
        return (0..<dias).compactMap { n -> AvisoProgramado? in
            guard let dia = calendario.date(byAdding: .day, value: n, to: hoy),
                let cuando = calendario.date(bySettingHour: hora, minute: minuto, second: 0, of: dia), cuando > desde,
                let sesion = plan.plan(on: dia, start: inicio, moved: movidas, calendar: calendario)?.session
            else { return nil }
            let id = prefijo + "dia-" + Self.clave(dia, calendario)
            guard let w = sesion.workout else {
                return AvisoProgramado(id: id, fecha: cuando, titulo: "Hoy: \(sesion.note)", cuerpo: "Sin rodillo hoy.")
            }
            let detalle = [
                "\(w.durationSeconds / 60) min", w.ftpTest == nil ? "TSS \(Int(w.tss.rounded()))" : nil, "FTP \(ftp) W",
            ].compactMap { $0 }.joined(separator: " · ")
            return AvisoProgramado(
                id: id, fecha: cuando, titulo: "Hoy toca \(Workout.shortNames[w.id] ?? w.name)",
                cuerpo: "\(detalle). \(w.tagline ?? w.summary)")
        }
    }

    /// Resumen de la semana para el domingo a las 19:00; `nil` si ya pasó.
    public static func resumenSemanal(
        ahora: Date, hechas: Int, previstas: Int, tss: Double, forma: Forma?, siguiente: String?,
        calendario: Calendar = .current
    ) -> AvisoProgramado? {
        let lunes = TrainingPlan.monday(onOrBefore: ahora, calendar: calendario)
        guard let domingo = calendario.date(byAdding: .day, value: 6, to: lunes),
            let cuando = calendario.date(bySettingHour: horaResumen, minute: 0, second: 0, of: domingo), cuando > ahora
        else { return nil }
        var cuerpo = "\(Int(tss.rounded())) TSS"
        if let forma {
            cuerpo +=
                " · forma \(Formato.entero(forma.ctl)), equilibrio \(Formato.entero(forma.tsb)) (\(EstadoForma(tsb: forma.tsb).nombre))"
        }
        cuerpo += "."
        if let siguiente { cuerpo += " La que viene: \(siguiente)." }
        return AvisoProgramado(
            id: prefijo + "resumen", fecha: cuando, titulo: "Esta semana: \(hechas) de \(previstas) sesiones",
            cuerpo: cuerpo)
    }

    static func clave(_ dia: Date, _ calendario: Calendar) -> String {
        let c = calendario.dateComponents([.year, .month, .day], from: dia)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}
