import Foundation
import Testing

@testable import SommetKit

let calendarioPlan: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
    return c
}()

/// Lunes 7-dic-2026 más `dias`.
func diaPlan(_ dias: Int = 0, hora: Int = 0) -> Date {
    let lunes = calendarioPlan.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hora)) ?? .distantPast
    return calendarioPlan.date(byAdding: .day, value: dias, to: lunes) ?? .distantPast
}

@Suite("Motor de plan: generar semanas")
struct MotorPlanTests {
    func semanas(_ sesiones: Int, _ n: Int = 16) -> [SemanaPlanificada] {
        let motor = MotorPlan(configuracion: ConfiguracionPlan(sesiones: sesiones), calendario: calendarioPlan)
        return (0..<n).map { motor.semana($0, inicio: diaPlan($0 * 7)) }
    }

    @Test("Todos los entrenos que usa el motor existen en la biblioteca")
    func entrenosExisten() {
        let ids =
            BloquePlan.allCases.flatMap { $0.calidad.flatMap { $0 } } + MotorPlan.suaves + MotorPlan.descarga
            + Array(MotorPlan.acortar.values) + [
                "test-rampa", ReglasPlan.sustitutoSuave, ReglasPlan.sustitutoRecuperacion,
            ]
        for id in ids { #expect(Workout.library.contains { $0.id == id }, "Falta \(id)") }
    }

    @Test(
        "Bloques de 4 semanas (3 de carga y descarga) que se repiten: base, umbral, fuerza, VO2max",
        arguments: [3, 4, 5])
    func bloques(sesiones: Int) {
        let s = semanas(sesiones)
        #expect(
            s.map(\.bloque) == [BloquePlan.base, .umbral, .fuerza, .vo2].flatMap { Array(repeating: $0, count: 4) })
        #expect(s.map(\.descarga) == (0..<16).map { $0 % 4 == 3 })
        #expect(s[3].nombre == "Descarga")
        #expect(s[5].nombre == "Umbral · semana 2 de 3")
    }

    @Test("Sesiones por semana: las pedidas; en descarga una menos (mínimo 3)", arguments: [3, 4, 5])
    func numeroDeSesiones(sesiones: Int) {
        for s in semanas(sesiones) {
            #expect(s.sesiones.count == (s.descarga ? max(3, sesiones - 1) : sesiones), "Semana \(s.numero)")
        }
    }

    @Test("Fin de semana libre y nunca dos días duros seguidos", arguments: [3, 4, 5])
    func reparto(sesiones: Int) {
        for s in semanas(sesiones) {
            let dias = s.sesiones.map { calendarioPlan.component(.weekday, from: $0.fecha) }
            #expect(dias.allSatisfy { (2...6).contains($0) }, "Semana \(s.numero): \(dias)")
            #expect(Set(dias).count == dias.count, "Semana \(s.numero): dos sesiones el mismo día")
            let duros = s.sesiones.filter { $0.intensidad == .dura }.map {
                calendarioPlan.component(.weekday, from: $0.fecha)
            }
            for (a, b) in zip(duros, duros.dropFirst()) {
                #expect(b - a > 1, "Semana \(s.numero): duros seguidos \(duros)")
            }
        }
    }

    @Test("Nada por debajo de 60' salvo la recuperación y el test de rampa", arguments: [3, 4, 5])
    func duracionMinima(sesiones: Int) {
        for s in semanas(sesiones) {
            for x in s.sesiones where x.workoutID != "recuperacion-30" && x.workoutID != "test-rampa" {
                #expect((x.workout?.durationSeconds ?? 0) >= 3600, "\(x.workoutID) en la semana \(s.numero)")
            }
        }
    }

    @Test(
        "La carga de una semana de carga no sube más de un 10 % sobre las dos anteriores de carga",
        arguments: [3, 4, 5])
    func subidaLimitada(sesiones: Int) {
        let s = semanas(sesiones)
        for i in 1..<s.count where !s[i].descarga {
            let referencia = s[..<i].filter { !$0.descarga }.suffix(2).map(\.tss).max() ?? 0
            #expect(s[i].tss <= referencia * 1.10 + 0.5, "Semana \(i): \(s[i].tss) frente a \(referencia)")
        }
    }

    @Test("El generador sigue los bloques aunque rebaje: cada semana de carga tiene sesiones duras salvo la base")
    func calidadSeMantiene() {
        for s in semanas(4) where !s.descarga && s.bloque != .base {
            #expect(s.sesiones.contains { $0.intensidad == .dura }, "Semana \(s.numero)")
        }
    }

    @Test("Test de FTP al empezar cada bloque, salvo el primero (cada 4 semanas)")
    func tests() {
        let conTest = semanas(4).filter { $0.sesiones.contains { $0.workoutID == "test-rampa" } }.map(\.numero)
        #expect(conTest == [4, 8, 12])
    }

    @Test("Otros días de entreno: martes, jueves y sábado")
    func otrosDias() {
        let motor = MotorPlan(
            configuracion: ConfiguracionPlan(sesiones: 3, dias: [3, 5, 7]), calendario: calendarioPlan)
        let s = motor.semana(5, inicio: diaPlan())
        #expect(s.sesiones.map { calendarioPlan.component(.weekday, from: $0.fecha) } == [3, 5, 7])
    }
}
