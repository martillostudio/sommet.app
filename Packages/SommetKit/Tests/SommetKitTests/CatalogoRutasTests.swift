import Foundation
import Testing

@testable import SommetKit

@Suite("Catálogo de rutas: filtrar y ordenar")
struct CatalogoRutasTests {
    static func ruta(
        _ id: String, _ nombre: String, _ origen: RutaCatalogo.Origen, km: Double, desnivel: Double,
        cima: Double = 900
    ) -> RutaCatalogo {
        RutaCatalogo(
            id: id, nombre: nombre, subtitulo: nil, origen: origen, distancia: km * 1000, desnivel: desnivel,
            altitudMaxima: cima)
    }

    static let todas = [
        ruta("angliru", "Angliru", .clasica, km: 12.4, desnivel: 1257, cima: 1569),
        ruta("stelvio", "Stelvio", .clasica, km: 24.7, desnivel: 1840, cima: 2752),
        ruta("lagos", "Lagos de Covadonga", .clasica, km: 12.8, desnivel: 970, cima: 1123),
        ruta("casa", "Vuelta por casa", .personal, km: 45, desnivel: 600),
        ruta("llano", "Llano del río", .personal, km: 30, desnivel: 40),
    ]

    @Test("Dureza: índice Fiets (desnivel² / (distancia · 10) más lo que pasa de 1000 m la cima)")
    func dureza() {
        #expect(abs(RutaCatalogo.fiets(desnivel: 1257, distancia: 12_420, altitudMaxima: 1569) - 13.29) < 0.01)
        // Por debajo de 1000 m la altitud no cuenta.
        #expect(abs(RutaCatalogo.fiets(desnivel: 600, distancia: 45_000, altitudMaxima: 900) - 0.8) < 0.001)
        #expect(RutaCatalogo.fiets(desnivel: 100, distancia: 0, altitudMaxima: 1200) == 0)
    }

    @Test("Filtrar: clásicas, mías o todas")
    func filtrar() {
        let ids = { (f: FiltroRutas) in
            CatalogoRutas.lista(Self.todas, filtro: f, orden: .nombre, mayorPrimero: false).map(\.id)
        }
        #expect(ids(.clasicas) == ["angliru", "lagos", "stelvio"])
        #expect(ids(.mias) == ["llano", "casa"])
        #expect(ids(.todas).count == 5)
    }

    @Test("Ordenar por dureza, distancia y desnivel, en los dos sentidos")
    func ordenar() {
        let ids = { (o: OrdenRutas, mayor: Bool) in
            CatalogoRutas.lista(Self.todas, filtro: .todas, orden: o, mayorPrimero: mayor).map(\.id)
        }
        #expect(ids(.dureza, true) == ["stelvio", "angliru", "lagos", "casa", "llano"])
        #expect(ids(.dureza, false) == ["llano", "casa", "lagos", "angliru", "stelvio"])
        #expect(ids(.distancia, true) == ["casa", "llano", "stelvio", "lagos", "angliru"])
        #expect(ids(.desnivel, false).first == "llano")
        #expect(ids(.nombre, false) == ["angliru", "lagos", "llano", "stelvio", "casa"])
    }

    @Test("Cada orden tiene su sentido por defecto: lo más duro, largo o alto primero; el nombre de la A a la Z")
    func sentidoPorDefecto() {
        #expect(OrdenRutas.dureza.mayorPrimeroPorDefecto)
        #expect(OrdenRutas.distancia.mayorPrimeroPorDefecto)
        #expect(!OrdenRutas.nombre.mayorPrimeroPorDefecto)
    }

    @Test("Un puerto entra como clásica con su vertiente de subtítulo")
    func desdePuerto() throws {
        let ruta = try Ruta(gpx: Data(PuertosTests.gpx(nombre: "Angliru", vertiente: "desde La Vega").utf8))
        let r = RutaCatalogo(puerto: Puerto(id: "angliru-riosa", ruta: ruta))
        #expect(r.id == "angliru-riosa" && r.origen == .clasica && r.subtitulo == "desde La Vega")
        #expect(r.distancia == ruta.distancia && r.desnivel == ruta.desnivelPositivo)
    }
}
