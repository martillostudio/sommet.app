import Foundation

/// Una ruta importada de un GPX (Garmin, Komoot, Strava, Wikiloc): puntos, distancia por el camino,
/// altitud suavizada y pendiente en cada metro, para seguirla en el rodillo en modo SIM.
public struct Ruta: Equatable, Sendable {
    public struct Punto: Equatable, Sendable {
        public var latitud: Double
        public var longitud: Double
        public var altitud: Double
    }

    public enum Error: Swift.Error, Equatable {
        case sinPuntos
        case ilegible

        public var mensaje: String {
            switch self {
            case .sinPuntos: "El GPX no tiene puntos con altitud. Exporta la ruta como track con altitud."
            case .ilegible: "No se puede leer el archivo. Comprueba que es un GPX."
            }
        }
    }

    public var nombre: String
    /// La descripción del track o la ruta (en los puertos precargados, la vertiente).
    public var descripcion: String?
    /// Ruta con el perfil inventado a partir de un resumen (distancia, desnivel, altitudes), sin el
    /// trazado real: se rueda igual, pero sus coordenadas no son de verdad y no van al mapa del `.fit`.
    /// En el GPX, `<type>sommet:aproximada</type>` en el track.
    public var aproximada: Bool
    public static let tipoAproximada = "sommet:aproximada"
    public let puntos: [Punto]
    /// Distancia por el camino hasta cada punto, en metros.
    public let distancias: [Double]
    /// Altitud y pendiente cada `paso` metros (suavizadas).
    let rejilla: [Double]
    let altitudes: [Double]
    let pendientes: [Double]
    /// Desnivel positivo con un suavizado ligero (50 m), en metros.
    public let desnivelPositivo: Double

    /// Cada cuánto se rehace la altitud.
    static let paso = 10.0
    /// Media móvil de la altitud para la pendiente: 200 m quita el ruido del GPS sin aplanar las rampas.
    static let ventanaPendiente = 200.0
    /// La pendiente se mide sobre 100 m.
    static let tramoPendiente = 100.0
    static let ventanaDesnivel = 50.0
    static let radioTierra = 6_371_008.8

    public var distancia: Double { distancias.last ?? 0 }
    public var altitudMinima: Double { altitudes.min() ?? 0 }
    public var altitudMaxima: Double { altitudes.max() ?? 0 }

    public init(gpx datos: Data, nombreArchivo: String? = nil) throws {
        let lector = LectorGPX()
        let parser = XMLParser(data: datos)
        parser.delegate = lector
        guard parser.parse() || !lector.puntos.isEmpty else { throw Error.ilegible }
        let puntos = lector.puntos
        guard puntos.count >= 2 else { throw Error.sinPuntos }
        let nombreArchivo = nombreArchivo.map { ($0 as NSString).deletingPathExtension }
        self.nombre = lector.nombre.flatMap { $0.isEmpty ? nil : $0 } ?? nombreArchivo ?? "Ruta"
        self.descripcion = lector.descripcion.flatMap { $0.isEmpty ? nil : $0 }
        self.aproximada = lector.tipo == Self.tipoAproximada
        self.puntos = puntos

        var d: [Double] = [0]
        for (a, b) in zip(puntos, puntos.dropFirst()) { d.append(d[d.count - 1] + Self.metros(a, b)) }
        distancias = d

        let total = d[d.count - 1]
        var rejilla = Array(stride(from: 0, through: total, by: Self.paso))
        if let ultimo = rejilla.last, total - ultimo > 0.01 { rejilla.append(total) }
        let cruda = rejilla.map { Self.interpolar(x: $0, xs: d, ys: puntos.map(\.altitud)) }
        let suave = Self.media(cruda, ventana: Self.ventanaPendiente)
        let m = max(1, Int(Self.tramoPendiente / 2 / Self.paso))
        pendientes = suave.indices.map { i in
            let a = max(0, i - m)
            let b = min(suave.count - 1, i + m)
            let dx = rejilla[b] - rejilla[a]
            return dx > 0 ? (suave[b] - suave[a]) / dx * 100 : 0
        }
        self.rejilla = rejilla
        altitudes = suave
        let ligera = Self.media(cruda, ventana: Self.ventanaDesnivel)
        desnivelPositivo = zip(ligera, ligera.dropFirst()).reduce(0) { $0 + max(0, $1.1 - $1.0) }
    }

    /// Pendiente en % a `metros` del inicio (la del extremo fuera de la ruta).
    public func pendiente(en metros: Double) -> Double {
        Self.interpolar(x: metros, xs: rejilla, ys: pendientes)
    }

    /// Dónde se está a `metros` del inicio, por el camino (el extremo fuera de la ruta).
    public func posicion(en metros: Double) -> (latitud: Double, longitud: Double) {
        guard let ultimo = puntos.last else { return (0, 0) }
        guard metros > 0 else { return (puntos[0].latitud, puntos[0].longitud) }
        guard metros < distancia else { return (ultimo.latitud, ultimo.longitud) }
        // Búsqueda binaria del tramo [i, i + 1] que contiene `metros`.
        var bajo = 0
        var alto = distancias.count - 1
        while alto - bajo > 1 {
            let medio = (bajo + alto) / 2
            if distancias[medio] <= metros { bajo = medio } else { alto = medio }
        }
        let largo = distancias[alto] - distancias[bajo]
        let f = largo > 0 ? (metros - distancias[bajo]) / largo : 0
        let a = puntos[bajo]
        let b = puntos[alto]
        return (a.latitud + (b.latitud - a.latitud) * f, a.longitud + (b.longitud - a.longitud) * f)
    }

    /// Altitud suavizada a `metros` del inicio.
    public func altitud(en metros: Double) -> Double {
        Self.interpolar(x: metros, xs: rejilla, ys: altitudes)
    }

    /// Tramos de `cada` metros con su pendiente media (para el perfil coloreado por pendiente).
    public func tramos(cada: Double) -> [Tramo] {
        guard cada > 0 else { return [] }
        var resultado: [Tramo] = []
        var desde = 0.0
        while desde < distancia - 0.001 {
            let hasta = min(desde + cada, distancia)
            let largo = hasta - desde
            resultado.append(Tramo(longitud: largo, valor: (altitud(en: hasta) - altitud(en: desde)) / largo * 100))
            desde = hasta
        }
        return resultado
    }

    // MARK: Cálculo

    static func metros(_ a: Punto, _ b: Punto) -> Double {
        let rad = Double.pi / 180
        let dLat = (b.latitud - a.latitud) * rad
        let dLon = (b.longitud - a.longitud) * rad
        let h =
            sin(dLat / 2) * sin(dLat / 2) + cos(a.latitud * rad) * cos(b.latitud * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radioTierra * asin(min(1, sqrt(h)))
    }

    /// Interpolación lineal en `xs` ordenados; fuera del rango, el valor del extremo.
    static func interpolar(x: Double, xs: [Double], ys: [Double]) -> Double {
        guard let primero = xs.first, let ultimo = xs.last, !ys.isEmpty else { return 0 }
        if x <= primero { return ys[0] }
        if x >= ultimo { return ys[ys.count - 1] }
        var lo = 0
        var hi = xs.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if xs[mid] <= x { lo = mid } else { hi = mid }
        }
        let dx = xs[hi] - xs[lo]
        return dx > 0 ? ys[lo] + (ys[hi] - ys[lo]) * (x - xs[lo]) / dx : ys[lo]
    }

    /// Media móvil centrada de `ventana` metros sobre la rejilla (en los bordes, lo que haya).
    static func media(_ valores: [Double], ventana: Double) -> [Double] {
        let k = max(0, Int(ventana / 2 / paso))
        var acumulado = [0.0]
        for v in valores { acumulado.append(acumulado[acumulado.count - 1] + v) }
        return valores.indices.map { i in
            let a = max(0, i - k)
            let b = min(valores.count - 1, i + k)
            return (acumulado[b + 1] - acumulado[a]) / Double(b - a + 1)
        }
    }
}

/// Lee los puntos (`trkpt` o `rtept`) con altitud y el primer nombre y descripción de track o ruta.
private final class LectorGPX: NSObject, XMLParserDelegate {
    var puntos: [Ruta.Punto] = []
    var nombre: String?
    var descripcion: String?
    var tipo: String?
    private var actual: (lat: Double, lon: Double)?
    private var texto = ""
    private var altitud: Double?
    private var dentroDeTrackORuta = false

    func parser(
        _ parser: XMLParser, didStartElement elemento: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        texto = ""
        switch elemento {
        case "trk", "rte": dentroDeTrackORuta = true
        case "trkpt", "rtept":
            if let lat = attributes["lat"].flatMap(Double.init), let lon = attributes["lon"].flatMap(Double.init) {
                actual = (lat, lon)
                altitud = nil
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        texto += string
    }

    func parser(_ parser: XMLParser, didEndElement elemento: String, namespaceURI: String?, qualifiedName: String?) {
        switch elemento {
        case "ele":
            altitud = Double(texto.trimmingCharacters(in: .whitespacesAndNewlines))
        case "name":
            if dentroDeTrackORuta, actual == nil, nombre == nil {
                nombre = texto.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        case "desc":
            if dentroDeTrackORuta, actual == nil, descripcion == nil {
                descripcion = texto.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        case "type":
            if dentroDeTrackORuta, actual == nil, tipo == nil {
                tipo = texto.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        case "trkpt", "rtept":
            if let p = actual, let e = altitud {
                puntos.append(Ruta.Punto(latitud: p.lat, longitud: p.lon, altitud: e))
            }
            actual = nil
        default: break
        }
    }
}
