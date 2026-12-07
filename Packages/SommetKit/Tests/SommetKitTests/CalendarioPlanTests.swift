import Foundation
import Testing

@testable import SommetKit

@Suite("El plan en el calendario de intervals.icu (F4.5)")
struct CalendarioPlanTests {
    static var calendario: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        c.firstWeekday = 2
        return c
    }

    static func fecha(_ a: Int, _ m: Int, _ d: Int) -> Date {
        calendario.date(from: DateComponents(year: a, month: m, day: d)) ?? .distantPast
    }

    /// El plan empezó el lunes 16-nov-2026: el lunes 30-nov empieza la semana 3.
    static let inicio = fecha(2026, 11, 16)

    @Test("Los próximos 7 días: fecha, nombre, duración, carga y .zwo de cada sesión")
    func proximos() throws {
        let eventos = TrainingPlan.winter.eventos(
            inicio: Self.inicio, desde: Self.fecha(2026, 11, 30), calendario: Self.calendario)
        #expect(
            eventos.map(\.idExterno) == [
                "sommet-invierno-16-s3-Mar-tempo-3x10", "sommet-invierno-16-s3-Mié-z2-cadencias-60",
                "sommet-invierno-16-s3-Vie-z2-fuerza-75", "sommet-invierno-16-s3-Dom-z2-120",
            ])
        let tempo = eventos[0]
        #expect(tempo.fecha == Self.fecha(2026, 12, 1))
        let w = try #require(tempo.workout)
        #expect(tempo.nombre == w.name)
        #expect(tempo.segundos == w.durationSeconds)
        #expect(tempo.carga == Int(w.tss.rounded()))
        #expect(tempo.descripcion.hasPrefix("Semana 3 · Base 1: Cuatro días: tempo, cadencias y fondo."))
        #expect(eventos[3].fecha == Self.fecha(2026, 12, 6))
    }

    @Test("Desde un miércoles: lo que queda de la semana y el principio de la siguiente")
    func cruzaSemana() {
        let eventos = TrainingPlan.winter.eventos(
            inicio: Self.inicio, desde: Self.fecha(2026, 12, 2), calendario: Self.calendario)
        #expect(eventos.first?.idExterno == "sommet-invierno-16-s3-Mié-z2-cadencias-60")
        #expect(eventos.last?.idExterno.hasPrefix("sommet-invierno-16-s4-") == true)
        #expect(eventos.allSatisfy { $0.fecha < Self.fecha(2026, 12, 9) })
    }

    @Test("Las sesiones movidas van a su día nuevo y conservan su id")
    func movidas() {
        let eventos = TrainingPlan.winter.eventos(
            inicio: Self.inicio, movidas: ["s3-Mar-tempo-3x10": "Lun"], desde: Self.fecha(2026, 11, 30),
            calendario: Self.calendario)
        let tempo = eventos.first { $0.idExterno == "sommet-invierno-16-s3-Mar-tempo-3x10" }
        #expect(tempo?.fecha == Self.fecha(2026, 11, 30))
        #expect(eventos.first?.idExterno == tempo?.idExterno)
    }

    @Test("Antes de empezar o pasado el plan, nada")
    func fuera() {
        #expect(
            TrainingPlan.winter.eventos(
                inicio: Self.inicio, desde: Self.fecha(2026, 11, 1), calendario: Self.calendario
            )
            .isEmpty)
        #expect(
            TrainingPlan.winter.eventos(inicio: Self.inicio, desde: Self.fecha(2027, 6, 1), calendario: Self.calendario)
                .isEmpty)
    }

    @Test("El test de rampa se corta en el 130 % para que la duración y la carga sean realistas")
    func rampa() throws {
        let rampa = try #require(Workout.library.first { $0.ftpTest == .ramp })
        let corta = TrainingPlan.paraCalendario(rampa)
        #expect(corta.durationSeconds < rampa.durationSeconds)
        #expect(corta.id == rampa.id)
        let maximo =
            corta.steps.compactMap { s -> Double? in
                if case .steady(_, let p) = s { return p }
                return nil
            }.max() ?? 0
        #expect(maximo <= 1.31)
    }

    @Test("Horas de una salida en exterior, de la nota")
    func horas() {
        #expect(TrainingPlan.horasExterior("Salida de 3–3,5 h por la sierra") == 3.25)
        #expect(TrainingPlan.horasExterior("Salida de 2 h") == 2)
        #expect(TrainingPlan.horasExterior("Salida libre en exterior") == 3)
    }

    @Test("La firma cambia si cambia el plan, y no si es el mismo")
    func firma() {
        let a = TrainingPlan.winter.eventos(
            inicio: Self.inicio, desde: Self.fecha(2026, 11, 30), calendario: Self.calendario)
        let b = TrainingPlan.winter.eventos(
            inicio: Self.inicio, movidas: ["s3-Mar-tempo-3x10": "Lun"], desde: Self.fecha(2026, 11, 30),
            calendario: Self.calendario)
        #expect(EventoPlan.firma(a) == EventoPlan.firma(a))
        #expect(EventoPlan.firma(a) != EventoPlan.firma(b))
    }
}
