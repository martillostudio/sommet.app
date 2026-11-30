import CoreText
import Foundation
import Testing

@testable import SommetDesign

@Suite("Tipografía")
struct TipografiaTests {
    @Test("Las cinco fuentes se registran y se pueden usar por su nombre", arguments: Fuentes.nombres)
    func registradas(nombre: String) {
        Fuentes.registrar()
        let fuente = CTFontCreateWithName(nombre as CFString, 56, nil)
        #expect(CTFontCopyPostScriptName(fuente) as String == nombre)
    }

    @Test("La licencia (OFL) va con las fuentes")
    func licencia() throws {
        let url = try #require(
            Bundle.module.url(forResource: "OFL-Geist", withExtension: "txt", subdirectory: "Fuentes"))
        let texto = try String(contentsOf: url, encoding: .utf8)
        #expect(texto.contains("SIL Open Font License"))
    }

    @Test("Cifra protagonista: Geist Pixel Square, 56 pt como mínimo")
    func cifra() {
        #expect(EstiloTexto.cifraProtagonista.fuente == "GeistPixel-Square")
        #expect(EstiloTexto.cifraProtagonista.tamano >= 56)
        #expect(CifraProtagonista.tamanoMinimo == 56)
    }

    @Test("Sans 400/500 para hablar; Mono para datos y etiquetas (estas, en mayúsculas)")
    func estilos() {
        #expect(EstiloTexto.texto.fuente == "Geist-Regular")
        #expect(EstiloTexto.titulo.fuente == "Geist-Medium")
        #expect(EstiloTexto.dato.fuente.hasPrefix("GeistMono"))
        #expect(EstiloTexto.etiqueta.fuente.hasPrefix("GeistMono"))
        #expect(EstiloTexto.etiqueta.mayusculas)
        // Las unidades se escriben como en el manual: «92 rpm».
        #expect(!EstiloTexto.dato.mayusculas)
        #expect(!EstiloTexto.unidad.mayusculas)
        #expect(!EstiloTexto.texto.mayusculas)
        for estilo in EstiloTexto.allCases {
            #expect(!estilo.fuente.contains("Bold"))
            #expect(!estilo.fuente.contains("Italic"))
        }
    }
}
