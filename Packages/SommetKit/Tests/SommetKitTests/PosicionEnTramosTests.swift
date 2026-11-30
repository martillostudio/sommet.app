import Testing

@testable import SommetKit

@Suite("Posición en un entreno")
struct PosicionEnTramosTests {
    let tramos = [
        Tramo(longitud: 600, valor: 0.55), Tramo(longitud: 300, valor: 0.9), Tramo(longitud: 120, valor: 0.5),
    ]

    @Test("Al empezar: primer tramo entero por delante")
    func inicio() {
        let p = PosicionEnTramos(tramos: tramos, transcurrido: 0)
        #expect(p.indice == 0)
        #expect(p.quedaEnTramo == 600)
        #expect(p.siguiente == 1)
        #expect(p.total == 1020)
    }

    @Test("A mitad del segundo tramo")
    func mitad() {
        let p = PosicionEnTramos(tramos: tramos, transcurrido: 750)
        #expect(p.indice == 1)
        #expect(p.quedaEnTramo == 150)
        #expect(p.siguiente == 2)
        #expect(p.queda == 270)
    }

    @Test("En el último tramo no hay siguiente; al pasarse, terminado")
    func final() {
        #expect(PosicionEnTramos(tramos: tramos, transcurrido: 950).siguiente == nil)
        let fin = PosicionEnTramos(tramos: tramos, transcurrido: 1020)
        #expect(fin.terminado)
        #expect(fin.indice == nil)
        #expect(fin.queda == 0)
    }

    @Test("El cambio de tramo es exacto en el borde")
    func borde() {
        #expect(PosicionEnTramos(tramos: tramos, transcurrido: 599.9).indice == 0)
        #expect(PosicionEnTramos(tramos: tramos, transcurrido: 600).indice == 1)
    }

    @Test("Sin tramos: terminado")
    func vacio() {
        #expect(PosicionEnTramos(tramos: [], transcurrido: 0).terminado)
    }
}
