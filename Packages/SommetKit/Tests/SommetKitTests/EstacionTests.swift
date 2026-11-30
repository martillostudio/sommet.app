import Foundation
import Testing

@testable import SommetKit

@Suite("Estación por fecha")
struct EstacionTests {
    func fecha(_ dia: Int, _ mes: Int) -> Date {
        var c = DateComponents()
        c.year = 2026
        c.month = mes
        c.day = dia
        c.hour = 12
        return Calendar(identifier: .gregorian).date(from: c) ?? .distantPast
    }

    @Test("Cambia en equinoccios y solsticios (hemisferio norte)")
    func cambios() {
        #expect(Estacion(fecha: fecha(19, 3)) == .invierno)
        #expect(Estacion(fecha: fecha(20, 3)) == .primavera)
        #expect(Estacion(fecha: fecha(20, 6)) == .primavera)
        #expect(Estacion(fecha: fecha(21, 6)) == .verano)
        #expect(Estacion(fecha: fecha(22, 9)) == .verano)
        #expect(Estacion(fecha: fecha(23, 9)) == .otono)
        #expect(Estacion(fecha: fecha(20, 12)) == .otono)
        #expect(Estacion(fecha: fecha(21, 12)) == .invierno)
        #expect(Estacion(fecha: fecha(1, 1)) == .invierno)
    }

    @Test("Hoy (30-nov) es otoño: señal Teja")
    func hoy() {
        #expect(Estacion(fecha: fecha(30, 11)) == .otono)
        #expect(Estacion.otono.senal == "Teja")
    }

    @Test("Se puede fijar en Ajustes")
    func fijada() {
        #expect(Estacion.actual(fecha: fecha(30, 11), fijada: .verano) == .verano)
        #expect(Estacion.actual(fecha: fecha(30, 11), fijada: nil) == .otono)
    }

    @Test("Nombres de las señales")
    func senales() {
        #expect(Estacion.allCases.map(\.senal) == ["Hielo", "Brote", "Sol", "Teja"])
    }
}
