import Foundation
import Testing

@testable import SommetKit

@Suite("Mapa de botones")
struct MapaBotonesTests {
    @Test("Por defecto: + / − marchas, A pausa, B saltar, Y/Z intensidad")
    func porDefecto() {
        let m = MapaBotones.porDefecto
        #expect(m.accion(para: .shiftUpRight) == .marchaMas)
        #expect(m.accion(para: .shiftDownLeft) == .marchaMenos)
        // El «−» real del Click V2 izquierdo.
        #expect(m.accion(para: .shiftUpLeft) == .marchaMenos)
        #expect(m.accion(para: .a) == .pausa)
        #expect(m.accion(para: .b) == .saltarIntervalo)
        #expect(m.accion(para: .y) == .intensidadMas)
        #expect(m.accion(para: .z) == .intensidadMenos)
        #expect(m.accion(para: .up) == nil)
    }

    @Test("Una pulsación con varios botones da varias acciones, en orden fijo")
    func varios() {
        #expect(MapaBotones.porDefecto.acciones(para: [.a, .shiftUpRight]) == [.marchaMas, .pausa])
    }

    @Test("Reasignar un botón y quitarlo")
    func reasignar() {
        var m = MapaBotones.porDefecto
        m.asignar(.up, a: .marchaMas)
        #expect(m.botones(de: .marchaMas) == [.up, .shiftUpRight])
        m.asignar(.a, a: nil)
        #expect(m.accion(para: .a) == nil)
        m.asignar(.b, a: .pausa)
        #expect(m.accion(para: .b) == .pausa)
        #expect(m.botones(de: .saltarIntervalo).isEmpty)
    }

    @Test("Se guarda y se lee (Codable)")
    func codable() throws {
        var m = MapaBotones.porDefecto
        m.asignar(.left, a: .marchaMenos)
        let data = try JSONEncoder().encode(m)
        #expect(try JSONDecoder().decode(MapaBotones.self, from: data) == m)
    }

    @Test("Respaldo: marchas, pausa y saltar también en el Click derecho")
    func respaldo() {
        let m = MapaBotones.respaldoDerecho
        for accion in [AccionMando.marchaMas, .marchaMenos, .pausa, .saltarIntervalo] {
            #expect(m.botones(de: accion).contains { !$0.isLeftSide }, "\(accion) no está en el derecho")
        }
        // Lo del izquierdo sigue funcionando si el izquierdo responde.
        #expect(m.accion(para: .shiftDownLeft) == .marchaMenos)
        // El «−» real del Click V2 izquierdo.
        #expect(m.accion(para: .shiftUpLeft) == .marchaMenos)
        #expect(m.accion(para: .z) == .marchaMenos)
    }

    @Test("Lado de cada botón")
    func ladoBoton() {
        #expect(ZwiftButton.left.isLeftSide)
        #expect(ZwiftButton.shiftDownLeft.isLeftSide)
        #expect(!ZwiftButton.a.isLeftSide)
        #expect(!ZwiftButton.shiftUpRight.isLeftSide)
    }

    @Test("Cada acción tiene nombre en español")
    func nombres() {
        #expect(AccionMando.saltarIntervalo.nombre == "Saltar intervalo")
        #expect(AccionMando.allCases.allSatisfy { !$0.nombre.isEmpty })
    }

    @Test("Nombre de un botón suelto")
    func nombreBoton() {
        #expect(ZwiftButton.shiftUpRight.names == ["marcha+ dcha"])
    }
}
