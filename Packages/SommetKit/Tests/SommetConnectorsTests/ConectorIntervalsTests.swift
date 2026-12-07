import Foundation
import Testing

@testable import SommetConnectors

/// Servidor simulado: devuelve lo que se le diga y guarda las peticiones.
final class ServidorSimulado: ClienteHTTP, @unchecked Sendable {
    enum Respuesta {
        case http(Int, String)
        case fallo(URLError.Code)
    }

    var respuesta: Respuesta
    /// Respuestas para las primeras peticiones, en orden; luego, `respuesta`.
    var cola: [Respuesta] = []
    private(set) var peticiones: [URLRequest] = []

    init(_ respuesta: Respuesta) {
        self.respuesta = respuesta
    }

    func enviar(_ peticion: URLRequest) async throws -> (Data, HTTPURLResponse) {
        peticiones.append(peticion)
        let respuesta = cola.isEmpty ? self.respuesta : cola.removeFirst()
        switch respuesta {
        case .fallo(let codigo):
            throw URLError(codigo)
        case .http(let codigo, let cuerpo):
            let url = peticion.url ?? URL(fileURLWithPath: "/")
            let r = HTTPURLResponse(url: url, statusCode: codigo, httpVersion: nil, headerFields: nil)
            return (Data(cuerpo.utf8), try #require(r))
        }
    }
}

@MainActor
@Suite("Conector de intervals.icu")
struct ConectorIntervalsTests {
    let datos = DatosSubida(
        id: UUID(uuidString: "12345678-0000-0000-0000-00000000ABCD") ?? UUID(), nombre: "Sweet spot 2×20",
        descripcion: "Rodillo con SOMMET.")
    let fit = Data([0x0E, 0x20, 0x5C, 0x08, 0x01, 0x02])

    @Test("La petición: POST multipart a athlete/0/activities con autenticación básica")
    func peticion() throws {
        let c = ConectorIntervals(clave: "secreta", cliente: ServidorSimulado(.http(200, "{}")))
        let p = c.peticionSubida(fit: fit, datos: datos)
        let url = try #require(p.url)
        #expect(url.host == "intervals.icu")
        #expect(url.path == "/api/v1/athlete/0/activities")
        let consulta = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(consulta.contains(URLQueryItem(name: "name", value: "Sweet spot 2×20")))
        #expect(
            consulta.contains(URLQueryItem(name: "external_id", value: "sommet-12345678-0000-0000-0000-00000000ABCD")))
        #expect(p.httpMethod == "POST")
        #expect(
            p.value(forHTTPHeaderField: "Authorization") == "Basic "
                + Data("API_KEY:secreta".utf8).base64EncodedString())
        let tipo = try #require(p.value(forHTTPHeaderField: "Content-Type"))
        #expect(tipo.hasPrefix("multipart/form-data; boundary="))
        let cuerpo = try #require(p.httpBody)
        #expect(
            String(decoding: cuerpo, as: UTF8.self).contains(
                #"name="file"; filename="12345678-0000-0000-0000-00000000ABCD.fit""#))
        #expect(cuerpo.range(of: fit) != nil)
    }

    @Test("Subida correcta: devuelve el id de la actividad (objeto o lista)")
    func correcta() async throws {
        let objeto = ConectorIntervals(clave: "k", cliente: ServidorSimulado(.http(201, #"{"id":"i215085876"}"#)))
        #expect(try await objeto.subir(fit: fit, datos: datos) == "i215085876")
        let lista = ConectorIntervals(clave: "k", cliente: ServidorSimulado(.http(200, #"[{"id":"i7"}]"#)))
        #expect(try await lista.subir(fit: fit, datos: datos) == "i7")
    }

    @Test("Sin red: error que se reintenta")
    func sinRed() async {
        let c = ConectorIntervals(clave: "k", cliente: ServidorSimulado(.fallo(.notConnectedToInternet)))
        await #expect(throws: ErrorSubida.sinRed) { try await c.subir(fit: fit, datos: datos) }
        #expect(ErrorSubida.sinRed.reintentable)
    }

    @Test("Clave incorrecta: no se reintenta y dice qué hacer")
    func claveIncorrecta() async {
        let c = ConectorIntervals(clave: "mala", cliente: ServidorSimulado(.http(401, "Unauthorized")))
        await #expect(throws: ErrorSubida.claveIncorrecta) { try await c.subir(fit: fit, datos: datos) }
        #expect(!ErrorSubida.claveIncorrecta.reintentable)
        #expect(ErrorSubida.claveIncorrecta.mensaje(.intervals).contains("Ajustes"))
    }

    @Test("Error del servidor (5xx): se reintenta; archivo rechazado (4xx): no")
    func otros() async {
        let caido = ConectorIntervals(clave: "k", cliente: ServidorSimulado(.http(503, "")))
        await #expect(throws: ErrorSubida.servidor(503)) { try await caido.subir(fit: fit, datos: datos) }
        #expect(ErrorSubida.servidor(503).reintentable)
        let rechazo = ConectorIntervals(clave: "k", cliente: ServidorSimulado(.http(422, "bad file")))
        await #expect(throws: ErrorSubida.rechazada(422, "bad file")) {
            try await rechazo.subir(fit: fit, datos: datos)
        }
        #expect(!ErrorSubida.rechazada(422, "").reintentable)
    }

    @Test("Comprobar la clave: devuelve el nombre del atleta")
    func comprobar() async throws {
        let servidor = ServidorSimulado(.http(200, #"{"id":"i1","name":"Aitor"}"#))
        let c = ConectorIntervals(clave: "k", cliente: servidor)
        #expect(try await c.comprobar() == "Aitor")
        #expect(servidor.peticiones.first?.url?.path == "/api/v1/athlete/0")
    }

    @Test("Strava y Garmin: definidos pero desactivados, con el motivo")
    func desactivados() {
        if case .desactivado(let motivo) = ConectorDesactivado.strava.disponibilidad {
            #expect(motivo.contains("Strava"))
        } else {
            Issue.record("Strava debería estar desactivado")
        }
        if case .desactivado = ConectorDesactivado.garmin.disponibilidad {
        } else {
            Issue.record("Garmin debería estar desactivado")
        }
    }

    @Test("Reintentos: 1, 5, 15 y 60 min y luego como mucho cada 6 h")
    func reintentos() {
        let p = PoliticaReintentos()
        #expect((1...6).map(p.espera(intentos:)) == [60, 300, 900, 3600, 21_600, 21_600])
    }

    // MARK: Actividades (para la carga)

    let actividadesJSON = #"""
        [{"id":"i215085876","start_date_local":"2026-11-30T18:05:12","name":"Tempo 3×10'","type":"VirtualRide",
          "moving_time":3610,"icu_training_load":71,"external_id":"sommet-ABC","trainer":true},
         {"id":"i216000001","start_date_local":"2026-11-29T09:30:00","name":"Gravel","type":"GravelRide",
          "moving_time":10800,"elapsed_time":11500,"icu_training_load":152.5},
         {"id":12345,"start_date_local":"2026-11-28T10:00:00","name":"Paseo","type":"Walk","elapsed_time":1800},
         {"name":"sin id ni fecha"}]
        """#

    @Test("Actividades: GET con oldest y newest (días) y autenticación")
    func peticionActividades() async throws {
        let servidor = ServidorSimulado(.http(200, "[]"))
        let c = ConectorIntervals(clave: "k", cliente: servidor)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        let desde = try #require(cal.date(from: DateComponents(year: 2026, month: 8, day: 4, hour: 12)))
        let hasta = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 23)))
        _ = try await c.actividades(desde: desde, hasta: hasta, calendario: cal)
        let p = try #require(servidor.peticiones.first)
        let url = try #require(p.url)
        #expect(url.path == "/api/v1/athlete/0/activities")
        let consulta = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(consulta.contains(URLQueryItem(name: "oldest", value: "2026-08-04")))
        #expect(consulta.contains(URLQueryItem(name: "newest", value: "2026-12-02")))
        #expect(p.httpMethod ?? "GET" == "GET")
        #expect(p.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Basic ") == true)
    }

    @Test("Actividades: lee id, hora local, nombre, tipo, duración, carga e id externo; ignora lo que no se entiende")
    func leerActividades() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .current
        let lista = ConectorIntervals.leerActividades(Data(actividadesJSON.utf8), zona: cal.timeZone)
        #expect(lista.map(\.id) == ["i215085876", "i216000001", "12345"])
        let tempo = lista[0]
        #expect(
            tempo.inicio
                == cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 18, minute: 5, second: 12)))
        #expect(tempo.carga == 71)
        #expect(tempo.idExterno == "sommet-ABC")
        #expect(tempo.segundos == 3610)
        #expect(lista[1].carga == 152.5)
        #expect(lista[1].tipo == "GravelRide")
        #expect(lista[2].carga == nil)
        #expect(lista[2].segundos == 1800)
    }

    @Test("Actividades sin clave: no conectado")
    func actividadesSinClave() async {
        let c = ConectorIntervals(clave: nil, cliente: ServidorSimulado(.http(200, "[]")))
        await #expect(throws: ErrorSubida.noConectado) { try await c.actividades(desde: .now, hasta: .now) }
    }
}
