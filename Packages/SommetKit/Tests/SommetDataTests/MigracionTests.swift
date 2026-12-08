import Foundation
import SommetKit
import SwiftData
import Testing

@testable import SommetData

/// V1 → V2: lo guardado con la V1 se abre con la V2 sin perder nada, y `entrenoID` se completa después.
@MainActor
@Suite("Migración del esquema")
struct MigracionTests {
    @Test("Un almacén de la V1 se abre con la V2 y conserva las sesiones")
    func v1aV2() throws {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("migracion-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let url = carpeta.appendingPathComponent("Sommet.store")
        let tempo = try #require(Workout.library.first { $0.id == "tempo-3x10" })

        do {
            let schema = Schema(versionedSchema: EsquemaV1.self)
            let v1 = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
            let s = EsquemaV1.Sesion(fecha: Date(timeIntervalSince1970: 1_796_000_000))
            s.nombre = tempo.name
            s.tss = 56
            v1.mainContext.insert(s)
            let libre = EsquemaV1.Sesion(fecha: Date(timeIntervalSince1970: 1_796_100_000))
            libre.nombre = Progreso.nombreRodajeLibre
            v1.mainContext.insert(libre)
            try v1.mainContext.save()
        }

        let schema = Schema(versionedSchema: EsquemaV2.self)
        let v2 = try ModelContainer(
            for: schema, migrationPlan: PlanMigracion.self, configurations: ModelConfiguration(schema: schema, url: url)
        )
        let repo = RepositorioSesiones(context: v2.mainContext)
        let sesiones = try repo.ultimas(10)
        #expect(sesiones.count == 2)
        #expect(sesiones.allSatisfy { $0.entrenoID == nil })
        #expect(sesiones.last?.tss == 56)

        let completadas = try repo.completarEntrenoID(carpetaSesiones: carpeta)
        #expect(completadas == 1)
        #expect(try repo.ultimas(10).map(\.entrenoID) == [nil, "tempo-3x10"])
        // La segunda vez no hay nada que hacer.
        #expect(try repo.completarEntrenoID(carpetaSesiones: carpeta) == 0)
    }

    @Test("El id del archivo de muestras manda sobre el nombre")
    func desdeArchivo() throws {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("migracion-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let contenedor = try Almacen.contenedor(enMemoria: true)
        let inicio = Date(timeIntervalSince1970: 1_796_000_000)
        let cabecera = CabeceraSesion(id: UUID(), inicio: inicio, nombre: "Mi Z2", workoutID: "guardado-7", ftp: 185)
        let grabador = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera)
        try grabador.terminar(en: inicio.addingTimeInterval(60))
        let s = Sesion(fecha: inicio)
        s.nombre = "Mi Z2"
        s.archivoMuestras = "\(cabecera.id.uuidString).\(GrabadorSesion.extensionArchivo)"
        let repo = RepositorioSesiones(context: contenedor.mainContext)
        try repo.guardar(sesion: s)
        #expect(try repo.completarEntrenoID(carpetaSesiones: carpeta) == 1)
        #expect(s.entrenoID == "guardado-7")
    }
}
