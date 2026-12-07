import Foundation

/// Un puerto precargado: una vertiente con su perfil, generado con `make puertos` a partir de
/// OpenStreetMap (trazado) y Copernicus GLO-30 (relieve). Va en la app como un GPX más.
public struct Puerto: Identifiable, Equatable, Sendable {
    /// El nombre del archivo, sin extensión (`angliru-riosa`).
    public var id: String
    public var ruta: Ruta

    public init(id: String, ruta: Ruta) {
        self.id = id
        self.ruta = ruta
    }

    public var nombre: String { ruta.nombre }
    /// Por dónde se sube («desde La Vega (Riosa)»), de la descripción del GPX.
    public var vertiente: String? { ruta.descripcion }
    public var titulo: String { [nombre, vertiente].compactMap { $0 }.joined(separator: " ") }

    /// Pendiente media del pie a la cima, en %.
    public var pendienteMedia: Double {
        guard let inicio = ruta.puntos.first, let cima = ruta.puntos.last, ruta.distancia > 0 else { return 0 }
        return (cima.altitud - inicio.altitud) / ruta.distancia * 100
    }

    /// Los puertos que se pueden leer de estos archivos `.gpx`, por nombre y vertiente.
    public static func catalogo(_ archivos: [URL]) -> [Puerto] {
        archivos.filter { $0.pathExtension.lowercased() == "gpx" }.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? Ruta(gpx: $0) }.map {
                Puerto(id: url.deletingPathExtension().lastPathComponent, ruta: $0)
            }
        }.sorted {
            let n = $0.nombre.localizedCompare($1.nombre)
            return n == .orderedSame
                ? ($0.vertiente ?? "").localizedCompare($1.vertiente ?? "") == .orderedAscending
                : n == .orderedAscending
        }
    }

    /// Atribución de las fuentes, para Ajustes.
    public static let atribucion =
        "Trazado: © OpenStreetMap contributors (ODbL). Relieve: Copernicus DEM GLO-30, © DLR e.V. 2010–2014 y © Airbus Defence and Space GmbH 2014–2018, proporcionado en el marco de COPERNICUS por la Unión Europea y la ESA."
}
