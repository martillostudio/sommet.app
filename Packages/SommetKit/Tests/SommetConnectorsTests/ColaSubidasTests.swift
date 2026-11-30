import Foundation
import SommetData
import SommetKit
import SwiftData
import Testing

@testable import SommetConnectors

/// Conector simulado para la cola.
@MainActor
final class ConectorSimulado: ConectorSubida {
    let conector: Conector
    var disponibilidad: Disponibilidad = .listo
    var resultados: [Result<String, ErrorSubida>]
    private(set) var subidas: [DatosSubida] = []

    init(_ conector: Conector = .intervals, resultados: [Result<String, ErrorSubida>]) {
        self.conector = conector
        self.resultados = resultados
    }

    func subir(fit: Data, datos: DatosSubida) async throws -> String {
        subidas.append(datos)
        let r = resultados.isEmpty ? .success("i1") : resultados.removeFirst()
        return try r.get()
    }
}

@MainActor
@Suite("Cola de subidas")
struct ColaSubidasTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let carpeta: URL
    let reloj = ManualClock()

    init() throws {
        container = try Almacen.contenedor(enMemoria: true)
        carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("sommet-cola-\(UUID().uuidString)")
    }

    /// Una sesión con su archivo de muestras.
    func sesion(conArchivo: Bool = true) throws -> Sesion {
        let cabecera = CabeceraSesion(id: UUID(), inicio: .now, nombre: "Z2", workoutID: nil, ftp: 185)
        let s = Sesion(fecha: .now)
        s.nombre = "Z2"
        if conArchivo {
            let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera)
            try g.anadir(
                (0..<60).map { Muestra(segundo: $0, reloj: Double($0), potencia: 150, distancia: Double($0)) }, en: 0)
            try g.terminar(en: .now)
            s.archivoMuestras = g.url.lastPathComponent
        } else {
            s.archivoMuestras = "no-existe.sesion"
        }
        try RepositorioSesiones(context: context).guardar(sesion: s)
        return s
    }

    func cola(_ conectores: [any ConectorSubida]) -> ColaSubidas {
        ColaSubidas(context: context, carpetaSesiones: carpeta, conectores: conectores, reloj: reloj)
    }

    @Test("Encolar: intervals.icu siempre; Strava y Garmin, solo si están disponibles")
    func encolar() throws {
        let s = try sesion()
        let c = cola([ConectorSimulado(resultados: []), ConectorDesactivado.strava, ConectorDesactivado.garmin])
        try c.encolar(s)
        #expect(s.estadoSubida(.intervals) == .pendiente)
        #expect(s.estadoSubida(.strava) == nil)
        #expect(s.estadoSubida(.garmin) == nil)
    }

    @Test("Subida correcta: queda subida con su id")
    func correcta() async throws {
        let s = try sesion()
        let conector = ConectorSimulado(resultados: [.success("i42")])
        let c = cola([conector])
        try c.encolar(s)
        await c.procesar()
        #expect(s.estadoSubida(.intervals) == .subida)
        #expect(s.subidas?.first?.idRemoto == "i42")
        #expect(conector.subidas.first?.nombre == "Z2")
    }

    @Test("Sin red: error, espera y se reintenta sola")
    func sinRed() async throws {
        let s = try sesion()
        let conector = ConectorSimulado(resultados: [.failure(.sinRed), .success("i9")])
        let c = cola([conector])
        try c.encolar(s)
        await c.procesar()
        #expect(s.estadoSubida(.intervals) == .error)
        #expect(s.subidas?.first?.intentos == 1)
        #expect(s.subidas?.first?.ultimoError == ErrorSubida.sinRed.mensaje(.intervals))
        await c.procesar()
        #expect(conector.subidas.count == 1)  // aún no toca
        reloj.advance(by: 61)
        await c.procesar()
        #expect(conector.subidas.count == 2)
        #expect(s.estadoSubida(.intervals) == .subida)
    }

    @Test("Clave incorrecta: necesita acción, no se reintenta sola; «reintentar» la vuelve a poner en cola")
    func claveIncorrecta() async throws {
        let s = try sesion()
        let conector = ConectorSimulado(resultados: [.failure(.claveIncorrecta), .success("i5")])
        let c = cola([conector])
        try c.encolar(s)
        await c.procesar()
        #expect(s.estadoSubida(.intervals) == .necesitaAccion)
        reloj.advance(by: 100_000)
        await c.procesar()
        #expect(conector.subidas.count == 1)
        try c.reintentarTodo()
        await c.procesar()
        #expect(s.estadoSubida(.intervals) == .subida)
    }

    @Test("Sin archivo de muestras: necesita acción con un motivo claro")
    func sinArchivo() async throws {
        let s = try sesion(conArchivo: false)
        let c = cola([ConectorSimulado(resultados: [])])
        try c.encolar(s)
        await c.procesar()
        #expect(s.estadoSubida(.intervals) == .necesitaAccion)
        #expect(s.subidas?.first?.ultimoError?.contains("archivo") == true)
    }

    @Test("Si el conector no está listo (sin clave), se queda pendiente sin intentarlo")
    func sinClave() async throws {
        let s = try sesion()
        let conector = ConectorSimulado(resultados: [])
        conector.disponibilidad = .desactivado("Falta la clave")
        let c = cola([conector])
        try c.encolar(s)
        await c.procesar()
        #expect(conector.subidas.isEmpty)
        #expect(s.estadoSubida(.intervals) == .pendiente)
    }
}
