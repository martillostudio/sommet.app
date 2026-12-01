import Testing

@testable import SommetKit

@Suite("Guía de cada tramo")
struct GuiaTramoTests {
    let limites = [0.60, 0.70, 0.80, 0.90]

    func tramo(_ inicio: Double, _ fin: Double? = nil, segundos: Int = 600, rpm: Int? = nil) -> WorkoutSegment {
        WorkoutSegment(
            id: 0, startSeconds: 0, durationSeconds: segundos, startPower: inicio, endPower: fin ?? inicio,
            cadence: rpm)
    }

    @Test("Tempo al 83 % con FTP 185 y FC máx. 185: 154 W, Z3 130–148 ppm, ideal 90 rpm")
    func tempo() {
        let g = GuiaTramo(tramo: tramo(0.83), ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoVatios == "154 W")
        #expect(g.textoPulso == "Z3 · 130–148 ppm")
        #expect(g.textoCadencia == "Ideal 90 · 85–95 rpm")
    }

    @Test("Z2 al 68 %: Z2 de pulso")
    func z2() {
        let g = GuiaTramo(tramo: tramo(0.68), ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoPulso == "Z2 · 111–130 ppm")
    }

    @Test("Descanso suave: hasta el final de Z2")
    func descanso() {
        let g = GuiaTramo(tramo: tramo(0.55, segundos: 300), ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoPulso == "Z1–Z2 · hasta 130 ppm")
        #expect(g.textoCadencia == "Ideal 92 · 85–100 rpm")
    }

    @Test("Fuerza a 55 rpm: ideal 55, 50–60")
    func fuerza() {
        let g = GuiaTramo(tramo: tramo(0.85, rpm: 55), ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoCadencia == "Ideal 55 · 50–60 rpm")
    }

    @Test("Rampa: vatios de principio a fin")
    func rampa() {
        let g = GuiaTramo(tramo: tramo(0.6, 0.4), ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoVatios == "111→74 W")
    }

    @Test("Sin zona de pulso en tramos cortos, libres o sin FC máxima")
    func sinPulso() {
        #expect(
            GuiaTramo(tramo: tramo(1.18, segundos: 120), ftp: 185, fcMax: 185, limitesPulso: limites).zonaPulso == nil)
        #expect(GuiaTramo(tramo: tramo(0.83), ftp: 185, fcMax: nil, limitesPulso: limites).zonaPulso == nil)
        let libre = WorkoutSegment(id: 0, startSeconds: 0, durationSeconds: 600, startPower: nil, endPower: nil)
        let g = GuiaTramo(tramo: libre, ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoVatios == "libre")
        #expect(g.zonaPulso == nil)
    }

    @Test("Z2 con juegos de cadencia: los tramos cortos de Z2 forman un bloque con zona de pulso")
    func bloque() throws {
        let w = try #require(Workout.library.first { $0.id == "z2-cadencias-60" })
        // Tramo 2: 2' a 100 rpm dentro del bloque de Z2 que sigue al calentamiento.
        let g = w.guia(2, ftp: 185, fcMax: 185, limitesPulso: limites)
        #expect(g.textoPulso == "Z2 · 111–130 ppm")
        #expect(g.textoCadencia == "Ideal 100 · 95–105 rpm")
        let bloque = try #require(w.bloquePulso(2))
        #expect(bloque.inicio == 0)  // el calentamiento acaba al 65 %: también es Z2
        #expect(bloque.duracion >= 40 * 60)
    }

    @Test("30/30: los intervalos cortos no tienen zona de pulso")
    func treintaTreinta() throws {
        let w = try #require(Workout.library.first { $0.id == "vo2-30-30" })
        let i = try #require(w.segments.firstIndex { ($0.startPower ?? 0) > 1.1 })
        #expect(w.guia(i, ftp: 185, fcMax: 185, limitesPulso: limites).zonaPulso == nil)
    }
}
