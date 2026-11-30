import Foundation
import Testing

@testable import SommetKit

/// Compara las métricas con las actividades reales de `taylor-zwift` y con la carga que calculó
/// intervals.icu. **No hay datos en el repo**: solo corre con `make comparar-taylor`, que pasa las
/// rutas de los datos del Mac del usuario por variables de entorno.
@Suite(
    "Comparación con taylor-zwift e intervals.icu",
    .enabled(if: ProcessInfo.processInfo.environment["SOMMET_ACTIVIDADES_TAYLOR"] != nil))
struct ComparacionTaylorTests {
    struct MuestraTaylor: Decodable {
        let t: Double
        let power: Int?
        let cadence: Int?
        let speedKmh: Double?
        let distance: Double
        let heartRate: Int?
    }

    struct ActividadTaylor: Decodable {
        let id: UUID
        let name: String
        let kind: String
        let ftp: Int
        let samples: [MuestraTaylor]
        let intervalsActivityID: String?
    }

    struct Reciente: Decodable {
        let id: String
        let load: Double?
        let movingSeconds: Double?
    }

    @Test("NP y TSS coinciden con intervals.icu (±1 %) con el mismo FTP")
    func comparar() throws {
        let entorno = ProcessInfo.processInfo.environment
        let carpeta = URL(fileURLWithPath: try #require(entorno["SOMMET_ACTIVIDADES_TAYLOR"]))
        let recientes: [Reciente] =
            try entorno["SOMMET_INTERVALS_RECIENTES"].map {
                try JSONDecoder().decode([Reciente].self, from: Data(contentsOf: URL(fileURLWithPath: $0)))
            } ?? []
        let ftpIntervals = Int(entorno["SOMMET_FTP_INTERVALS"] ?? "185") ?? 185
        let archivos = try FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "indice.json" }

        var comparadas = 0
        print("ACTIVIDAD                                   s     NP   IF    TSS  | icu carga  dif")
        for archivo in archivos.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let a = try JSONDecoder().decode(ActividadTaylor.self, from: Data(contentsOf: archivo))
            let muestras = a.samples.enumerated().map { i, s in
                Muestra(
                    segundo: i, reloj: s.t, potencia: s.power, cadencia: s.cadence, velocidad: s.speedKmh,
                    distancia: s.distance, pulso: s.heartRate)
            }
            let r = ResumenSesion(
                muestras: muestras, ftp: ftpIntervals, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: [])
            let icu = recientes.first { $0.id == a.intervalsActivityID }
            var linea = String(
                format: "%-40@ %5d  %4.0f  %.2f  %5.1f",
                (a.name as NSString).substring(to: min(40, a.name.count)) as NSString,
                r.segundos, r.potenciaNormalizada ?? 0, r.factorIntensidad ?? 0, r.tss ?? 0)
            if let carga = icu?.load, carga > 0, let tss = r.tss, let np = r.potenciaNormalizada {
                let dif = (tss - carga) / carga
                // FTP con el que intervals calculó su carga: NP / IF, con IF = √(carga / (horas × 100)).
                let ftpDeducido = np / (carga / (Double(r.segundos) / 3600 * 100)).squareRoot()
                linea += String(format: "  | %5.0f    %+.1f %%  FTP icu ≈ %.0f W", carga, dif * 100, ftpDeducido)
                if abs(ftpDeducido - Double(ftpIntervals)) / Double(ftpIntervals) <= 0.03 {
                    // Mismo FTP: la carga de intervals viene redondeada a entero, se admite ±1 % o ±0,5.
                    #expect(abs(tss - carga) <= max(carga * 0.01, 0.5) + 0.5, "\(a.name): \(tss) frente a \(carga)")
                    comparadas += 1
                } else {
                    // intervals guarda el FTP por fecha: ese día tenía otro y no se puede comparar el TSS.
                    linea += "  (otro FTP en intervals ese día: no se compara)"
                }
            }
            print(linea)
        }
        print("Comparadas con intervals.icu: \(comparadas)")
        #expect(!archivos.isEmpty)
    }
}
