import Testing

@testable import SommetKit

@Suite("Zonas desde el perfil")
struct TablaZonasTests {
    @Test("Potencia: 7 zonas tipo Coggan en vatios, sin solaparse")
    func potencia() {
        let z = TablaZonas.potencia(ftp: 200, limites: [0.55, 0.75, 0.90, 1.05, 1.20, 1.50])
        #expect(
            z.map(\.nombre) == [
                "Recuperación", "Resistencia", "Tempo", "Umbral", "VO2max", "Anaeróbico", "Neuromuscular",
            ])
        #expect(z.map(\.etiqueta) == ["Z1", "Z2", "Z3", "Z4", "Z5", "Z6", "Z7"])
        #expect(
            z.map(\.rango) == [
                "hasta 109 W", "110–149 W", "150–179 W", "180–209 W", "210–239 W", "240–299 W", "desde 300 W",
            ])
    }

    @Test("Pulso: 5 zonas en ppm con la FC máxima; sin FC máxima, ninguna")
    func pulso() {
        let z = TablaZonas.pulso(fcMax: 185, limites: [0.60, 0.70, 0.80, 0.90])
        #expect(z.map(\.etiqueta) == ["Z1", "Z2", "Z3", "Z4", "Z5"])
        #expect(z.map(\.rango) == ["hasta 110 ppm", "111–129 ppm", "130–147 ppm", "148–166 ppm", "desde 167 ppm"])
        #expect(TablaZonas.pulso(fcMax: nil, limites: [0.60, 0.70, 0.80, 0.90]).isEmpty)
    }
}

@Suite("Resultado del test de FTP")
struct ResultadoTestFTPTests {
    /// Rampa: 5' a 100 W y luego 1' a cada escalón hasta 320 W.
    var rampa: [Int?] {
        Array(repeating: 100, count: 300)
            + stride(from: 110, through: 320, by: 10).flatMap { Array(repeating: $0, count: 60) }
    }

    @Test("Rampa: 75 % del mejor minuto, con el cambio frente al FTP de ahora")
    func rampaPropone() {
        let r = ResultadoTestFTP(test: .ramp, potencias: rampa, ftpActual: 230)
        #expect(r.estimado == 240)
        #expect(r.texto == "FTP estimado: 240 W (ahora 230 W, +4 %).")
        #expect(r.aviso == nil)
        #expect(r.proponeCambio)
    }

    @Test("20 minutos: 95 % de la mejor media de 20'")
    func veinte() {
        let p: [Int?] =
            Array(repeating: 120, count: 900) + Array(repeating: 250, count: 1200) + Array(repeating: 100, count: 300)
        let r = ResultadoTestFTP(test: .twentyMinutes, potencias: p, ftpActual: 240)
        #expect(r.estimado == 238)
        #expect(r.texto == "FTP estimado: 238 W (ahora 240 W, −1 %).")
    }

    @Test("Test cortado antes de tiempo: no hay estimación y se dice por qué")
    func incompleto() {
        let r = ResultadoTestFTP(test: .twentyMinutes, potencias: Array(repeating: 250, count: 900), ftpActual: 240)
        #expect(r.estimado == nil)
        #expect(!r.proponeCambio)
        #expect(r.texto == "Sin estimación: hacen falta 20 minutos seguidos a tope y el test duró menos.")
    }

    @Test("Un cambio de más del 15 % se propone con aviso")
    func cambioGrande() {
        let r = ResultadoTestFTP(test: .ramp, potencias: rampa, ftpActual: 185)
        #expect(r.estimado == 240)
        #expect(r.aviso == "Es un cambio grande (+30 %). Úsalo solo si el test fue a tope y sin cortes.")
    }

    @Test("Igual que el FTP de ahora: no hay nada que cambiar")
    func igual() {
        let r = ResultadoTestFTP(test: .ramp, potencias: rampa, ftpActual: 240)
        #expect(!r.proponeCambio)
        #expect(r.texto == "FTP estimado: 240 W, igual que ahora.")
    }
}
