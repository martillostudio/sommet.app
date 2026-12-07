import Foundation
import Testing

@testable import SommetKit

@Suite("Puertos precargados")
struct PuertosTests {
    static func gpx(nombre: String, vertiente: String?) -> String {
        RutaTests.gpx(nombre: nombre).replacingOccurrences(
            of: "<name>\(nombre)</name>",
            with: "<name>\(nombre)</name>" + (vertiente.map { "<desc>\($0)</desc>" } ?? ""))
    }

    static func carpeta(_ archivos: [String: String]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (nombre, texto) in archivos { try Data(texto.utf8).write(to: url.appendingPathComponent(nombre)) }
        return url
    }

    @Test("La descripción del track es la vertiente")
    func descripcion() throws {
        let ruta = try Ruta(gpx: Data(Self.gpx(nombre: "Angliru", vertiente: "desde La Vega (Riosa)").utf8))
        #expect(ruta.nombre == "Angliru")
        #expect(ruta.descripcion == "desde La Vega (Riosa)")
        #expect(try Ruta(gpx: Data(RutaTests.gpx().utf8)).descripcion == nil)
    }

    @Test("Catálogo: lee los GPX, ignora lo que no se puede leer y ordena por nombre y vertiente")
    func catalogo() throws {
        let carpeta = try Self.carpeta([
            "b.gpx": Self.gpx(nombre: "Tourmalet", vertiente: "desde Luz-Saint-Sauveur"),
            "a.gpx": Self.gpx(nombre: "Tourmalet", vertiente: "desde Sainte-Marie-de-Campan"),
            "c.gpx": Self.gpx(nombre: "Angliru", vertiente: "desde La Vega (Riosa)"),
            "roto.gpx": "<gpx></gpx>",
            "notas.txt": "nada",
        ])
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let archivos = try FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)
        let puertos = Puerto.catalogo(archivos)
        #expect(puertos.map(\.nombre) == ["Angliru", "Tourmalet", "Tourmalet"])
        #expect(
            puertos.map(\.vertiente) == [
                "desde La Vega (Riosa)", "desde Luz-Saint-Sauveur", "desde Sainte-Marie-de-Campan",
            ])
        #expect(puertos[0].id == "c")
        #expect(puertos[0].titulo == "Angliru desde La Vega (Riosa)")
    }

    @Test("Media de la subida: de la altitud del inicio a la de la cima")
    func media() throws {
        let ruta = try Ruta(gpx: Data(RutaTests.gpx().utf8))
        let puerto = Puerto(id: "p", ruta: ruta)
        #expect(abs(puerto.pendienteMedia - 4.0) < 0.2)  // 60 m en 1,5 km
        #expect(puerto.vertiente == nil)
        #expect(puerto.titulo == "Subida de prueba")
    }

    /// Los GPX que lleva la app, generados con `make puertos`: que se lean y que sean subidas creíbles.
    @Test("Los puertos de la app se leen y son subidas")
    func puertosDeLaApp() throws {
        let carpeta = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Resources/Puertos", isDirectory: true)
        let archivos = try FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "gpx" }
        let puertos = Puerto.catalogo(archivos)
        #expect(!puertos.isEmpty)
        #expect(puertos.count == archivos.count)
        for p in puertos {
            #expect(p.vertiente != nil, "\(p.id) sin vertiente")
            #expect(p.ruta.distancia > 1000, "\(p.id) demasiado corto")
            #expect(p.pendienteMedia > 2 && p.pendienteMedia < 20, "\(p.id): media \(p.pendienteMedia) %")
        }
        let angliru = try #require(puertos.first { $0.id == "angliru-riosa" })
        #expect(abs(angliru.ruta.distancia - 12_400) < 300)
        #expect(abs(angliru.pendienteMedia - 10.1) < 0.5)
    }
}
