import Foundation
import Testing

@testable import SommetKit

@Suite("Avisos del plan (notificaciones)")
struct AvisosPlanTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        return c
    }

    func fecha(_ dia: Int, _ hora: Int = 0, _ minuto: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: dia, hour: hora, minute: minuto)) ?? .distantPast
    }

    /// El plan de invierno empezó el lunes 16-nov: el lunes 30-nov empieza la semana 3.
    var inicio: Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 16)) ?? .distantPast }

    func plan(_ inicio: Date) -> PlanActivo {
        guard let p = PlanActivo.elegir(inicioInvierno: inicio, inicioMotor: nil, hoy: fecha(2), calendario: cal) else {
            fatalError("sin plan")
        }
        return p
    }

    @Test("Diarios: uno por cada día con sesión de los próximos 7, a la hora elegida, con el entreno y los vatios")
    func diarios() throws {
        let avisos = AvisosPlan.diarios(
            plan: plan(inicio), desde: fecha(2, 7), dias: 7, hora: 8, minuto: 30, ftp: 185, calendario: cal)
        #expect(!avisos.isEmpty)
        #expect(
            avisos.allSatisfy {
                cal.component(.hour, from: $0.fecha) == 8 && cal.component(.minute, from: $0.fecha) == 30
            })
        #expect(avisos.allSatisfy { $0.fecha > fecha(2, 7) && $0.fecha < fecha(9) })
        #expect(avisos.allSatisfy { $0.id.hasPrefix(AvisosPlan.prefijo) })
        #expect(Set(avisos.map(\.id)).count == avisos.count)
        let primero = try #require(avisos.first)
        #expect(primero.titulo.hasPrefix("Hoy toca "))
        #expect(primero.cuerpo.contains(" min · TSS "))
        #expect(primero.cuerpo.contains("FTP 185 W"))
    }

    @Test("Si hoy ya pasó la hora, el de hoy no se programa")
    func yaPaso() {
        let antes = AvisosPlan.diarios(
            plan: plan(inicio), desde: fecha(2, 7), hora: 8, minuto: 0, ftp: 185, calendario: cal)
        let despues = AvisosPlan.diarios(
            plan: plan(inicio), desde: fecha(2, 9), hora: 8, minuto: 0, ftp: 185, calendario: cal)
        #expect(antes.count >= despues.count)
        #expect(!despues.contains { cal.isDate($0.fecha, inSameDayAs: fecha(2)) })
    }

    @Test("Sin plan empezado no hay avisos")
    func sinPlan() {
        let lejos = cal.date(from: DateComponents(year: 2030, month: 1, day: 1)) ?? .distantFuture
        #expect(
            AvisosPlan.diarios(
                plan: plan(lejos), desde: fecha(2, 7), hora: 8, minuto: 0, ftp: 185, calendario: cal
            ).isEmpty)
    }

    @Test("Resumen semanal: el domingo a las 19:00, con lo hecho, la forma y la semana que viene")
    func resumen() throws {
        let a = try #require(
            AvisosPlan.resumenSemanal(
                ahora: fecha(2, 10), hechas: 3, previstas: 4, tss: 231.6, forma: Forma(ctl: 22.4, atl: 30.1),
                siguiente: "Semana 4 · Base · Z2 y fuerza", calendario: cal))
        #expect(a.fecha == fecha(6, 19))
        #expect(a.titulo == "Esta semana: 3 de 4 sesiones")
        #expect(a.cuerpo == "232 TSS · forma 22, equilibrio −8 (Neutro). La que viene: Semana 4 · Base · Z2 y fuerza.")
        #expect(a.id == AvisosPlan.prefijo + "resumen")
    }

    @Test("Resumen pasado el domingo a las 19:00: no se programa")
    func resumenPasado() {
        #expect(
            AvisosPlan.resumenSemanal(
                ahora: fecha(6, 20), hechas: 3, previstas: 4, tss: 200, forma: nil, siguiente: nil, calendario: cal)
                == nil)
    }
}
