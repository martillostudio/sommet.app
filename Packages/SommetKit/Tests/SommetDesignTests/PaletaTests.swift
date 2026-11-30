import Testing

@testable import SommetDesign

@Suite("Paleta")
struct PaletaTests {
    @Test("Convierte un hexadecimal en componentes sRGB")
    func hex() {
        let hielo = ColorHex(0x3874AE)
        #expect(hielo.rojo == 0x38 / 255.0)
        #expect(hielo.verde == 0x74 / 255.0)
        #expect(hielo.azul == 0xAE / 255.0)
    }

    @Test("Fondo: papel de día, #0F0F0E de noche (nunca negro puro)")
    func fondo() {
        #expect(Paleta.fondo.dia == ColorHex(0xFFFFFF))
        #expect(Paleta.fondo.noche == ColorHex(0x0F0F0E))
        #expect(Paleta.fondo.noche != ColorHex(0x000000))
    }

    @Test("Texto: negro #141414 de día, #E8E7E3 de noche (nunca blanco puro)")
    func texto() {
        #expect(Paleta.texto.dia == ColorHex(0x141414))
        #expect(Paleta.texto.noche == ColorHex(0xE8E7E3))
        #expect(Paleta.texto.noche != ColorHex(0xFFFFFF))
    }

    @Test("Registra con su propia categoría")
    func categoria() {
        #expect(Modulo.categoria == .diseno)
    }
}
