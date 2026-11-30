import Foundation
import ImageIO
import SwiftUI
import Testing

@testable import SommetDesign

@MainActor
@Suite("Galería")
struct GaleriaTests {
    /// Dibuja la galería entera fuera de pantalla. Con `SOMMET_GALERIA_PNG=/ruta.png` la guarda
    /// para revisarla (`make galeria-png`).
    @Test("La galería se dibuja en día y noche")
    func dibuja() throws {
        Fuentes.registrar()
        let renderer = ImageRenderer(content: GaleriaView(desplazable: false).frame(width: 1280))
        renderer.scale = 1
        let imagen = try #require(renderer.cgImage)
        #expect(imagen.width == 1280)
        #expect(imagen.height > 800)
        // Hay tinta: texto oscuro en la columna de día y claro en la de noche.
        let (dia, noche) = try tinta(imagen)
        #expect(dia > 2000, "La columna de día está vacía")
        #expect(noche > 2000, "La columna de noche está vacía")

        if let ruta = ProcessInfo.processInfo.environment["SOMMET_GALERIA_PNG"] {
            renderer.scale = 2
            let grande = try #require(renderer.cgImage)
            let destino = try #require(
                CGImageDestinationCreateWithURL(URL(fileURLWithPath: ruta) as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(destino, grande, nil)
            #expect(CGImageDestinationFinalize(destino))
        }
    }

    /// Píxeles oscuros en la mitad izquierda (día) y claros en la derecha (noche).
    private func tinta(_ imagen: CGImage) throws -> (dia: Int, noche: Int) {
        let w = imagen.width
        let h = imagen.height
        var pixeles = [UInt8](repeating: 0, count: w * h * 4)
        let contexto = try #require(
            CGContext(
                data: &pixeles, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        contexto.draw(imagen, in: CGRect(x: 0, y: 0, width: w, height: h))
        var dia = 0
        var noche = 0
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2) {
                let i = (y * w + x) * 4
                let luz = (Int(pixeles[i]) + Int(pixeles[i + 1]) + Int(pixeles[i + 2])) / 3
                if x < w / 2, luz < 120 { dia += 1 }
                if x >= w / 2, luz > 150 { noche += 1 }
            }
        }
        return (dia, noche)
    }

    @Test("Cada icono tiene trazos dentro de la retícula de 24")
    func iconos() {
        for icono in Icono.allCases {
            #expect(!icono.trazos.isEmpty, "\(icono)")
            for trazo in icono.trazos {
                for p in trazo.puntos {
                    #expect((0...24).contains(p.x) && (0...24).contains(p.y), "\(icono) se sale de la retícula")
                }
            }
        }
    }
}
