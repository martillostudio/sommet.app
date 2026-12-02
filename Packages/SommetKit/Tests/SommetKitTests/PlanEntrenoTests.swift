import Foundation
import Testing

@testable import SommetKit

@Suite("Plan de entreno")
struct PlanEntrenoTests {
    var calendario: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        return c
    }

    func fecha(_ dia: Int, _ mes: Int = 12, hora: Int = 18) -> Date {
        calendario.date(from: DateComponents(year: 2026, month: mes, day: dia, hour: hora)) ?? .distantPast
    }

    /// El plan de taylor-zwift empezó el lunes 16-nov-2026.
    var inicio: Date { fecha(16, 11, hora: 0) }

    @Test("Todos los entrenos del plan existen en la biblioteca")
    func entrenosExisten() {
        for semana in TrainingPlan.winter.weeks {
            for s in semana.sessions where s.workoutID != nil {
                #expect(s.workout != nil, "Falta \(s.workoutID ?? "") en la biblioteca")
            }
        }
        #expect(TrainingPlan.winter.weeks.count == 16)
    }

    @Test("Martes 1-dic: semana 3, toca tempo 3×10")
    func hoy() throws {
        let hoy = try #require(TrainingPlan.winter.plan(on: fecha(1), start: inicio, calendar: calendario))
        #expect(hoy.week.number == 3)
        #expect(hoy.day == "Mar")
        #expect(hoy.session?.workoutID == "tempo-3x10")
    }

    @Test("Día sin sesión: descanso y la siguiente de la semana")
    func descanso() throws {
        let jueves = try #require(TrainingPlan.winter.plan(on: fecha(3), start: inicio, calendar: calendario))
        #expect(jueves.session == nil)
        #expect(jueves.next?.workoutID == "z2-fuerza-75")
    }

    @Test("Domingo es el último día de la semana")
    func domingo() throws {
        let dom = try #require(TrainingPlan.winter.plan(on: fecha(6), start: inicio, calendar: calendario))
        #expect(dom.week.number == 3)
        #expect(dom.session?.workoutID == "z2-120")
        #expect(dom.next == nil)
    }

    @Test("Las sesiones movidas cambian de día (claves de taylor-zwift)")
    func movidas() throws {
        let movidas = ["s3-Vie-z2-fuerza-75": "Jue", "s2-Jue-z2-60": "Mié"]
        let jueves = try #require(
            TrainingPlan.winter.plan(on: fecha(3), start: inicio, moved: movidas, calendar: calendario))
        #expect(jueves.session?.workoutID == "z2-fuerza-75")
        #expect(jueves.session?.moved == true)
        let semana2 = try #require(TrainingPlan.winter.week(2, moved: movidas))
        #expect(semana2.sessions.map(\.day) == ["Mar", "Mié", "Sáb"])
    }

    @Test("Antes de empezar y después de acabar no hay plan")
    func fuera() {
        #expect(TrainingPlan.winter.plan(on: fecha(10, 11), start: inicio, calendar: calendario) == nil)
        let despues = calendario.date(byAdding: .day, value: 16 * 7, to: inicio) ?? .distantPast
        #expect(TrainingPlan.winter.plan(on: despues, start: inicio, calendar: calendario) == nil)
    }

    @Test("Un inicio que no es lunes cuenta desde el lunes de esa semana")
    func inicioNoLunes() {
        let miercoles = fecha(18, 11, hora: 9)
        #expect(TrainingPlan.winter.weekNumber(on: fecha(1), start: miercoles, calendar: calendario) == 3)
    }

    @Test("Elegir la semana en la que estás fija el inicio")
    func elegirSemana() {
        let inicio = TrainingPlan.start(forWeek: 3, on: fecha(1), calendar: calendario)
        #expect(inicio == self.inicio)
        #expect(TrainingPlan.winter.weekNumber(on: fecha(1), start: inicio, calendar: calendario) == 3)
    }

    @Test("Día de la semana en español")
    func dias() {
        #expect(TrainingPlan.day(of: fecha(30, 11), calendar: calendario) == "Lun")
        #expect(TrainingPlan.day(of: fecha(6), calendar: calendario) == "Dom")
    }
}
