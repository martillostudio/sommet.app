import Foundation
import SommetKit
import SwiftData
import Testing

@testable import SommetData

@MainActor
@Suite("Copia de seguridad (exportar e importar todo)")
struct CopiaSeguridadTests {
    let origen: ModelContainer
    let destino: ModelContainer
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("copia-\(UUID().uuidString)")
    var sesionesOrigen: URL { dir.appendingPathComponent("origen/Sesiones") }
    var sesionesDestino: URL { dir.appendingPathComponent("destino/Sesiones") }
    let t0 = Date(timeIntervalSinceReferenceDate: 816_000_000)

    init() throws {
        origen = try Almacen.contenedor(enMemoria: true)
        destino = try Almacen.contenedor(enMemoria: true)
    }

    /// Perfil, una bici, una sesión con su archivo y subida, una salida y un entreno importado.
    func rellenarOrigen() throws {
        let ctx = origen.mainContext
        try ConfiguracionInicial.crearSiFalta(en: ctx)
        let perfil = try RepositorioPerfil(context: ctx).perfil()
        perfil.nombre = "Aitor"
        perfil.ftp = 192
        perfil.fcMax = 185
        try FileManager.default.createDirectory(at: sesionesOrigen, withIntermediateDirectories: true)
        try Data("muestras".utf8).write(to: sesionesOrigen.appendingPathComponent("abc.sesion"))
        let s = Sesion(fecha: t0)
        s.nombre = "Tempo 3×10'"
        s.tss = 56
        s.esfuerzo = 6
        s.notas = "Bien"
        s.archivoMuestras = "abc.sesion"
        s.entrenoID = "tempo-3x10"
        try RepositorioSesiones(context: ctx).guardar(sesion: s)
        try RepositorioSesiones(context: ctx).marcarSubida(s, conector: .intervals, estado: .subida, idRemoto: "i9")
        try RepositorioSalidas(context: ctx).sincronizar(
            [
                ActividadExterna(
                    id: "i7", inicio: t0.addingTimeInterval(86_400), nombre: "Gravel", tipo: "Ride", segundos: 9000,
                    carga: 140, idExterno: nil)
            ],
            desde: t0, hasta: t0.addingTimeInterval(5 * 86_400))
        let e = Entreno(nombre: "Mi zwo")
        e.origen = "zwo"
        try RepositorioEntrenos(context: ctx).guardar(e)
        try ctx.save()
    }

    func exportar() throws -> URL {
        let wrapper = try Copias.crear(
            context: origen.mainContext, carpetaSesiones: sesionesOrigen,
            plan: .init(inicio: t0, movidas: ["s3-Mié-x": "Jue"]), fecha: t0
        ) { url in Data("FIT de \(url.lastPathComponent)".utf8) }
        let url = dir.appendingPathComponent("SOMMET-copia")
        try wrapper.write(to: url, options: .atomic, originalContentsURL: nil)
        return url
    }

    @Test("Exporta una carpeta con copia.json, las muestras y un .fit por sesión")
    func paquete() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        try rellenarOrigen()
        let url = try exportar()
        let fm = FileManager.default
        #expect(fm.fileExists(atPath: url.appendingPathComponent("copia.json").path))
        #expect(fm.fileExists(atPath: url.appendingPathComponent("sesiones/abc.sesion").path))
        let fits = try fm.contentsOfDirectory(atPath: url.appendingPathComponent("fit").path)
        #expect(fits == ["abc.fit"])
    }

    @Test("Importar en otra app deja lo mismo: perfil, sesión con su archivo y subida, salida, entreno y plan")
    func idaYVuelta() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        try rellenarOrigen()
        let url = try exportar()
        let ctx = destino.mainContext
        let r = try Copias.restaurar(desde: url, context: ctx, carpetaSesiones: sesionesDestino)
        #expect(r.sesionesNuevas == 1)
        #expect(r.plan == .init(inicio: t0, movidas: ["s3-Mié-x": "Jue"]))
        let perfil = try RepositorioPerfil(context: ctx).perfil()
        #expect(perfil.nombre == "Aitor" && perfil.ftp == 192 && perfil.fcMax == 185)
        let sesion = try #require(try RepositorioSesiones(context: ctx).ultimas(5).first)
        #expect(sesion.nombre == "Tempo 3×10'" && sesion.tss == 56 && sesion.esfuerzo == 6 && sesion.notas == "Bien")
        #expect(sesion.entrenoID == "tempo-3x10")
        #expect(sesion.subidas?.first?.idRemoto == "i9")
        #expect(try Data(contentsOf: sesionesDestino.appendingPathComponent("abc.sesion")) == Data("muestras".utf8))
        #expect(try RepositorioSalidas(context: ctx).todas().map(\.idRemoto) == ["i7"])
        #expect(try RepositorioEntrenos(context: ctx).todos().map(\.nombre) == ["Mi zwo"])
        #expect(try RepositorioBicis(context: ctx).todas().count == 1)
    }

    @Test("Importar dos veces no duplica nada")
    func sinDuplicar() throws {
        defer { try? FileManager.default.removeItem(at: dir) }
        try rellenarOrigen()
        let url = try exportar()
        let ctx = destino.mainContext
        _ = try Copias.restaurar(desde: url, context: ctx, carpetaSesiones: sesionesDestino)
        let r = try Copias.restaurar(desde: url, context: ctx, carpetaSesiones: sesionesDestino)
        #expect(r.sesionesNuevas == 0)
        #expect(r.sesionesRepetidas == 1)
        #expect(try RepositorioSesiones(context: ctx).ultimas(10).count == 1)
        #expect(try RepositorioSalidas(context: ctx).todas().count == 1)
        #expect(try RepositorioEntrenos(context: ctx).todos().count == 1)
        #expect(try RepositorioBicis(context: ctx).todas().count == 1)
    }

    @Test("Una carpeta sin copia.json: error que dice qué hacer")
    func noEsCopia() {
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(throws: Copias.Error.noEsCopia) {
            try Copias.restaurar(desde: dir, context: destino.mainContext, carpetaSesiones: sesionesDestino)
        }
    }
}
