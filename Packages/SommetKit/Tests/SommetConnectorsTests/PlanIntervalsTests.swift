import Foundation
import SommetKit
import Testing

@testable import SommetConnectors

@MainActor
@Suite("El plan en intervals.icu (F4.5)")
struct PlanIntervalsTests {
    static var calendario: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        return c
    }

    static func fecha(_ d: Int) -> Date {
        calendario.date(from: DateComponents(year: 2026, month: 12, day: d)) ?? .distantPast
    }

    static let tempo = Workout.library.first { $0.id == "tempo-3x10" }

    static let eventos = [
        EventoPlan(
            idExterno: "sommet-invierno-16-s3-Mar-tempo-3x10", fecha: fecha(1), nombre: "Tempo 3×10'",
            descripcion: "Semana 3.", workout: tempo, segundos: 3900, carga: 56),
        EventoPlan(
            idExterno: "sommet-invierno-16-s3-Dom-exterior", fecha: fecha(6), nombre: "Salida en exterior",
            descripcion: "Libre.", workout: nil, segundos: 10_800, carga: 138),
    ]

    /// En el calendario: una de SOMMET de antes, una de taylor-zwift del mismo plan, una puesta a mano
    /// y una de otro plan.
    static let existentes = """
        [{"id": 11, "external_id": "sommet-invierno-16-s3-Mar-tempo-3x10"},
         {"id": 12, "external_id": "taylorzwift-invierno-16-s3-Dom-z2-120"},
         {"id": 15, "external_id": "sommet-motor-s1-Mar-tempo-3x10"},
         {"id": 16, "external_id": "taylorzwift-otro-plan-s1"},
         {"id": 13, "name": "Puesta a mano"},
         {"id": 14, "external_id": "otra-app-1"}]
        """

    func servidor() -> ServidorSimulado {
        let s = ServidorSimulado(.http(200, "[]"))
        s.cola = [.http(200, Self.existentes), .http(200, "{}"), .http(200, "[{\"id\": 21}, {\"id\": 22}]")]
        return s
    }

    @Test("Lista los entrenos de esos días, borra los de SOMMET y los de taylor-zwift de ese plan, y crea los nuevos")
    func publicar() async throws {
        let s = servidor()
        let c = ConectorIntervals(clave: "k", cliente: s)
        let n = try await c.publicarPlan(
            Self.eventos, planID: "invierno-16", desde: Self.fecha(1), dias: 7, calendario: Self.calendario)
        #expect(n == 2)
        #expect(s.peticiones.count == 3)

        let lista = try #require(s.peticiones[0].url)
        #expect(lista.path == "/api/v1/athlete/0/events")
        let consulta = URLComponents(url: lista, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(consulta.contains(URLQueryItem(name: "oldest", value: "2026-12-01")))
        #expect(consulta.contains(URLQueryItem(name: "newest", value: "2026-12-07")))
        #expect(consulta.contains(URLQueryItem(name: "category", value: "WORKOUT")))

        let borrar = s.peticiones[1]
        #expect(borrar.url?.path == "/api/v1/athlete/0/events/bulk-delete")
        #expect(borrar.httpMethod == "PUT")
        let ids = try #require(
            try JSONSerialization.jsonObject(with: borrar.httpBody ?? Data()) as? [[String: Any]])
        #expect(ids.compactMap { ($0["id"] as? NSNumber)?.intValue } == [11, 12, 15])

        let crear = s.peticiones[2]
        #expect(crear.url?.path == "/api/v1/athlete/0/events/bulk")
        #expect(crear.httpMethod == "POST")
        #expect(crear.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let cuerpo = try #require(
            try JSONSerialization.jsonObject(with: crear.httpBody ?? Data()) as? [[String: Any]])
        let t = cuerpo[0]
        #expect(t["category"] as? String == "WORKOUT")
        #expect(t["start_date_local"] as? String == "2026-12-01T00:00:00")
        #expect(t["type"] as? String == "VirtualRide")
        #expect(t["indoor"] as? Bool == true)
        #expect(t["name"] as? String == "Tempo 3×10'")
        #expect(t["external_id"] as? String == "sommet-invierno-16-s3-Mar-tempo-3x10")
        #expect((t["moving_time"] as? NSNumber)?.intValue == 3900)
        #expect((t["icu_training_load"] as? NSNumber)?.intValue == 56)
        #expect((t["file_contents"] as? String)?.contains("<workout_file>") == true)
        #expect(t["filename"] as? String == "tempo-3x10.zwo")
        let e = cuerpo[1]
        #expect(e["type"] as? String == "Ride")
        #expect(e["indoor"] as? Bool == false)
        #expect(e["file_contents"] == nil)
    }

    @Test("Sin nada que borrar no borra; sin sesiones no crea")
    func vacio() async throws {
        let s = ServidorSimulado(.http(200, "[]"))
        s.cola = [.http(200, "[{\"id\": 13, \"name\": \"Puesta a mano\"}]")]
        let c = ConectorIntervals(clave: "k", cliente: s)
        let n = try await c.publicarPlan([], planID: "invierno-16", desde: Self.fecha(1), calendario: Self.calendario)
        #expect(n == 0)
        #expect(s.peticiones.count == 1)
    }

    @Test("Clave mal: error que dice qué hacer; sin clave, no se intenta")
    func errores() async {
        let mal = ConectorIntervals(clave: "k", cliente: ServidorSimulado(.http(401, "")))
        await #expect(throws: ErrorSubida.claveIncorrecta) {
            try await mal.publicarPlan(Self.eventos, planID: "invierno-16", desde: Self.fecha(1))
        }
        let sin = ServidorSimulado(.http(200, "[]"))
        await #expect(throws: ErrorSubida.noConectado) {
            try await ConectorIntervals(clave: nil, cliente: sin).publicarPlan(
                Self.eventos, planID: "invierno-16", desde: Self.fecha(1))
        }
        #expect(sin.peticiones.isEmpty)
    }
}
