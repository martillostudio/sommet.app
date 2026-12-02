import Foundation
import SommetKit
import SwiftData
import Testing

@testable import SommetData

@MainActor
@Suite("Salidas exteriores y carga")
struct RepositorioCargaTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let t0 = Date(timeIntervalSinceReferenceDate: 816_000_000)

    init() throws {
        container = try Almacen.contenedor(enMemoria: true)
    }

    func actividad(_ id: String, dias: Double, carga: Double?, externo: String? = nil) -> ActividadExterna {
        ActividadExterna(
            id: id, inicio: t0.addingTimeInterval(dias * 86_400), nombre: "Salida \(id)", tipo: "Ride",
            segundos: 7200, carga: carga, idExterno: externo)
    }

    @Test("Sincronizar guarda las salidas de fuera, sin las de SOMMET ni las que ya son sesiones de la app")
    func sincronizar() throws {
        let sesion = Sesion(fecha: t0)
        sesion.tss = 60
        try RepositorioSesiones(context: context).guardar(sesion: sesion)
        let repo = RepositorioSalidas(context: context)
        try repo.sincronizar(
            [
                actividad("i1", dias: 0, carga: 61),  // la misma sesión, llegada por Garmin
                actividad("i2", dias: 1, carga: 70, externo: "sommet-X"),
                actividad("i3", dias: 2, carga: 150),
            ], desde: t0.addingTimeInterval(-86_400), hasta: t0.addingTimeInterval(10 * 86_400))
        let salidas = try repo.todas()
        #expect(salidas.map(\.idRemoto) == ["i3"])
        #expect(salidas.first?.tss == 150)
        #expect(salidas.first?.duracionSegundos == 7200)
    }

    @Test("Volver a sincronizar actualiza, no duplica, y quita las que ya no están en intervals.icu")
    func resincronizar() throws {
        let repo = RepositorioSalidas(context: context)
        let rango = (t0.addingTimeInterval(-86_400), t0.addingTimeInterval(10 * 86_400))
        try repo.sincronizar(
            [actividad("i3", dias: 2, carga: 150), actividad("i4", dias: 3, carga: 40)], desde: rango.0, hasta: rango.1)
        try repo.sincronizar([actividad("i3", dias: 2, carga: 155)], desde: rango.0, hasta: rango.1)
        let salidas = try repo.todas()
        #expect(salidas.map(\.idRemoto) == ["i3"])
        #expect(salidas.first?.tss == 155)
    }

    @Test("Las salidas fuera del rango sincronizado no se tocan")
    func fueraDelRango() throws {
        let repo = RepositorioSalidas(context: context)
        try repo.sincronizar(
            [actividad("viejo", dias: -30, carga: 90)], desde: t0.addingTimeInterval(-40 * 86_400), hasta: t0)
        try repo.sincronizar([], desde: t0.addingTimeInterval(-86_400), hasta: t0.addingTimeInterval(86_400))
        #expect(try repo.todas().map(\.idRemoto) == ["viejo"])
    }

    @Test("Cargas: sesiones de la app y salidas de fuera, juntas y en orden")
    func cargas() throws {
        let a = Sesion(fecha: t0)
        a.tss = 60
        let sinTSS = Sesion(fecha: t0.addingTimeInterval(3600))
        try RepositorioSesiones(context: context).guardar(sesion: a)
        try RepositorioSesiones(context: context).guardar(sesion: sinTSS)
        try RepositorioSalidas(context: context).sincronizar(
            [actividad("i3", dias: 2, carga: 150)], desde: t0, hasta: t0.addingTimeInterval(5 * 86_400))
        let cargas = try RepositorioSalidas(context: context).cargas(desde: t0.addingTimeInterval(-86_400))
        #expect(cargas.map(\.tss) == [60, 150])
    }
}
