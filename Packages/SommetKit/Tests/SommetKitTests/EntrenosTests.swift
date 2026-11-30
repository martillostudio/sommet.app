import Foundation
import Testing

@testable import SommetKit

@Suite("Entrenos de SOMMET (F3.5)")
struct EntrenosTests {
    @Test("Ningún entreno baja de 60 min salvo recuperación y tests")
    func sesentaMinutos() {
        for w in Workout.library where w.category != .recovery && w.category != .test {
            #expect(w.durationSeconds >= 3600, "\(w.id) dura \(w.durationSeconds / 60) min")
        }
    }

    @Test("La biblioteca cubre los tipos del plan")
    func tipos() {
        let ids = Set(Workout.library.map(\.id))
        for id in [
            "z2-60", "z2-90", "tempo-3x10", "ss-2x20", "umbral-3x12", "vo2-4x4", "fuerza-5x5", "recuperacion-30",
        ] {
            #expect(ids.contains(id), "falta \(id)")
        }
        let categorias = Set(Workout.library.map(\.category))
        #expect(categorias.isSuperset(of: [.endurance, .tempo, .sweetSpot, .threshold, .vo2max, .strength, .recovery]))
    }

    @Test("Objetivos por segundo: uno por segundo, en vatios, nil en lo libre")
    func porSegundo() {
        let w = Workout(
            id: "p", name: "p", category: .tempo, summary: "",
            steps: [
                .ramp(seconds: 10, from: 0.5, to: 1.0),
                .intervals(repeats: 2, onSeconds: 3, onPower: 1.2, offSeconds: 2, offPower: 0.5),
                .freeRide(seconds: 4),
            ])
        let o = w.targetsPerSecond(ftp: 200)
        #expect(o.count == w.durationSeconds)
        #expect(o.count == 10 + 10 + 4)
        // Rampa: se toma el centro de cada segundo (100 W → 200 W).
        #expect(o[0] == 105)
        #expect(o[9] == 195)
        #expect(zip(o[0..<10], o[1..<10]).allSatisfy { ($0 ?? 0) <= ($1 ?? 0) })
        #expect(Array(o[10..<20]) == [240, 240, 240, 100, 100, 240, 240, 240, 100, 100])
        #expect(o[20..<24].allSatisfy { $0 == nil })
    }

    @Test("La cadencia objetivo de cada segundo")
    func cadenciaPorSegundo() throws {
        let w = try #require(Workout.library.first { $0.id == "fuerza-5x5" })
        let rpm = w.segments.compactMap(\.cadence)
        #expect(rpm.allSatisfy { $0 == 55 })
        #expect(rpm.count == 5)
    }

    @Test("Tramos para el perfil: media de cada tramo; libre = 50 %")
    func tramosPerfil() {
        let w = Workout(
            id: "t", name: "t", category: .tempo, summary: "",
            steps: [.ramp(seconds: 60, from: 0.4, to: 0.8), .freeRide(seconds: 30), .steady(seconds: 10, power: 1)])
        #expect(w.tramos.map(\.longitud) == [60, 30, 10])
        let valores = w.tramos.map(\.valor)
        #expect(zip(valores, [0.6, 0.5, 1.0]).allSatisfy { abs($0 - $1) < 1e-9 })
    }

    @Test("Los pasos se guardan y se leen (Codable), toda la biblioteca")
    func codable() throws {
        for w in Workout.library {
            let data = try JSONEncoder().encode(w.steps)
            #expect(try JSONDecoder().decode([WorkoutStep].self, from: data) == w.steps, "\(w.id)")
        }
    }
}

@Suite("Archivos .zwo de ejemplo")
struct ZwoArchivosTests {
    func archivo(_ nombre: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: nombre, withExtension: "zwo", subdirectory: "Recursos"))
        return try Data(contentsOf: url)
    }

    @Test("Sweet spot con cadencias, textos y esfuerzo máximo")
    func sweetSpot() throws {
        let w = try ZwoParser.parse(try archivo("sweet-spot-cadencias"), id: "ss")
        #expect(w.name == "Sweet spot con cadencias")
        #expect(w.summary.hasPrefix("2×12'"))
        #expect(w.durationSeconds == 600 + 720 + 300 + 720 + 3 * 120 + 15 + 480)
        #expect(w.segments.filter { $0.cadence == 70 }.count == 1)
        #expect(w.segments.filter { $0.cadence == 100 }.count == 3)
        // El esfuerzo máximo es un tramo libre.
        #expect(w.segments.contains { $0.isFree && $0.durationSeconds == 15 })
        // La vuelta a la calma baja.
        #expect(w.steps.last == .ramp(seconds: 480, from: 0.65, to: 0.40))
    }

    @Test("Variantes de otras apps: minúsculas, decimales, rangos y nombre con espacios")
    func variantes() throws {
        let w = try ZwoParser.parse(try archivo("variantes"), id: "v")
        #expect(w.name == "Variantes de otras apps")
        #expect(w.summary == "Importado de un fichero .zwo.")
        #expect(w.steps.first == .ramp(seconds: 300, from: 0.5, to: 0.7))
        // Con rangos «PowerOnLow/High» se toma el alto.
        #expect(w.steps[1] == .intervals(repeats: 2, onSeconds: 60, onPower: 1.10, offSeconds: 60, offPower: 0.55))
        #expect(w.steps[2] == .steady(seconds: 120, power: 0.6))
        #expect(w.steps.last == .ramp(seconds: 300, from: 0.6, to: 0.4))
    }

    @Test("Ida y vuelta: lo que escribimos se lee igual")
    func idaYVuelta() throws {
        let w = try ZwoParser.parse(try archivo("sweet-spot-cadencias"), id: "ss")
        let otra = try ZwoParser.parse(ZwoEncoder.encode(w), id: "ss")
        #expect(otra.steps == w.steps)
    }
}
