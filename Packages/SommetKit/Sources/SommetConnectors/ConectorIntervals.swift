import Foundation
import SommetKit

/// La red, detrás de un protocolo: en los tests se usa un servidor simulado.
public protocol ClienteHTTP: Sendable {
    func enviar(_ peticion: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct ClienteURLSession: ClienteHTTP {
    public init() {}

    public func enviar(_ peticion: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (datos, respuesta) = try await URLSession.shared.data(for: peticion)
        guard let http = respuesta as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (datos, http)
    }
}

/// intervals.icu: recibe siempre las sesiones.
///
/// API comprobada con la cuenta del usuario en `taylor-zwift`: `POST /api/v1/athlete/0/activities`
/// con el `.fit` en un formulario multipart (campo `file`), `name`, `description` y `external_id`
/// en la URL, y autenticación básica con usuario `API_KEY` y la clave personal (intervals.icu →
/// Settings → Developer Settings) como contraseña. `athlete/0` es el dueño de la clave.
public struct ConectorIntervals: ConectorSubida {
    public static let base = URL(string: "https://intervals.icu/api/v1")
    public let conector = Conector.intervals
    let clave: String?
    let atleta: String
    let cliente: any ClienteHTTP

    public init(clave: String?, atleta: String = "0", cliente: any ClienteHTTP = ClienteURLSession()) {
        self.clave = clave
        self.atleta = atleta
        self.cliente = cliente
    }

    public var disponibilidad: Disponibilidad {
        (clave ?? "").isEmpty
            ? .desactivado("Falta la clave de API de intervals.icu (Settings → Developer Settings). Pégala en Ajustes.")
            : .listo
    }

    public func peticionSubida(fit: Data, datos: DatosSubida) -> URLRequest {
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = "intervals.icu"
        componentes.path = "/api/v1/athlete/\(atleta)/activities"
        componentes.queryItems = [
            URLQueryItem(name: "name", value: datos.nombre),
            URLQueryItem(name: "description", value: datos.descripcion),
            URLQueryItem(name: "external_id", value: "sommet-\(datos.id.uuidString)"),
        ]
        let frontera = "sommet-\(UUID().uuidString)"
        var cuerpo = Data()
        cuerpo.append(
            Data(
                "--\(frontera)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(datos.id.uuidString).fit\"\r\nContent-Type: application/octet-stream\r\n\r\n"
                    .utf8))
        cuerpo.append(fit)
        cuerpo.append(Data("\r\n--\(frontera)--\r\n".utf8))

        var p = URLRequest(url: componentes.url ?? URL(fileURLWithPath: "/"))
        p.httpMethod = "POST"
        p.setValue(autorizacion, forHTTPHeaderField: "Authorization")
        p.setValue("multipart/form-data; boundary=\(frontera)", forHTTPHeaderField: "Content-Type")
        p.httpBody = cuerpo
        return p
    }

    public func subir(fit: Data, datos: DatosSubida) async throws -> String {
        guard disponibilidad == .listo else { throw ErrorSubida.noConectado }
        let datosRespuesta = try await enviar(peticionSubida(fit: fit, datos: datos))
        return Self.idActividad(en: datosRespuesta) ?? "?"
    }

    /// Comprueba la clave y devuelve el nombre del atleta.
    public func comprobar() async throws -> String {
        guard disponibilidad == .listo else { throw ErrorSubida.noConectado }
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = "intervals.icu"
        componentes.path = "/api/v1/athlete/\(atleta)"
        var p = URLRequest(url: componentes.url ?? URL(fileURLWithPath: "/"))
        p.setValue(autorizacion, forHTTPHeaderField: "Authorization")
        let datos = try await enviar(p)
        let json = (try? JSONSerialization.jsonObject(with: datos)) as? [String: Any]
        return (json?["name"] as? String) ?? (json?["firstname"] as? String) ?? "tu cuenta"
    }

    /// Actividades de `desde` a `hasta` (días del calendario, ambos incluidos), para la carga y la forma.
    public func actividades(
        desde: Date, hasta: Date, calendario: Calendar = .current
    ) async throws -> [ActividadExterna] {
        guard disponibilidad == .listo else { throw ErrorSubida.noConectado }
        let dia = Date.ISO8601FormatStyle(dateSeparator: .dash, timeZone: calendario.timeZone).year().month().day()
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = "intervals.icu"
        componentes.path = "/api/v1/athlete/\(atleta)/activities"
        componentes.queryItems = [
            URLQueryItem(name: "oldest", value: desde.formatted(dia)),
            URLQueryItem(name: "newest", value: hasta.formatted(dia)),
        ]
        var p = URLRequest(url: componentes.url ?? URL(fileURLWithPath: "/"))
        p.setValue(autorizacion, forHTTPHeaderField: "Authorization")
        return Self.leerActividades(try await enviar(p), zona: calendario.timeZone)
    }

    /// Lee la lista de actividades. `start_date_local` es la hora local sin zona: se interpreta en `zona`.
    static func leerActividades(_ datos: Data, zona: TimeZone) -> [ActividadExterna] {
        let lista = (try? JSONSerialization.jsonObject(with: datos)) as? [[String: Any]] ?? []
        let formato = DateFormatter()
        formato.locale = Locale(identifier: "en_US_POSIX")
        formato.timeZone = zona
        formato.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return lista.compactMap { o in
            func numero(_ clave: String) -> Double? { (o[clave] as? NSNumber)?.doubleValue }
            guard let idValor = o["id"], let texto = o["start_date_local"] as? String,
                let inicio = formato.date(from: String(texto.prefix(19)))
            else { return nil }
            return ActividadExterna(
                id: "\(idValor)", inicio: inicio, nombre: o["name"] as? String ?? "Actividad",
                tipo: o["type"] as? String ?? "", segundos: numero("moving_time") ?? numero("elapsed_time") ?? 0,
                carga: numero("icu_training_load"), idExterno: o["external_id"] as? String)
        }
    }

    // MARK: Plan en el calendario (F4.5)

    /// Pone en el calendario de intervals.icu las sesiones del plan de `dias` días desde `desde` (y de
    /// ahí, con «Upload planned workouts» activado allí, en Garmin Connect y el Edge). Antes borra, en
    /// esos días, los entrenos que puso SOMMET (de cualquier plan) o `taylor-zwift` para el plan
    /// `planID` (nada más), así que se puede repetir sin duplicar. Devuelve cuántas sesiones creó.
    @discardableResult
    public func publicarPlan(
        _ eventos: [EventoPlan], planID: String, desde: Date, dias: Int = 7, calendario: Calendar = .current
    ) async throws -> Int {
        guard disponibilidad == .listo else { throw ErrorSubida.noConectado }
        let dia = Date.ISO8601FormatStyle(dateSeparator: .dash, timeZone: calendario.timeZone).year().month().day()
        let primero = calendario.startOfDay(for: desde)
        let ultimo = calendario.date(byAdding: .day, value: max(dias - 1, 0), to: primero) ?? primero

        // 1. Los entrenos planificados de esos días.
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = "intervals.icu"
        componentes.path = "/api/v1/athlete/\(atleta)/events"
        componentes.queryItems = [
            URLQueryItem(name: "oldest", value: primero.formatted(dia)),
            URLQueryItem(name: "newest", value: ultimo.formatted(dia)),
            URLQueryItem(name: "category", value: "WORKOUT"),
        ]
        var lista = URLRequest(url: componentes.url ?? URL(fileURLWithPath: "/"))
        lista.setValue(autorizacion, forHTTPHeaderField: "Authorization")
        // Todo lo que puso SOMMET (de cualquier plan: al pasar del invierno al motor también se cambia)
        // y lo que puso taylor-zwift para el plan de invierno.
        let prefijos = [TrainingPlan.prefijoSommet, "\(TrainingPlan.prefijoTaylor)\(planID)-"]
        let existentes = ((try? JSONSerialization.jsonObject(with: try await enviar(lista))) as? [[String: Any]]) ?? []
        let viejos = existentes.filter { e in
            guard let externo = e["external_id"] as? String else { return false }
            return prefijos.contains { externo.hasPrefix($0) }
        }.compactMap { $0["id"] }

        // 2. Borrar los del plan.
        if !viejos.isEmpty {
            var borrar = peticionJSON("events/bulk-delete", metodo: "PUT")
            borrar.httpBody = try JSONSerialization.data(withJSONObject: viejos.map { ["id": $0] })
            _ = try await enviar(borrar)
        }

        // 3. Crear los nuevos.
        guard !eventos.isEmpty else { return 0 }
        let hora = DateFormatter()
        hora.locale = Locale(identifier: "en_US_POSIX")
        hora.timeZone = calendario.timeZone
        hora.dateFormat = "yyyy-MM-dd'T'00:00:00"
        let cuerpo: [[String: Any]] = eventos.map { e in
            var o: [String: Any] = [
                "category": "WORKOUT",
                "start_date_local": hora.string(from: e.fecha),
                "type": e.workout == nil ? "Ride" : "VirtualRide",
                "indoor": e.workout != nil,
                "name": e.nombre,
                "description": e.descripcion,
                "external_id": e.idExterno,
                "moving_time": e.segundos,
            ]
            if let carga = e.carga { o["icu_training_load"] = carga }
            if let w = e.workout {
                o["file_contents"] = String(decoding: ZwoEncoder.encode(w, description: e.descripcion), as: UTF8.self)
                o["filename"] = "\(w.id).zwo"
            }
            return o
        }
        var crear = peticionJSON("events/bulk", metodo: "POST")
        crear.httpBody = try JSONSerialization.data(withJSONObject: cuerpo)
        let respuesta = try await enviar(crear)
        return ((try? JSONSerialization.jsonObject(with: respuesta)) as? [Any])?.count ?? eventos.count
    }

    private func peticionJSON(_ ruta: String, metodo: String) -> URLRequest {
        var componentes = URLComponents()
        componentes.scheme = "https"
        componentes.host = "intervals.icu"
        componentes.path = "/api/v1/athlete/\(atleta)/\(ruta)"
        var p = URLRequest(url: componentes.url ?? URL(fileURLWithPath: "/"))
        p.httpMethod = metodo
        p.setValue(autorizacion, forHTTPHeaderField: "Authorization")
        p.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return p
    }

    private var autorizacion: String {
        "Basic " + Data("API_KEY:\(clave ?? "")".utf8).base64EncodedString()
    }

    private func enviar(_ p: URLRequest) async throws -> Data {
        let (datos, respuesta): (Data, HTTPURLResponse)
        do {
            (datos, respuesta) = try await cliente.enviar(p)
        } catch is URLError {
            throw ErrorSubida.sinRed
        }
        switch respuesta.statusCode {
        case 200..<300: return datos
        case 401, 403: throw ErrorSubida.claveIncorrecta
        case 429, 500..<600: throw ErrorSubida.servidor(respuesta.statusCode)
        default: throw ErrorSubida.rechazada(respuesta.statusCode, String(decoding: datos.prefix(200), as: UTF8.self))
        }
    }

    /// El id de la actividad creada: `{"id": "i…"}`, `{"activities": [{"id": …}]}` o `[{"id": …}]`.
    static func idActividad(en datos: Data) -> String? {
        let json = try? JSONSerialization.jsonObject(with: datos)
        if let objeto = json as? [String: Any] {
            if let id = objeto["id"] as? String { return id }
            if let lista = objeto["activities"] as? [[String: Any]] { return lista.first?["id"] as? String }
        }
        return (json as? [[String: Any]])?.first?["id"] as? String
    }
}
