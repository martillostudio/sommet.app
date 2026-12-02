import Foundation
import Testing

@testable import SommetKit

@Suite("Rutas GPX")
struct RutaTests {
    /// Una subida recta hacia el norte: 0,009° de latitud ≈ 1 km, de 100 a 160 m (6 %), y luego llano.
    static func gpx(nombre: String = "Subida de prueba", etiqueta: String = "trkpt") -> String {
        var puntos = ""
        for i in 0...20 {
            let lat = 42.0 + Double(i) * 0.00045  // ≈ 50 m
            let ele = i <= 20 ? 100.0 + Double(i) * 3 : 160
            puntos += "<\(etiqueta) lat=\"\(lat)\" lon=\"-2.0\"><ele>\(ele)</ele></\(etiqueta)>\n"
        }
        for i in 1...10 {
            let lat = 42.009 + Double(i) * 0.00045
            puntos += "<\(etiqueta) lat=\"\(lat)\" lon=\"-2.0\"><ele>160</ele></\(etiqueta)>\n"
        }
        let contenedor =
            etiqueta == "trkpt"
            ? ("<trk><name>\(nombre)</name><trkseg>", "</trkseg></trk>") : ("<rte><name>\(nombre)</name>", "</rte>")
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <gpx version="1.1" creator="prueba" xmlns="http://www.topografix.com/GPX/1/1">
            \(contenedor.0)
            \(puntos)
            \(contenedor.1)
            </gpx>
            """
    }

    @Test("Lee nombre y puntos de un track (Garmin, Strava, Wikiloc)")
    func leerTrack() throws {
        let ruta = try Ruta(gpx: Data(Self.gpx().utf8))
        #expect(ruta.nombre == "Subida de prueba")
        #expect(ruta.puntos.count == 31)
        #expect(ruta.puntos[0].latitud == 42.0)
        #expect(ruta.puntos[0].altitud == 100)
    }

    @Test("Lee también rutas (rtept, como las de Komoot)")
    func leerRuta() throws {
        let ruta = try Ruta(gpx: Data(Self.gpx(etiqueta: "rtept").utf8))
        #expect(ruta.puntos.count == 31)
    }

    @Test("Distancia por el camino (≈ 1,5 km) y desnivel positivo (60 m)")
    func distanciaYDesnivel() throws {
        let ruta = try Ruta(gpx: Data(Self.gpx().utf8))
        #expect(abs(ruta.distancia - 1501) < 5)
        #expect(abs(ruta.desnivelPositivo - 60) < 3)
    }

    @Test("Pendiente: ≈ 6 % en la subida, ≈ 0 en el llano, con transición suave")
    func pendiente() throws {
        let ruta = try Ruta(gpx: Data(Self.gpx().utf8))
        #expect(abs(ruta.pendiente(en: 500) - 6) < 0.3)
        #expect(abs(ruta.pendiente(en: 1400)) < 0.3)
        let cambio = ruta.pendiente(en: 1000)
        #expect(cambio > 0 && cambio < 6)
        // Fuera de la ruta, la del extremo.
        #expect(abs(ruta.pendiente(en: -10) - ruta.pendiente(en: 0)) < 0.001)
        #expect(abs(ruta.pendiente(en: 5000) - ruta.pendiente(en: ruta.distancia)) < 0.001)
    }

    @Test("El ruido de altitud se suaviza: un pico de 8 m en un punto no da una pared")
    func suavizado() throws {
        var texto = Self.gpx()
        texto = texto.replacingOccurrences(of: "<ele>130.0</ele>", with: "<ele>138.0</ele>")
        let ruta = try Ruta(gpx: Data(texto.utf8))
        let maximo = stride(from: 0.0, through: ruta.distancia, by: 10).map { ruta.pendiente(en: $0) }.max() ?? 0
        #expect(maximo < 10)
    }

    @Test("Tramos para el perfil: longitud en metros y pendiente en %")
    func tramos() throws {
        let ruta = try Ruta(gpx: Data(Self.gpx().utf8))
        let t = ruta.tramos(cada: 100)
        #expect(abs(t.reduce(0) { $0 + $1.longitud } - ruta.distancia) < 0.01)
        #expect(abs(t[2].valor - 6) < 0.5)
        #expect(abs((t.last?.valor ?? 9)) < 0.5)
    }

    @Test("Sin puntos: error que dice qué hacer")
    func vacio() {
        #expect(throws: Ruta.Error.sinPuntos) { try Ruta(gpx: Data("<gpx></gpx>".utf8)) }
        #expect(
            Ruta.Error.sinPuntos.mensaje
                == "El GPX no tiene puntos con altitud. Exporta la ruta como track con altitud.")
    }

    @Test("Sin nombre: el del archivo")
    func sinNombre() throws {
        let texto = Self.gpx().replacingOccurrences(of: "<name>Subida de prueba</name>", with: "")
        let ruta = try Ruta(gpx: Data(texto.utf8), nombreArchivo: "Alto del Perdón.gpx")
        #expect(ruta.nombre == "Alto del Perdón")
    }

    @Test("Carpeta de rutas: importar, listar y borrar; un archivo que no es GPX no se guarda")
    func carpeta() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rutas-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let c = CarpetaRutas(carpeta: dir)
        let g = try c.importar(Data(Self.gpx().utf8), nombreArchivo: "subida.gpx")
        #expect(c.todas().map(\.ruta.nombre) == ["Subida de prueba"])
        #expect(throws: Ruta.Error.sinPuntos) { try c.importar(Data("<gpx/>".utf8), nombreArchivo: "x.gpx") }
        #expect(c.todas().count == 1)
        try c.borrar(g)
        #expect(c.todas().isEmpty)
    }
}
