import Foundation
import SommetKit
import SwiftData
import Testing

@testable import SommetData

/// Datos inventados con el formato de `taylor-zwift`.
@MainActor
@Suite("Importar de taylor-zwift")
struct ImportadorTaylorTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let carpetaExportacion: URL
    let carpetaSesiones: URL

    init() throws {
        container = try Almacen.contenedor(enMemoria: true)
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("sommet-imp-\(UUID().uuidString)")
        carpetaExportacion = base.appendingPathComponent("exportacion")
        carpetaSesiones = base.appendingPathComponent("Sesiones")
        try FileManager.default.createDirectory(at: carpetaExportacion, withIntermediateDirectories: true)
        // Una hora a 185 W (FTP de la actividad 185 → IF 1, TSS 100) y 10 min suaves sin subir.
        try actividad(
            id: "AAAA0000-0000-0000-0000-000000000001", nombre: "Hora al FTP", segundos: 3600, vatios: 185, ftp: 185,
            intervals: "i100")
        try actividad(
            id: "AAAA0000-0000-0000-0000-000000000002", nombre: "Suave", segundos: 600, vatios: 100, ftp: 185,
            intervals: nil, inicio: "2026-11-20T18:00:00Z")
        let indice = #"{"summaries":[{"id":"AAAA0000-0000-0000-0000-000000000001","tss":100,"normalizedPower":185}]}"#
        try Data(indice.utf8).write(to: carpetaExportacion.appendingPathComponent("indice.json"))
        let perfil = #"{"ftp":190,"pesoKg":70,"fcMax":186,"desarrollo":"grx-1x12"}"#
        try Data(perfil.utf8).write(to: carpetaExportacion.appendingPathComponent("perfil.json"))
    }

    func actividad(
        id: String, nombre: String, segundos: Int, vatios: Int, ftp: Int, intervals: String?,
        inicio: String = "2026-11-19T18:22:23Z"
    ) throws {
        let muestras = (0..<segundos).map { i in
            #"{"t":\#(i),"power":\#(vatios),"cadence":90,"speedKmh":30,"distance":\#(Double(i) * 8.33),"heartRate":130}"#
        }
        let intervalsJSON = intervals.map { #","intervalsActivityID":"\#($0)""# } ?? ""
        let json =
            #"{"id":"\#(id)","start":"\#(inicio)","name":"\#(nombre)","kind":"Entreno","workoutID":"z2-60","ftp":\#(ftp)\#(intervalsJSON),"samples":[\#(muestras.joined(separator: ","))]}"#
        try Data(json.utf8).write(to: carpetaExportacion.appendingPathComponent("\(id).json"))
    }

    func importador() -> ImportadorTaylor {
        ImportadorTaylor(context: context, carpetaSesiones: carpetaSesiones)
    }

    @Test("Cada actividad pasa a una sesión con sus métricas y su archivo de muestras")
    func importar() throws {
        let r = try importador().importar(try ExportacionTaylor(carpeta: carpetaExportacion))
        #expect(r.importadas.count == 2)
        #expect(r.yaEstaban == 0)

        let sesiones = try RepositorioSesiones(context: context).ultimas(10)
        #expect(sesiones.map(\.nombre) == ["Suave", "Hora al FTP"])
        let hora = try #require(sesiones.last)
        #expect(hora.duracionSegundos == 3600)
        #expect(hora.ftpUsado == 185)
        #expect(abs((hora.tss ?? 0) - 100) < 0.01)
        #expect(abs((hora.potenciaNormalizada ?? 0) - 185) < 0.01)
        #expect(hora.potenciaMedia == 185)
        #expect(abs(hora.kilojulios - 666) < 0.01)
        #expect(hora.fcMedia == 130)
        #expect(hora.cadenciaMedia == 90)

        // El archivo de muestras está y se lee igual.
        let archivo = carpetaSesiones.appendingPathComponent(try #require(hora.archivoMuestras))
        let leida = try GrabadorSesion.leer(archivo)
        #expect(leida.terminada)
        #expect(leida.muestras.count == 3600)
    }

    @Test("Lo que ya estaba subido a intervals.icu queda marcado como subido")
    func subidas() throws {
        _ = try importador().importar(try ExportacionTaylor(carpeta: carpetaExportacion))
        let sesiones = try RepositorioSesiones(context: context).ultimas(10)
        let hora = try #require(sesiones.first { $0.nombre == "Hora al FTP" })
        let suave = try #require(sesiones.first { $0.nombre == "Suave" })
        #expect(hora.estadoSubida(.intervals) == .subida)
        #expect(hora.subidas?.first?.idRemoto == "i100")
        #expect(suave.estadoSubida(.intervals) == nil)
    }

    @Test("Compara el TSS de SOMMET con el que calculó taylor-zwift")
    func comparacion() throws {
        let r = try importador().importar(try ExportacionTaylor(carpeta: carpetaExportacion))
        let fila = try #require(r.importadas.first { $0.nombre == "Hora al FTP" })
        #expect(abs((fila.tssSommet ?? 0) - 100) < 0.01)
        #expect(fila.tssTaylor == 100)
    }

    @Test("Importar dos veces no duplica")
    func sinDuplicados() throws {
        let e = try ExportacionTaylor(carpeta: carpetaExportacion)
        _ = try importador().importar(e)
        let otra = try importador().importar(e)
        #expect(otra.importadas.isEmpty)
        #expect(otra.yaEstaban == 2)
        #expect(try context.fetchCount(FetchDescriptor<Sesion>()) == 2)
    }

    @Test("Aplicar el perfil de taylor-zwift: FTP, peso, FC máxima y desarrollo de la bici activa")
    func perfil() throws {
        try ConfiguracionInicial.crearSiFalta(en: context)
        let e = try ExportacionTaylor(carpeta: carpetaExportacion)
        try importador().aplicarPerfil(try #require(e.perfil))
        let p = try RepositorioPerfil(context: context).perfil()
        #expect(p.ftp == 190)
        #expect(p.pesoKg == 70)
        #expect(p.fcMax == 186)
        #expect(try RepositorioBicis(context: context).activa()?.desarrollo?.predefinido == "grx-1x12")
    }
}
