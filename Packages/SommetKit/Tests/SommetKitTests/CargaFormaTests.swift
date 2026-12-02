import Foundation
import Testing

@testable import SommetKit

@Suite("Carga y forma (CTL, ATL, TSB)")
struct CargaFormaTests {
    var calendario: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        return c
    }

    func dia(_ n: Int, hora: Int = 18) -> Date {
        let base = calendario.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: hora)) ?? .distantPast
        return calendario.date(byAdding: .day, value: n, to: base) ?? .distantPast
    }

    @Test("Un solo día de 100 TSS desde cero: CTL y ATL suben con sus constantes de 42 y 7 días")
    func unDia() {
        let serie = CargaForma.serie(
            cargas: [Carga(fecha: dia(0), tss: 100)], desde: dia(0), hasta: dia(1), calendario: calendario)
        #expect(serie.count == 2)
        #expect(abs(serie[0].ctl - 100 * (1 - exp(-1.0 / 42))) < 1e-9)
        #expect(abs(serie[0].atl - 100 * (1 - exp(-1.0 / 7))) < 1e-9)
        #expect(abs(serie[0].tsb - (serie[0].ctl - serie[0].atl)) < 1e-9)
        // El día siguiente, sin carga, solo bajan.
        #expect(abs(serie[1].ctl - serie[0].ctl * exp(-1.0 / 42)) < 1e-9)
        #expect(serie[1].tss == 0)
    }

    @Test("Con la misma carga todos los días, CTL y ATL tienden a ella y la forma a cero")
    func constante() {
        let cargas = (0..<400).map { Carga(fecha: dia($0), tss: 80) }
        let serie = CargaForma.serie(cargas: cargas, desde: dia(0), hasta: dia(399), calendario: calendario)
        let ultimo = serie[serie.count - 1]
        #expect(abs(ultimo.ctl - 80) < 0.01)
        #expect(abs(ultimo.atl - 80) < 0.01)
        #expect(abs(ultimo.tsb) < 0.01)
    }

    @Test("Dos actividades el mismo día se suman; las de antes del rango cuentan para empezar")
    func sumaYHistoria() {
        let cargas = [
            Carga(fecha: dia(-3), tss: 60), Carga(fecha: dia(0, hora: 9), tss: 50),
            Carga(fecha: dia(0, hora: 19), tss: 30),
        ]
        let serie = CargaForma.serie(cargas: cargas, desde: dia(0), hasta: dia(0), calendario: calendario)
        #expect(serie.count == 1)
        #expect(serie[0].tss == 80)
        let sinHistoria = CargaForma.serie(
            cargas: Array(cargas.dropFirst()), desde: dia(0), hasta: dia(0), calendario: calendario)
        #expect(serie[0].ctl > sinHistoria[0].ctl)
    }

    @Test("Valores de partida (p. ej. los de intervals.icu el día anterior)")
    func inicial() {
        let serie = CargaForma.serie(
            cargas: [], desde: dia(0), hasta: dia(0), calendario: calendario, inicial: Forma(ctl: 42, atl: 30))
        #expect(abs(serie[0].ctl - 42 * exp(-1.0 / 42)) < 1e-9)
        #expect(abs(serie[0].atl - 30 * exp(-1.0 / 7)) < 1e-9)
    }

    @Test("Estado de forma según el TSB, con los tramos de intervals.icu")
    func estado() {
        #expect(EstadoForma(tsb: 30) == .transicion)
        #expect(EstadoForma(tsb: 10) == .fresco)
        #expect(EstadoForma(tsb: 0) == .neutro)
        #expect(EstadoForma(tsb: -20) == .optimo)
        #expect(EstadoForma(tsb: -35) == .riesgoAlto)
        #expect(EstadoForma.optimo.nombre == "Óptimo")
        #expect(EstadoForma.riesgoAlto.explicacion == "Mucha fatiga acumulada: toca suavizar unos días.")
        #expect(Formato.conSigno(2.6) == "+3")
        #expect(Formato.conSigno(-1.6) == "−2")
        #expect(Formato.conSigno(0.2) == "0")
    }
}

@Suite("Salidas exteriores")
struct SalidasExterioresTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 816_000_000)

    @Test("Fuera las subidas de SOMMET y las que coinciden con una sesión de la app")
    func sinDuplicados() {
        let actividades = [
            ActividadExterna(
                id: "i1", inicio: t0, nombre: "Sweet spot", tipo: "VirtualRide", segundos: 3600, carga: 70,
                idExterno: "sommet-ABC"),
            ActividadExterna(
                id: "i2", inicio: t0.addingTimeInterval(86_400 + 90), nombre: "Ciclismo en sala", tipo: "VirtualRide",
                segundos: 3600, carga: 60, idExterno: "25209687096"),
            ActividadExterna(
                id: "i3", inicio: t0.addingTimeInterval(2 * 86_400), nombre: "Gravel por el monte", tipo: "GravelRide",
                segundos: 10_800, carga: 160, idExterno: nil),
        ]
        let sesiones = [t0, t0.addingTimeInterval(86_400)]
        let fuera = ActividadExterna.exteriores(actividades, iniciosSesiones: sesiones)
        #expect(fuera.map(\.id) == ["i3"])
    }

    @Test("Sin carga calculada no cuenta (se queda fuera)")
    func sinCarga() {
        let a = ActividadExterna(
            id: "i4", inicio: t0, nombre: "Paseo", tipo: "Walk", segundos: 1800, carga: nil, idExterno: nil)
        #expect(ActividadExterna.exteriores([a], iniciosSesiones: []).isEmpty)
    }
}
