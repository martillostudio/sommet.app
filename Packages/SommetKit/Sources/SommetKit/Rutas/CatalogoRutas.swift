import Foundation

/// Una ruta de Entrenar → Rutas: un puerto precargado (clásica) o un GPX importado (mía), con lo que
/// hace falta para filtrarla y ordenarla.
public struct RutaCatalogo: Identifiable, Equatable, Sendable {
    public enum Origen: String, CaseIterable, Sendable {
        /// Puertos que trae la app.
        case clasica
        /// GPX importados por el usuario.
        case personal
    }

    public var id: String
    public var nombre: String
    public var subtitulo: String?
    public var origen: Origen
    public var distancia: Double
    public var desnivel: Double
    public var altitudMaxima: Double

    public init(
        id: String, nombre: String, subtitulo: String?, origen: Origen, distancia: Double, desnivel: Double,
        altitudMaxima: Double
    ) {
        self.id = id
        self.nombre = nombre
        self.subtitulo = subtitulo
        self.origen = origen
        self.distancia = distancia
        self.desnivel = desnivel
        self.altitudMaxima = altitudMaxima
    }

    public init(puerto: Puerto) {
        self.init(id: puerto.id, ruta: puerto.ruta, origen: .clasica)
        subtitulo = puerto.vertiente
    }

    public init(id: String, ruta: Ruta, origen: Origen) {
        self.init(
            id: id, nombre: ruta.nombre, subtitulo: nil, origen: origen, distancia: ruta.distancia,
            desnivel: ruta.desnivelPositivo, altitudMaxima: ruta.altitudMaxima)
        if ruta.aproximada { subtitulo = ruta.descripcion ?? "Aproximada" }
    }

    /// Lo dura que es: índice Fiets.
    public var dureza: Double {
        Self.fiets(desnivel: desnivel, distancia: distancia, altitudMaxima: altitudMaxima)
    }

    /// Índice Fiets (revista Fiets; lo usa ClimbByBike): desnivel² / (distancia · 10), en metros, más
    /// (cima − 1000) / 1000 si la cima pasa de 1000 m. Cuenta a la vez lo empinado y lo largo: un
    /// puerto de 10 km al 8 % da 6,4; Angliru ≈ 13; un llano, casi 0. Con el desnivel positivo,
    /// vale también para rutas con subidas y bajadas.
    public static func fiets(desnivel: Double, distancia: Double, altitudMaxima: Double) -> Double {
        guard distancia > 0 else { return 0 }
        return desnivel * desnivel / (distancia * 10) + max(0, (altitudMaxima - 1000) / 1000)
    }
}

/// Qué rutas enseñar.
public enum FiltroRutas: String, CaseIterable, Sendable {
    case todas, clasicas, mias

    public var nombre: String {
        switch self {
        case .todas: "Todas"
        case .clasicas: "Clásicas"
        case .mias: "Mías"
        }
    }

    func incluye(_ r: RutaCatalogo) -> Bool {
        switch self {
        case .todas: true
        case .clasicas: r.origen == .clasica
        case .mias: r.origen == .personal
        }
    }
}

/// Cómo ordenarlas.
public enum OrdenRutas: String, CaseIterable, Sendable {
    case dureza, distancia, desnivel, nombre

    public var nombre: String {
        switch self {
        case .dureza: "Dureza"
        case .distancia: "Distancia"
        case .desnivel: "Desnivel"
        case .nombre: "Nombre"
        }
    }

    /// Lo más duro, largo o alto primero; el nombre, de la A a la Z.
    public var mayorPrimeroPorDefecto: Bool { self != .nombre }

    /// Texto del botón que cambia el sentido.
    public func sentido(mayorPrimero: Bool) -> String {
        switch self {
        case .dureza: mayorPrimero ? "Más duras primero" : "Más fáciles primero"
        case .distancia: mayorPrimero ? "Más largas primero" : "Más cortas primero"
        case .desnivel: mayorPrimero ? "Más desnivel primero" : "Menos desnivel primero"
        case .nombre: mayorPrimero ? "Z → A" : "A → Z"
        }
    }

    func valor(_ r: RutaCatalogo) -> Double {
        switch self {
        case .dureza: r.dureza
        case .distancia: r.distancia
        case .desnivel: r.desnivel
        case .nombre: 0
        }
    }
}

public enum CatalogoRutas {
    /// Las rutas que pasan el filtro, en orden. Los empates, por nombre.
    public static func lista(
        _ rutas: [RutaCatalogo], filtro: FiltroRutas, orden: OrdenRutas, mayorPrimero: Bool
    ) -> [RutaCatalogo] {
        rutas.filter(filtro.incluye).sorted { a, b in
            let porNombre = a.nombre.localizedStandardCompare(b.nombre)
            if orden == .nombre || orden.valor(a) == orden.valor(b) {
                if porNombre == .orderedSame { return a.id < b.id }
                return (porNombre == .orderedAscending) != (orden == .nombre && mayorPrimero)
            }
            return mayorPrimero ? orden.valor(a) > orden.valor(b) : orden.valor(a) < orden.valor(b)
        }
    }
}
