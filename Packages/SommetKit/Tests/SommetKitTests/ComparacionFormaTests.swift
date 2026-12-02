import Foundation
import Testing

@testable import SommetKit

/// Compara CTL y ATL con la forma que calculó intervals.icu, con las actividades y la forma que
/// `taylor-zwift` guarda en caché. **No hay datos en el repo**: solo corre con `make comparar-taylor`.
@Suite(
    "Comparación de la forma con intervals.icu",
    .enabled(if: ProcessInfo.processInfo.environment["SOMMET_INTERVALS_FORMA"] != nil))
struct ComparacionFormaTests {
    /// Fechas en segundos desde el 1-ene-2001 (como las guarda `JSONEncoder` por defecto).
    struct DiaIntervals: Decodable {
        let date: Double
        let fitness: Double
        let fatigue: Double
    }

    struct Reciente: Decodable {
        let start: Double
        let load: Double?
    }

    @Test("CTL y ATL coinciden con intervals.icu (±0,5) desde la primera actividad hasta la última")
    func comparar() throws {
        let entorno = ProcessInfo.processInfo.environment
        let forma = try JSONDecoder().decode(
            [DiaIntervals].self,
            from: Data(contentsOf: URL(fileURLWithPath: try #require(entorno["SOMMET_INTERVALS_FORMA"]))))
        let recientes = try JSONDecoder().decode(
            [Reciente].self,
            from: Data(contentsOf: URL(fileURLWithPath: try #require(entorno["SOMMET_INTERVALS_RECIENTES"]))))
        let calendario = Calendar.current
        let cargas = recientes.map {
            Carga(fecha: Date(timeIntervalSinceReferenceDate: $0.start), tss: $0.load ?? 0)
        }
        let porDia = Dictionary(
            forma.map { (calendario.startOfDay(for: Date(timeIntervalSinceReferenceDate: $0.date)), $0) },
            uniquingKeysWith: { a, _ in a })
        let primera = try #require(cargas.map(\.fecha).min())
        let ultima = try #require(cargas.map(\.fecha).max())
        // Se parte de lo que tenía intervals.icu el día antes de la primera actividad.
        let antes = try #require(calendario.date(byAdding: .day, value: -1, to: calendario.startOfDay(for: primera)))
        let partida = try #require(porDia[antes])
        let serie = CargaForma.serie(
            cargas: cargas, desde: primera, hasta: ultima, calendario: calendario,
            inicial: Forma(ctl: partida.fitness, atl: partida.fatigue))

        var comparados = 0
        var maxCTL = 0.0
        var maxATL = 0.0
        for d in serie {
            guard let i = porDia[d.fecha] else { continue }
            maxCTL = max(maxCTL, abs(d.ctl - i.fitness))
            maxATL = max(maxATL, abs(d.atl - i.fatigue))
            comparados += 1
        }
        print("Días comparados: \(comparados) · diferencia máxima CTL \(maxCTL) · ATL \(maxATL)")
        #expect(comparados > 7)
        #expect(maxCTL < 0.5)
        #expect(maxATL < 0.5)
    }
}
