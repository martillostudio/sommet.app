import Foundation
import SommetKit
import Testing

@testable import SommetBluetooth

@MainActor
@Suite("Dispositivos simulados")
struct SimuladosTests {
    let clock = ManualClock()

    func makeDemo() -> (SimDeviceProvider, DeviceHub) {
        let provider = SimDeviceProvider(clock: clock, ftp: 185, maxHeartRate: 185)
        let hub = DeviceHub(provider: provider, memory: InMemoryDeviceMemory(provider.allRemembered), clock: clock)
        return (provider, hub)
    }

    @Test("En modo demo se conecta todo en menos de un segundo")
    func conectaTodo() {
        let (_, hub) = makeDemo()
        hub.start()
        clock.advance(by: 1)
        #expect(hub.devices.count == 4)
        #expect(hub.devices.allSatisfy { $0.status == .connected })
        // El rodillo va enchufado: sin batería. Banda y mandos, con batería.
        #expect(hub.devices.allSatisfy { ($0.kind == .trainer) == ($0.batteryPercent == nil) })
    }

    @Test("El rodillo simulado sigue el objetivo ERG con algo de ruido y cadencia de 85–95")
    func erg() {
        let (_, hub) = makeDemo()
        hub.start()
        clock.advance(by: 1)
        hub.apply(.targetPower(watts: 200))
        clock.advance(by: 20)
        let power = hub.bikeData.powerWatts ?? 0
        let cadence = hub.bikeData.cadenceRpm ?? 0
        #expect(abs(power - 200) <= 6)
        #expect((85...95).contains(cadence))
        #expect((hub.bikeData.speedKmh ?? 0) > 25)
    }

    @Test("El pulso simulado sube con la potencia")
    func pulsoSube() throws {
        let (_, hub) = makeDemo()
        hub.start()
        clock.advance(by: 1)
        hub.apply(.targetPower(watts: 100))
        clock.advance(by: 180)
        let easy = try #require(hub.heartRateBpm)
        hub.apply(.targetPower(watts: 180))
        clock.advance(by: 180)
        let hard = try #require(hub.heartRateBpm)
        #expect(hard > easy + 15)
    }

    @Test("Una pulsación simulada llega una vez aunque el izquierdo la reenvíe")
    func pulsacionConEco() {
        let (provider, hub) = makeDemo()
        var presses: [ZwiftButton] = []
        hub.onButtonPress = { presses.append($0) }
        hub.start()
        clock.advance(by: 1)
        provider.press(.a)
        clock.advance(by: 0.5)
        provider.press(.shiftDownLeft)
        clock.advance(by: 0.5)
        #expect(presses == [.a, .shiftDownLeft])
    }

    @Test("Si el rodillo simulado se cae 5 s, vuelve solo en menos de 10 s y recupera el objetivo")
    func cortePasajero() throws {
        let (provider, hub) = makeDemo()
        var availability: [Bool] = []
        hub.onTrainerAvailabilityChanged = { availability.append($0) }
        hub.start()
        clock.advance(by: 1)
        hub.apply(.targetPower(watts: 160))

        provider.trainer.simulateDropout(seconds: 5)
        #expect(!hub.trainerAvailable)
        clock.advance(by: 9.9)
        #expect(hub.trainerAvailable)
        #expect(availability == [true, false, true])
        #expect(provider.trainer.target == .targetPower(watts: 160))
    }

    @Test("Si el Click izquierdo simulado se bloquea, el vigilante lo reconecta solo y vuelve a funcionar")
    func izquierdoBloqueado() {
        let (provider, hub) = makeDemo()
        var presses: [ZwiftButton] = []
        hub.onButtonPress = { presses.append($0) }
        hub.start()
        clock.advance(by: 6)
        provider.left.simulateBlock()
        provider.press(.left)  // bloqueado: no llega
        clock.advance(by: 30)
        provider.press(.left)
        clock.advance(by: 0.5)

        #expect(presses == [.left])
        let resumen = hub.registroMandos.resumen.first { $0.mando.hasPrefix("Click izquierdo") }
        #expect(resumen?.reconexionesSilenciosas == 1)
        #expect((resumen?.recuperacionMaxima ?? 99) < 3)
        #expect(hub.message == nil)
    }

    @Test("El Click derecho simulado no manda batería en reposo, como el real")
    func derechoCallado() {
        let (provider, hub) = makeDemo()
        hub.start()
        clock.advance(by: 60)
        let baterias = hub.registroMandos.entradas.filter {
            if case .bateria = $0.suceso { $0.mando.hasPrefix("Click derecho") } else { false }
        }
        #expect(baterias.count == 1)  // solo la de al conectar
        // Y el vigilante no lo reconecta aunque calle.
        let derecho = hub.registroMandos.resumen.first { $0.mando.hasPrefix("Click derecho") }
        #expect(derecho?.reconexionesSilenciosas == 0)
        #expect(derecho?.desconexiones == 0)
        _ = provider
    }

    @Test("Escanear encuentra los cuatro dispositivos simulados")
    func escaneo() {
        let provider = SimDeviceProvider(clock: clock, ftp: 185, maxHeartRate: 185)
        let hub = DeviceHub(provider: provider, memory: InMemoryDeviceMemory(), clock: clock)
        hub.start()
        hub.startScan()
        clock.advance(by: 3)
        #expect(Set(hub.discovered.map(\.kind)) == [.trainer, .heartRate, .controller])
        #expect(hub.discovered.count == 4)
    }
}

@Suite("Teclado en modo demo")
struct SimKeyMapTests {
    @Test("Teclas → botones de los Click")
    func mapa() {
        #expect(SimKeyMap.button(for: "+") == .shiftUpRight)
        #expect(SimKeyMap.button(for: "-") == .shiftDownLeft)
        #expect(SimKeyMap.button(for: "a") == .a)
        #expect(SimKeyMap.button(for: "B") == .b)
        #expect(SimKeyMap.button(for: "y") == .y)
        #expect(SimKeyMap.button(for: "z") == .z)
        #expect(SimKeyMap.button(for: "↑") == .up)
        #expect(SimKeyMap.button(for: "q") == nil)
    }

    @Test("Cada botón sale por su mando (izquierdo: −, flechas; derecho: +, A, B, Y, Z)")
    func lado() {
        #expect(SimKeyMap.isLeft(.shiftDownLeft))
        #expect(SimKeyMap.isLeft(.left))
        #expect(!SimKeyMap.isLeft(.a))
        #expect(!SimKeyMap.isLeft(.shiftUpRight))
    }
}
