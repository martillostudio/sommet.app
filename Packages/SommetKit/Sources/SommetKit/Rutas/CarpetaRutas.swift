import Foundation

/// Las rutas importadas, como archivos `.gpx` en su carpeta (una copia del original).
public struct CarpetaRutas: Sendable {
    public struct Guardada: Identifiable, Sendable {
        public var url: URL
        public var ruta: Ruta
        public var id: URL { url }
    }

    public let carpeta: URL

    public init(carpeta: URL) {
        self.carpeta = carpeta
    }

    /// Comprueba que el GPX se puede seguir y guarda una copia. Devuelve la ruta leída.
    @discardableResult
    public func importar(_ datos: Data, nombreArchivo: String) throws -> Guardada {
        let ruta = try Ruta(gpx: datos, nombreArchivo: nombreArchivo)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let url = carpeta.appendingPathComponent("\(UUID().uuidString).gpx")
        try datos.write(to: url, options: .atomic)
        return Guardada(url: url, ruta: ruta)
    }

    /// Todas las que se pueden leer, por nombre.
    public func todas() -> [Guardada] {
        let archivos =
            (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
        return archivos.filter { $0.pathExtension.lowercased() == "gpx" }.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? Ruta(gpx: $0) }.map { Guardada(url: url, ruta: $0) }
        }.sorted { $0.ruta.nombre.localizedCompare($1.ruta.nombre) == .orderedAscending }
    }

    public func borrar(_ guardada: Guardada) throws {
        try FileManager.default.removeItem(at: guardada.url)
    }
}
