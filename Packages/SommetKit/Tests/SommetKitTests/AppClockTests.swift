import Foundation
import Testing

@testable import SommetKit

@MainActor
@Suite("Reloj inyectable")
struct AppClockTests {
    @Test("El reloj manual dispara las tareas al llegar su hora, en orden")
    func dispara() {
        let clock = ManualClock()
        var fired: [String] = []
        clock.schedule(after: 2) { fired.append("b") }
        clock.schedule(after: 1) { fired.append("a") }
        clock.advance(by: 1.5)
        #expect(fired == ["a"])
        #expect(clock.now == 1.5)
        clock.advance(by: 1)
        #expect(fired == ["a", "b"])
    }

    @Test("El reloj manual también da la fecha, que avanza con él")
    func fecha() {
        let origen = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = ManualClock(fecha: origen)
        clock.advance(by: 90)
        #expect(clock.date == origen.addingTimeInterval(90))
    }

    @Test("Una tarea cancelada no se dispara")
    func cancelar() {
        let clock = ManualClock()
        var fired = false
        let task = clock.schedule(after: 1) { fired = true }
        task.cancel()
        clock.advance(by: 5)
        #expect(!fired)
    }

    @Test("Las tareas programadas desde otra tarea también se disparan si les toca")
    func encadenadas() {
        let clock = ManualClock()
        var count = 0
        func tick() {
            count += 1
            clock.schedule(after: 0.25) { tick() }
        }
        clock.schedule(after: 0.25) { tick() }
        clock.advance(by: 1)
        #expect(count == 4)
    }
}

@Suite("Espera entre reconexiones")
struct ReconnectionBackoffTests {
    @Test("1, 2, 4, 8 y luego 10 s como máximo")
    func esperas() {
        let backoff = ReconnectionBackoff()
        #expect((0..<7).map(backoff.delay(forAttempt:)) == [1, 2, 4, 8, 10, 10, 10])
    }
}
