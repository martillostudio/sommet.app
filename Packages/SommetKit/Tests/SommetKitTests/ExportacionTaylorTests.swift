import Foundation
import Testing

@testable import SommetKit

/// Datos inventados con el formato de `taylor-zwift` (no son los del usuario).
@Suite("Leer la exportación de taylor-zwift")
struct ExportacionTaylorTests {
    func carpeta() throws -> URL {
        try #require(Bundle.module.url(forResource: "taylor", withExtension: nil, subdirectory: "Recursos"))
    }

    @Test("Lee actividades, índice y perfil")
    func leer() throws {
        let e = try ExportacionTaylor(carpeta: try carpeta())
        #expect(e.actividades.count == 1)
        #expect(e.perfil == PerfilTaylor(ftp: 185, pesoKg: 70, fcMax: 185, desarrollo: "grx-1x12"))
        let a = try #require(e.actividades.first)
        #expect(a.name == "Resistencia de prueba")
        #expect(a.workoutID == "z2-60")
        #expect(a.ftp == 200)
        #expect(a.intervalsActivityID == "i100")
        #expect(a.start == ISO8601DateFormatter().date(from: "2026-11-19T18:22:23Z"))
        #expect(e.resumenTaylor[a.id]?.tss == 1)
    }

    @Test("Convierte las muestras: una por segundo, con su reloj y sus datos")
    func muestras() throws {
        let a = try #require(try ExportacionTaylor(carpeta: try carpeta()).actividades.first)
        let m = a.muestras
        #expect(m.map(\.segundo) == [0, 1, 2, 3])
        #expect(m[1].potencia == 150)
        #expect(m[1].cadencia == 85)
        #expect(m[1].velocidad == 30)
        #expect(m[1].pulso == 100)
        #expect(m[3].pulso == nil)
        #expect(abs(m[3].reloj - 3.9) < 1e-9)
        #expect(abs(m[3].distancia - 25.8) < 1e-9)
    }

    @Test("La cabecera de la sesión conserva el id, la fecha, el entreno y el FTP")
    func cabecera() throws {
        let a = try #require(try ExportacionTaylor(carpeta: try carpeta()).actividades.first)
        let c = a.cabecera
        #expect(c.id == a.id)
        #expect(c.inicio == a.start)
        #expect(c.nombre == "Resistencia de prueba")
        #expect(c.workoutID == "z2-60")
        #expect(c.ftp == 200)
    }

    @Test("Una carpeta sin actividades da error claro")
    func vacia() throws {
        let vacia = FileManager.default.temporaryDirectory.appendingPathComponent("vacia-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: vacia, withIntermediateDirectories: true)
        #expect(throws: ExportacionTaylor.Error.sinActividades) { try ExportacionTaylor(carpeta: vacia) }
    }

    @Test("Fechas en número (formato antiguo) también se leen")
    func fechaNumerica() throws {
        let json =
            #"{"id":"AAAA0000-0000-0000-0000-000000000002","start":817409887,"name":"x","kind":"Libre","ftp":185,"samples":[]}"#
        let a = try ExportacionTaylor.decodificador.decode(ActividadTaylor.self, from: Data(json.utf8))
        #expect(a.start == Date(timeIntervalSinceReferenceDate: 817_409_887))
    }
}

/// Con la exportación real del usuario (`make exportar-taylor`); no hay datos en el repo.
@Suite(
    "Exportación real de taylor-zwift",
    .enabled(if: ProcessInfo.processInfo.environment["SOMMET_EXPORTACION_TAYLOR"] != nil))
struct ExportacionTaylorRealTests {
    @Test("Se leen todas las actividades y el TSS de SOMMET coincide con el de taylor-zwift")
    func todas() throws {
        let ruta = try #require(ProcessInfo.processInfo.environment["SOMMET_EXPORTACION_TAYLOR"])
        let e = try ExportacionTaylor(carpeta: URL(fileURLWithPath: ruta))
        #expect(e.fallidos.isEmpty, "No se pudieron leer: \(e.fallidos)")
        print("ACTIVIDAD                                  FTP   TSS SOMMET  TSS taylor")
        for a in e.actividades {
            let r = ResumenSesion(
                muestras: a.muestras, ftp: a.ftp, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: [])
            let taylor = e.resumenTaylor[a.id]?.tss
            print(
                String(
                    format: "%-40@ %4d   %9.1f  %10@", (a.name.prefix(40).description as NSString), a.ftp,
                    r.tss ?? 0, (taylor.map { String(format: "%.0f", $0) } ?? "—") as NSString))
            if let taylor, let tss = r.tss {
                // taylor-zwift guarda el TSS redondeado a entero.
                #expect(abs(tss - taylor) <= 1, "\(a.name): \(tss) frente a \(taylor)")
            }
        }
    }
}
