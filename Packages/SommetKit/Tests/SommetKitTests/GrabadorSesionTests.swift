import Foundation
import Testing

@testable import SommetKit

@Suite("Grabación de la sesión")
struct GrabadorSesionTests {
    let carpeta: URL
    let cabecera = CabeceraSesion(
        id: UUID(), inicio: Date(timeIntervalSince1970: 1_800_000_000), nombre: "Sweet spot 2×20",
        workoutID: "ss-2x20", ftp: 185)

    init() throws {
        carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("sommet-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
    }

    func muestra(_ s: Int) -> Muestra {
        Muestra(
            segundo: s, reloj: Double(s), potencia: 200, cadencia: 90, velocidad: 36, distancia: Double(s) * 10,
            pulso: 140)
    }

    @Test("Vuelca a disco enseguida la primera vez y luego cada pocos segundos, no solo al terminar")
    func incremental() throws {
        let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera, intervaloVolcado: 5)
        for s in 0..<4 { try g.anadir([muestra(s)], en: Double(s)) }
        #expect(try GrabadorSesion.leer(g.url).muestras.count == 1)  // el resto, aún en memoria
        try g.anadir([muestra(4), muestra(5)], en: 5)
        #expect(try GrabadorSesion.leer(g.url).muestras.count == 6)
    }

    @Test("Terminar escribe todo y la marca de fin")
    func terminar() throws {
        let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera)
        try g.anadir((0..<3).map(muestra), en: 2)
        try g.terminar(en: Date(timeIntervalSince1970: 1_800_003_600))
        let leida = try GrabadorSesion.leer(g.url)
        #expect(leida.cabecera == cabecera)
        #expect(leida.muestras == (0..<3).map(muestra))
        #expect(leida.terminada)
        #expect(try GrabadorSesion.aMedias(en: carpeta).isEmpty)
    }

    @Test("Cierre a mitad: se encuentra a medias y se lee aunque la última línea esté cortada")
    func cierreAMitad() throws {
        let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera, intervaloVolcado: 1)
        for s in 0..<10 { try g.anadir([muestra(s)], en: Double(s)) }
        // La app se cierra de golpe a mitad de escribir una línea.
        let handle = try FileHandle(forWritingTo: g.url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"s":10,"r":10,"p":2"#.utf8))
        try handle.close()

        let pendientes = try GrabadorSesion.aMedias(en: carpeta)
        #expect(pendientes.count == 1)
        #expect(pendientes.first?.cabecera.id == cabecera.id)
        #expect(pendientes.first?.muestras.count == 10)
        #expect(pendientes.first?.terminada == false)
        // /var y /private/var son la misma carpeta: se compara el archivo.
        #expect(pendientes.first?.url.lastPathComponent == g.url.lastPathComponent)
    }

    @Test("Seguir grabando una sesión recuperada en el mismo archivo")
    func continuar() throws {
        let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera, intervaloVolcado: 1)
        try g.anadir((0..<5).map(muestra), en: 5)
        let recuperada = try #require(try GrabadorSesion.aMedias(en: carpeta).first)
        let sigue = try GrabadorSesion(continuando: recuperada.url)
        try sigue.anadir([muestra(5), muestra(6)], en: 100)
        try sigue.terminar(en: .now)
        let leida = try GrabadorSesion.leer(g.url)
        #expect(leida.muestras.map(\.segundo) == Array(0..<7))
        #expect(leida.terminada)
    }

    @Test("Descartar borra el archivo")
    func descartar() throws {
        let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera)
        try g.anadir([muestra(0)], en: 0)
        try g.descartar()
        #expect(!FileManager.default.fileExists(atPath: g.url.path))
    }

    @Test("Lo que no es una sesión se ignora al buscar las que quedaron a medias")
    func ajenos() throws {
        try Data("hola".utf8).write(to: carpeta.appendingPathComponent("nota.txt"))
        try Data("no es json".utf8).write(to: carpeta.appendingPathComponent("rota.sesion"))
        #expect(try GrabadorSesion.aMedias(en: carpeta).isEmpty)
    }

    @Test("Las muestras ocupan poco: menos de 100 bytes por segundo")
    func tamano() throws {
        let g = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera, intervaloVolcado: 1)
        try g.anadir((0..<600).map(muestra), en: 600)
        let bytes = try FileManager.default.attributesOfItem(atPath: g.url.path)[.size] as? Int ?? 0
        #expect(bytes < 600 * 100)
    }
}

@Suite("Sesión de punta a punta")
struct SesionPuntaAPuntaTests {
    @Test("Rodar, cerrar la app a mitad, recuperar y seguir: el archivo queda completo y sin huecos")
    func cierreYRecuperacion() throws {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("sommet-e2e-\(UUID().uuidString)")
        let cabecera = CabeceraSesion(id: UUID(), inicio: .now, nombre: "Z2 60'", workoutID: "z2-60", ftp: 185)

        // Primera parte: 30 s pedaleando, 5 s parado (autopausa) y otros 30 s.
        var traza = Traza()
        let grabador = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera, intervaloVolcado: 5)
        traza.empezar()
        traza.pedalear(30, pulso: 130)
        traza.parar(5)
        traza.pedalear(30, pulso: 135)
        try grabador.anadir(traza.muestras, en: traza.t)
        let grabadas = traza.muestras.count
        // La app se cierra de golpe: ni terminar ni volcar.

        // Al volver a abrir: hay una sesión a medias con todo lo que se volcó.
        let recuperada = try #require(try GrabadorSesion.aMedias(en: carpeta).first)
        #expect(recuperada.muestras.count == grabadas)

        // Se sigue: el motor continúa la numeración y la distancia, el grabador el archivo.
        var sigue = Traza()
        sigue.motor = MotorSesion(restaurando: recuperada.muestras)
        sigue.t = 5000
        let continuo = try GrabadorSesion(continuando: recuperada.url)
        sigue.motor.alternarPausa(en: sigue.t)
        sigue.pedalear(10)
        sigue.muestras += sigue.motor.terminar(en: sigue.t)
        try continuo.anadir(sigue.muestras, en: sigue.t)
        try continuo.terminar(en: .now)

        let final = try GrabadorSesion.leer(recuperada.url)
        #expect(final.terminada)
        #expect(final.muestras.map(\.segundo) == Array(0..<final.muestras.count))
        #expect(final.muestras.count == grabadas + 10)
        let distancias = final.muestras.map(\.distancia)
        #expect(zip(distancias, distancias.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(try GrabadorSesion.aMedias(en: carpeta).isEmpty)
    }
}
