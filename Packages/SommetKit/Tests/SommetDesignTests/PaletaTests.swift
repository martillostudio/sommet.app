import SommetKit
import SwiftUI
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

    @Test("Base de día del manual")
    func dia() {
        #expect(Paleta.fondo.dia == ColorHex(0xFFFFFF))
        #expect(Paleta.texto.dia == ColorHex(0x141414))
        #expect(Paleta.filete.dia == ColorHex(0xD9D9D6))
        #expect(Paleta.grises.map(\.dia) == [0xC2C2BF, 0xA8A8A5, 0x6E6E6B, 0x3C3C3A].map(ColorHex.init))
    }

    @Test("Modo noche del manual")
    func noche() {
        #expect(Paleta.fondo.noche == ColorHex(0x0F0F0E))
        #expect(Paleta.superficie.noche == ColorHex(0x181817))
        #expect(Paleta.superficieElevada.noche == ColorHex(0x232322))
        #expect(Paleta.filete.noche == ColorHex(0x2E2E2C))
        #expect(Paleta.texto.noche == ColorHex(0xE8E7E3))
        #expect(Paleta.textoSecundario.noche == ColorHex(0xA8A8A5))
        #expect(Paleta.textoTerciario.noche == ColorHex(0x6E6E6B))
    }

    @Test("De noche nunca negro ni blanco puros")
    func nochePura() {
        for token in Paleta.todos {
            #expect(token.noche != ColorHex(0x000000))
            #expect(token.noche != ColorHex(0xFFFFFF))
        }
    }

    @Test("Una señal por estación, de día y de noche")
    func senales() {
        #expect(Senal.color(.invierno).dia == ColorHex(0x3874AE))
        #expect(Senal.color(.primavera).dia == ColorHex(0x5E9E3A))
        #expect(Senal.color(.verano).dia == ColorHex(0xE3AE2B))
        #expect(Senal.color(.otono).dia == ColorHex(0xBF5129))
        #expect(Senal.color(.invierno).noche == ColorHex(0x5E97D1))
        #expect(Senal.color(.primavera).noche == ColorHex(0x7DB956))
        #expect(Senal.color(.verano).noche == ColorHex(0xE3AE2B))
        #expect(Senal.color(.otono).noche == ColorHex(0xDB6A40))
    }

    @Test("Escala de grises para zonas: cinco pasos, de claro a oscuro de día")
    func escala() {
        #expect(Paleta.escala(1).dia == ColorHex(0xC2C2BF))
        #expect(Paleta.escala(5).dia == ColorHex(0x141414))
        #expect(Paleta.escala(7) == Paleta.escala(5))
        #expect(Paleta.escala(0) == Paleta.escala(1))
    }

    @Test("Se resuelve según el modo del entorno")
    func resolver() {
        var claro = EnvironmentValues()
        claro.colorScheme = .light
        var oscuro = EnvironmentValues()
        oscuro.colorScheme = .dark
        let dia = Paleta.fondo.resolve(in: claro)
        let noche = Paleta.fondo.resolve(in: oscuro)
        #expect(dia.red == 1)
        #expect(abs(Double(noche.red) - 0x0F / 255.0) < 0.001)
    }

    @Test("Registra con su propia categoría")
    func categoria() {
        #expect(Modulo.categoria == .diseno)
    }
}
