import Foundation
import Testing

@testable import SommetKit

@Suite("Plan activo: invierno y motor (F4.4)")
struct PlanActivoTests {
    static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        return c
    }

    static func fecha(_ a: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        cal.date(from: DateComponents(year: a, month: m, day: d, hour: h)) ?? .distantPast
    }

    /// El invierno empezó el lunes 16-nov-2026: 16 semanas, termina el domingo 7-mar-2027.
    static let inicio = fecha(2026, 11, 16)

    static func elegir(hoy: Date, inicioMotor: Date? = nil, situacion: SituacionPlan? = nil) -> PlanActivo? {
        PlanActivo.elegir(
            inicioInvierno: inicio, inicioMotor: inicioMotor, hoy: hoy, situacion: situacion, calendario: cal)
    }

    @Test("Durante el invierno manda el plan de invierno; al acabar, el motor desde el lunes siguiente")
    func eleccion() throws {
        let invierno = try #require(Self.elegir(hoy: Self.fecha(2026, 12, 2)))
        #expect(invierno.fuente == .invierno)
        #expect(invierno.finInvierno == Self.fecha(2027, 3, 8))
        let despues = try #require(Self.elegir(hoy: Self.fecha(2027, 3, 10)))
        #expect(despues.fuente == .motor)
        #expect(despues.inicio == Self.fecha(2027, 3, 8))
        #expect(despues.semana(en: Self.fecha(2027, 3, 10))?.numero == 1)
        #expect(PlanActivo.elegir(inicioInvierno: nil, inicioMotor: nil, hoy: .now, calendario: Self.cal) == nil)
    }

    @Test("Si se pasa antes al motor, manda el motor desde ese lunes; antes de esa fecha, el invierno")
    func pasarAntes() throws {
        let motor = try #require(Self.elegir(hoy: Self.fecha(2026, 12, 9), inicioMotor: Self.fecha(2026, 12, 7)))
        #expect(motor.fuente == .motor)
        #expect(motor.inicio == Self.fecha(2026, 12, 7))
        let antes = try #require(Self.elegir(hoy: Self.fecha(2026, 12, 2), inicioMotor: Self.fecha(2026, 12, 7)))
        #expect(antes.fuente == .invierno)
        // Sin invierno, el motor desde el lunes elegido.
        let solo = PlanActivo.elegir(
            inicioInvierno: nil, inicioMotor: Self.fecha(2026, 12, 7), hoy: Self.fecha(2026, 12, 9),
            calendario: Self.cal)
        #expect(solo?.fuente == .motor)
    }

    @Test("Invierno: la semana y la sesión del día como en el plan, con las movidas")
    func invierno() throws {
        let p = try #require(
            PlanActivo.elegir(
                inicioInvierno: Self.inicio, movidas: ["s3-Mar-tempo-3x10": "Lun"], inicioMotor: nil,
                hoy: Self.fecha(2026, 11, 30), calendario: Self.cal))
        let s = try #require(p.semana(en: Self.fecha(2026, 12, 2)))
        #expect(s.numero == 3)
        #expect(s.titulo == "Base 1")
        #expect(s.lunes == Self.fecha(2026, 11, 30))
        #expect(s.sesiones.first?.workoutID == "tempo-3x10")
        #expect(p.sesion(en: Self.fecha(2026, 11, 30))?.workoutID == "tempo-3x10")
        #expect(p.sesion(en: Self.fecha(2026, 12, 1)) == nil)
        #expect(p.siguiente(despuesDe: Self.fecha(2026, 12, 1))?.workoutID == "z2-cadencias-60")
        #expect(p.semanas.count == 16)
    }

    @Test("Motor: semanas por bloques con su nombre, foco y TSS; de lunes a viernes")
    func motor() throws {
        let p = try #require(Self.elegir(hoy: Self.fecha(2027, 3, 8)))
        let s = try #require(p.semana(en: Self.fecha(2027, 3, 8)))
        #expect(s.titulo == "Base · semana 1 de 3")
        #expect(!s.foco.isEmpty)
        #expect(s.sesiones.count == 4)
        #expect(s.tssPrevisto > 0)
        #expect(s.sesiones.allSatisfy { (2...6).contains(Self.cal.component(.weekday, from: $0.fecha)) })
        let descarga = try #require(p.semana(en: Self.fecha(2027, 3, 29)))
        #expect(descarga.titulo == "Descarga")
    }

    @Test("Motor: las reglas ajustan solo la semana de hoy, con su porqué")
    func reglas() throws {
        // Martes 16-mar-2027 (semana 2 del motor): la sesión del lunes no se hizo.
        let hoy = Self.fecha(2027, 3, 16, 9)
        let situacion = SituacionPlan(hoy: hoy, ultimoTest: Self.fecha(2027, 3, 1))
        let p = try #require(Self.elegir(hoy: hoy, situacion: situacion))
        let estaSemana = try #require(p.semana(en: hoy))
        #expect(!estaSemana.ajustes.isEmpty)
        #expect(estaSemana.ajustes.contains { $0.regla == "saltada" })
        #expect(!estaSemana.sesiones.contains { $0.fecha < Self.fecha(2027, 3, 16) })
        let siguiente = try #require(p.semana(en: Self.fecha(2027, 3, 23)))
        #expect(siguiente.ajustes.isEmpty)
    }

    @Test("Situación desde lo guardado: reconoce los entrenos por nombre y el último test")
    func situacion() throws {
        let tempo = try #require(Workout.library.first { $0.id == "tempo-3x10" })
        let rampa = try #require(Workout.library.first { $0.ftpTest == .ramp })
        let s = SituacionPlan.desde(
            hoy: Self.fecha(2027, 3, 16), tsb: -5,
            sesiones: [
                (Self.fecha(2027, 3, 1), rampa.name, nil, 10), (Self.fecha(2027, 3, 15), tempo.name, nil, 6),
                (Self.fecha(2027, 3, 14), "Rodaje libre", nil, nil),
                (Self.fecha(2027, 3, 13), "Nombre cambiado", "z2-60", nil),
            ],
            salidas: [])
        #expect(s.hechas.map(\.workoutID) == [rampa.id, "tempo-3x10", nil, "z2-60"])
        #expect(s.hechas[1].esfuerzo == 6)
        #expect(s.ultimoTest == Self.fecha(2027, 3, 1))
        #expect(s.tsb == -5)
    }

    @Test("Motor en el calendario: ids estables por semana y sesión")
    func eventosMotor() throws {
        let p = try #require(Self.elegir(hoy: Self.fecha(2027, 3, 8)))
        let eventos = p.eventos(desde: Self.fecha(2027, 3, 8), dias: 7)
        #expect(eventos.count == 4)
        #expect(eventos.allSatisfy { $0.idExterno.hasPrefix("sommet-motor-s1-") })
        #expect(Set(eventos.map(\.idExterno)).count == 4)
        #expect(eventos.first?.descripcion.hasPrefix("Semana 1 · Base · semana 1 de 3") == true)
        #expect(eventos == p.eventos(desde: Self.fecha(2027, 3, 8), dias: 7))
    }

    @Test("Invierno en el calendario: los mismos eventos que el plan de invierno")
    func eventosInvierno() throws {
        let p = try #require(Self.elegir(hoy: Self.fecha(2026, 11, 30)))
        #expect(
            p.eventos(desde: Self.fecha(2026, 11, 30), dias: 7)
                == TrainingPlan.winter.eventos(
                    inicio: Self.inicio, desde: Self.fecha(2026, 11, 30), calendario: Self.cal))
    }

    @Test("El cambio de invierno a motor en mitad de los 7 días: lo de cada plan en sus días")
    func eventosCambio() throws {
        let p = try #require(Self.elegir(hoy: Self.fecha(2027, 3, 4)))
        let eventos = p.eventos(desde: Self.fecha(2027, 3, 4), dias: 7)
        #expect(eventos.contains { $0.idExterno.hasPrefix("sommet-invierno-16-") })
        #expect(eventos.contains { $0.idExterno.hasPrefix("sommet-motor-") })
        #expect(
            eventos.filter { $0.idExterno.hasPrefix("sommet-motor-") }.allSatisfy { $0.fecha >= Self.fecha(2027, 3, 8) }
        )
    }
}
