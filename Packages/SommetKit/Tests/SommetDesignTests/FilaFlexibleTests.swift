import CoreGraphics
import Testing

@testable import SommetDesign

@Suite("Fila flexible")
struct FilaFlexibleTests {
    let tres = [CGSize(width: 100, height: 40), CGSize(width: 100, height: 50), CGSize(width: 100, height: 40)]

    @Test("Si cabe, todo en una fila")
    func unaFila() {
        let r = FilaFlexible.colocar(tres, ancho: 400, espacio: 20, entreLineas: 10)
        #expect(r.posiciones == [CGPoint(x: 0, y: 0), CGPoint(x: 120, y: 0), CGPoint(x: 240, y: 0)])
        #expect(r.tamano == CGSize(width: 340, height: 50))
    }

    @Test("Si no cabe, salta de línea; cada línea tan alta como su elemento más alto")
    func variasFilas() {
        let r = FilaFlexible.colocar(tres, ancho: 230, espacio: 20, entreLineas: 10)
        #expect(r.posiciones == [CGPoint(x: 0, y: 0), CGPoint(x: 120, y: 0), CGPoint(x: 0, y: 60)])
        #expect(r.tamano == CGSize(width: 220, height: 100))
    }

    @Test("Un elemento más ancho que la fila va solo en su línea")
    func muyAncho() {
        let r = FilaFlexible.colocar(
            [CGSize(width: 50, height: 10), CGSize(width: 500, height: 10)], ancho: 200, espacio: 10, entreLineas: 5)
        #expect(r.posiciones == [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 15)])
    }

    @Test("Sin ancho propuesto, una sola fila")
    func sinAncho() {
        let r = FilaFlexible.colocar(tres, ancho: nil, espacio: 20, entreLineas: 10)
        #expect(r.tamano.height == 50)
    }
}
