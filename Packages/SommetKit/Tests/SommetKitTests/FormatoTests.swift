import Testing

@testable import SommetKit

@Suite("Formato de cifras")
struct FormatoTests {
    /// Espacio fino que no se parte entre cifra y unidad.
    let e = "\u{00A0}"

    @Test("Potencia, cadencia y pulso: enteros con espacio antes de la unidad")
    func enteros() {
        #expect(Formato.potencia(185).texto == "185\(e)W")
        #expect(Formato.cadencia(91.6).texto == "92\(e)rpm")
        #expect(Formato.pulso(142).texto == "142\(e)ppm")
        #expect(Formato.energia(742.4).texto == "742\(e)kJ")
    }

    @Test("Valor y unidad por separado, para los datos en mono")
    func partes() {
        let m = Formato.potencia(185)
        #expect(m.valor == "185")
        #expect(m.unidad == "W")
    }

    @Test("Sin dato: raya")
    func sinDato() {
        #expect(Formato.potencia(nil).valor == "—")
        #expect(Formato.cadencia(nil).texto == "—\(e)rpm")
        #expect(Formato.pulso(nil).valor == "—")
    }

    @Test("Coma decimal")
    func comaDecimal() {
        #expect(Formato.pendiente(3.44).texto == "3,4\(e)%")
        #expect(Formato.velocidad(32.46).texto == "32,5\(e)km/h")
        #expect(Formato.pendiente(0).texto == "0,0\(e)%")
    }

    @Test("Negativos con signo menos tipográfico, y sin «−0,0»")
    func negativos() {
        #expect(Formato.pendiente(-2).texto == "\u{2212}2,0\(e)%")
        #expect(Formato.pendiente(-0.04).texto == "0,0\(e)%")
    }

    @Test("Distancia: metros por debajo de 1 km")
    func distancia() {
        #expect(Formato.distancia(850).texto == "850\(e)m")
        #expect(Formato.distancia(12_345).texto == "12,3\(e)km")
        #expect(Formato.distancia(999.6).texto == "1,0\(e)km")
    }

    @Test("Duración: m:ss o h:mm:ss")
    func duracion() {
        #expect(Formato.duracion(0) == "0:00")
        #expect(Formato.duracion(45 * 60 + 7) == "45:07")
        #expect(Formato.duracion(3723) == "1:02:03")
        #expect(Formato.duracion(59.6) == "1:00")
    }

    @Test("Porcentaje de una fracción")
    func porcentaje() {
        #expect(Formato.porcentaje(0.85).texto == "85\(e)%")
    }

    @Test("Sin separador de miles")
    func miles() {
        #expect(Formato.energia(1250).texto == "1250\(e)kJ")
    }
}
