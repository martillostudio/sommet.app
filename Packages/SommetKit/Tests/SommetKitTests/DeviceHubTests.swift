import Foundation
import Testing

@testable import SommetKit

// MARK: Dispositivos falsos

@MainActor
class FakeDevice: Device {
    let id: UUID
    let name: String
    let kind: DeviceKind
    var onEvent: (@MainActor (DeviceEvent) -> Void)?
    var connectCalls = 0
    var disconnectCalls = 0

    init(id: UUID = UUID(), name: String, kind: DeviceKind) {
        self.id = id
        self.name = name
        self.kind = kind
    }

    func connect() { connectCalls += 1 }
    func disconnect() { disconnectCalls += 1 }
    func send(_ event: DeviceEvent) { onEvent?(event) }
    /// Conecta del todo: enlace + listo.
    func comeUp() {
        send(.linked)
        send(.ready)
    }
}

@MainActor
final class FakeTrainer: FakeDevice, TrainerDevice {
    var applied: [TrainerTarget] = []
    func apply(_ target: TrainerTarget) { applied.append(target) }
}

@MainActor
final class FakeHeartRate: FakeDevice, HeartRateDevice {}

@MainActor
final class FakeController: FakeDevice, ControllerDevice {}

@MainActor
final class FakeProvider: DeviceProvider {
    var onDiscovered: (@MainActor (DiscoveredDevice) -> Void)?
    var scanning = false
    var made: [UUID: FakeDevice] = [:]

    func startScan() { scanning = true }
    func stopScan() { scanning = false }

    func device(id: UUID, name: String, kind: DeviceKind) -> (any Device)? {
        if let d = made[id] { return d }
        let d: FakeDevice
        switch kind {
        case .trainer: d = FakeTrainer(id: id, name: name, kind: kind)
        case .heartRate: d = FakeHeartRate(id: id, name: name, kind: kind)
        case .controller: d = FakeController(id: id, name: name, kind: kind)
        case .other: return nil
        }
        made[id] = d
        return d
    }

    func announce(_ name: String, _ kind: DeviceKind, id: UUID = UUID()) -> DiscoveredDevice {
        let d = DiscoveredDevice(id: id, name: name, kind: kind, rssi: -50)
        onDiscovered?(d)
        return d
    }
}

// MARK: Tests

@MainActor
@Suite("Gestor de dispositivos")
struct DeviceHubTests {
    let provider = FakeProvider()
    let memory = InMemoryDeviceMemory()
    let clock = ManualClock()

    func makeHub() -> DeviceHub {
        DeviceHub(provider: provider, memory: memory, clock: clock)
    }

    func status(_ hub: DeviceHub, _ id: UUID) -> DeviceStatus? {
        hub.devices.first { $0.id == id }?.status
    }

    @Test("Al abrir, conecta solo los dispositivos recordados")
    func conectaRecordados() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "KICKR CORE 7A53", kind: .trainer)])
        let hub = makeHub()
        hub.start()

        let trainer = try #require(provider.made[id])
        #expect(trainer.connectCalls == 1)
        #expect(status(hub, id) == .searching)
        trainer.send(.linked)
        #expect(status(hub, id) == .connecting)
        trainer.send(.ready)
        #expect(status(hub, id) == .connected)
    }

    @Test("Escanear lista lo nuevo, sin repetir ni incluir lo ya emparejado ni lo desconocido")
    func escaneo() {
        let known = UUID()
        memory.save([RememberedDevice(id: known, name: "KICKR", kind: .trainer)])
        let hub = makeHub()
        hub.start()
        hub.startScan()
        #expect(hub.isScanning)
        #expect(provider.scanning)
        let click = provider.announce("Zwift Click", .controller)
        _ = provider.announce("Zwift Click", .controller, id: click.id)
        _ = provider.announce("KICKR", .trainer, id: known)
        _ = provider.announce("AirPods", .other)
        #expect(hub.discovered.map(\.id) == [click.id])
        hub.stopScan()
        #expect(!hub.isScanning)
    }

    @Test("Emparejar recuerda el dispositivo y lo conecta")
    func emparejar() throws {
        let hub = makeHub()
        hub.start()
        hub.startScan()
        let found = provider.announce("HRM-Pro", .heartRate)
        hub.pair(found)
        #expect(memory.load() == [RememberedDevice(id: found.id, name: "HRM-Pro", kind: .heartRate)])
        #expect(try #require(provider.made[found.id]).connectCalls == 1)
        #expect(hub.discovered.isEmpty)
    }

    @Test("Emparejar un rodillo nuevo sustituye al anterior; los mandos se suman")
    func unRodilloVariosMandos() {
        let hub = makeHub()
        hub.start()
        let a = provider.announce("KICKR A", .trainer)
        let b = provider.announce("KICKR B", .trainer)
        let left = provider.announce("Click", .controller)
        let right = provider.announce("Click", .controller)
        hub.pair(a)
        hub.pair(left)
        hub.pair(right)
        hub.pair(b)
        #expect(Set(memory.load().map(\.id)) == [b.id, left.id, right.id])
        #expect(provider.made[a.id]?.disconnectCalls == 1)
    }

    @Test("Olvidar desconecta y borra de los recordados")
    func olvidar() {
        let hub = makeHub()
        hub.start()
        let d = provider.announce("Click", .controller)
        hub.pair(d)
        hub.forget(d.id)
        #expect(memory.load().isEmpty)
        #expect(hub.devices.isEmpty)
        #expect(provider.made[d.id]?.disconnectCalls == 1)
    }

    @Test("Si se cae, reconecta con espera creciente: 1, 2, 4… hasta 10 s")
    func reconexion() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "KICKR", kind: .trainer)])
        let hub = makeHub()
        hub.start()
        let trainer = try #require(provider.made[id])
        trainer.comeUp()

        trainer.send(.disconnected(error: "apagado"))
        #expect(status(hub, id) == .searching)
        #expect(trainer.connectCalls == 1)
        clock.advance(by: 0.9)
        #expect(trainer.connectCalls == 1)
        clock.advance(by: 0.1)
        #expect(trainer.connectCalls == 2)

        // Sigue fallando: 2, 4, 8, 10, 10 s.
        var expected = 2
        for wait in [2.0, 4, 8, 10, 10] {
            trainer.send(.disconnected(error: "no está"))
            clock.advance(by: wait - 0.01)
            #expect(trainer.connectCalls == expected)
            clock.advance(by: 0.01)
            expected += 1
            #expect(trainer.connectCalls == expected)
        }

        // Al volver, la espera empieza otra vez en 1 s.
        trainer.comeUp()
        trainer.send(.disconnected(error: nil))
        clock.advance(by: 1)
        #expect(trainer.connectCalls == expected + 1)
    }

    @Test("Lo que desconecta el usuario no se reconecta solo")
    func desconexionManual() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "Click", kind: .controller)])
        let hub = makeHub()
        hub.start()
        let click = try #require(provider.made[id])
        click.comeUp()
        hub.disconnect(id)
        #expect(click.disconnectCalls == 1)
        click.send(.disconnected(error: nil))
        clock.advance(by: 60)
        #expect(click.connectCalls == 1)
        #expect(status(hub, id) == .disconnected)

        hub.reconnect(id)
        #expect(click.connectCalls == 2)
        #expect(status(hub, id) == .searching)
    }

    @Test("Una desconexión pendiente cancela la reconexión programada")
    func cancelaReconexion() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "Click", kind: .controller)])
        let hub = makeHub()
        hub.start()
        let click = try #require(provider.made[id])
        click.comeUp()
        click.send(.disconnected(error: "lejos"))
        hub.disconnect(id)
        clock.advance(by: 30)
        #expect(click.connectCalls == 1)
    }

    @Test("Si otra app tiene el control: «sin control» y mensaje claro")
    func otraApp() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "KICKR", kind: .trainer)])
        let hub = makeHub()
        hub.start()
        let trainer = try #require(provider.made[id])
        trainer.comeUp()
        trainer.send(.control(.anotherAppHasControl))
        #expect(status(hub, id) == .noControl)
        #expect(hub.message == FTMSController.Notice.anotherAppHasControl.message)
        // Sin control, un objetivo nuevo se le pasa igual: así vuelve a pedir el control.
        hub.apply(.targetPower(watts: 150))
        #expect((trainer as? FakeTrainer)?.applied == [.targetPower(watts: 150)])
        trainer.send(.control(.controlGranted))
        #expect(status(hub, id) == .connected)
        #expect(hub.message == nil)
    }

    @Test("Perder el rodillo avisa (para pausar) y recuperarlo vuelve a mandar el último objetivo")
    func pausaYRecupera() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "KICKR", kind: .trainer)])
        let hub = makeHub()
        var availability: [Bool] = []
        hub.onTrainerAvailabilityChanged = { availability.append($0) }
        hub.start()
        let trainer = try #require(provider.made[id] as? FakeTrainer)
        trainer.comeUp()
        hub.apply(.targetPower(watts: 200))
        #expect(trainer.applied == [.targetPower(watts: 200)])
        #expect(hub.trainerTarget == .targetPower(watts: 200))

        trainer.send(.disconnected(error: "apagado"))
        clock.advance(by: 1)
        trainer.comeUp()

        #expect(availability == [true, false, true])
        #expect(trainer.applied == [.targetPower(watts: 200), .targetPower(watts: 200)])
    }

    @Test("Datos del rodillo y pulso: la banda manda; si no hay banda, el pulso del rodillo")
    func datos() throws {
        let t = UUID()
        let h = UUID()
        memory.save([
            RememberedDevice(id: t, name: "KICKR", kind: .trainer),
            RememberedDevice(id: h, name: "HRM", kind: .heartRate),
        ])
        let hub = makeHub()
        hub.start()
        let trainer = try #require(provider.made[t])
        let strap = try #require(provider.made[h])
        trainer.comeUp()

        var d = IndoorBikeData()
        d.powerWatts = 210
        d.heartRateBpm = 120
        trainer.send(.trainerData(d))
        #expect(hub.bikeData.powerWatts == 210)
        #expect(hub.heartRateBpm == 120)

        strap.comeUp()
        strap.send(.heartRate(HeartRateMeasurement(bpm: 131, skinContact: true)))
        #expect(hub.heartRateBpm == 131)
        trainer.send(.trainerData(d))
        #expect(hub.heartRateBpm == 131)

        strap.send(.heartRate(HeartRateMeasurement(bpm: 131, skinContact: false)))
        #expect(hub.heartRateBpm == nil)
    }

    @Test("Los datos de un rodillo desconectado se borran")
    func datosAlDesconectar() throws {
        let t = UUID()
        memory.save([RememberedDevice(id: t, name: "KICKR", kind: .trainer)])
        let hub = makeHub()
        hub.start()
        let trainer = try #require(provider.made[t])
        trainer.comeUp()
        var d = IndoorBikeData()
        d.powerWatts = 150
        trainer.send(.trainerData(d))
        trainer.send(.disconnected(error: nil))
        #expect(hub.bikeData == IndoorBikeData())
    }

    @Test("Avisa de cada dato del rodillo y de cada pulso (para la sesión en curso)")
    func avisosDeDatos() throws {
        let t = UUID()
        let h = UUID()
        memory.save([
            RememberedDevice(id: t, name: "KICKR", kind: .trainer),
            RememberedDevice(id: h, name: "HRM", kind: .heartRate),
        ])
        let hub = makeHub()
        var datos: [Int?] = []
        var pulsos: [Int?] = []
        hub.onDatosRodillo = { datos.append($0.powerWatts) }
        hub.onPulso = { pulsos.append($0) }
        hub.start()
        let trainer = try #require(provider.made[t])
        let strap = try #require(provider.made[h])
        trainer.comeUp()
        strap.comeUp()
        var d = IndoorBikeData()
        d.powerWatts = 180
        trainer.send(.trainerData(d))
        strap.send(.heartRate(HeartRateMeasurement(bpm: 140, skinContact: true)))
        strap.send(.heartRate(HeartRateMeasurement(bpm: 0, skinContact: false)))
        #expect(datos == [180])
        #expect(pulsos == [140, nil])
    }

    @Test("Batería por dispositivo")
    func bateria() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "Click", kind: .controller)])
        let hub = makeHub()
        hub.start()
        let click = try #require(provider.made[id])
        click.comeUp()
        click.send(.battery(percent: 64))
        #expect(hub.devices.first?.batteryPercent == 64)
    }

    @Test("Parar desconecta todo sin olvidarlo y no reconecta")
    func parar() throws {
        let id = UUID()
        memory.save([RememberedDevice(id: id, name: "KICKR", kind: .trainer)])
        let hub = makeHub()
        hub.start()
        let trainer = try #require(provider.made[id])
        trainer.comeUp()
        hub.startScan()
        hub.stop()
        #expect(trainer.disconnectCalls == 1)
        #expect(!provider.scanning)
        trainer.send(.disconnected(error: nil))
        clock.advance(by: 60)
        #expect(trainer.connectCalls == 1)
        #expect(memory.load().count == 1)
        #expect(hub.devices.allSatisfy { $0.status == .disconnected })
    }

    @Test("El registro apunta conexiones, pulsaciones (y ecos) y desconexiones de los mandos")
    func registro() throws {
        let left = UUID()
        let right = UUID()
        memory.save([
            RememberedDevice(id: left, name: "Zwift Click", kind: .controller),
            RememberedDevice(id: right, name: "Zwift Click", kind: .controller),
        ])
        let hub = makeHub()
        hub.start()
        let l = try #require(provider.made[left])
        let r = try #require(provider.made[right])
        l.comeUp()
        r.comeUp()
        r.send(.buttons(.a))
        clock.advance(by: 0.08)
        l.send(.buttons(.a))
        r.send(.buttons([]))
        l.send(.buttons([]))
        l.send(.disconnected(error: "lejos"))

        let sucesos = hub.registroMandos.entradas.map(\.suceso)
        #expect(sucesos.filter { $0 == .conectado }.count == 2)
        #expect(sucesos.contains(.pulsacion(.a, contada: true)))
        #expect(sucesos.contains(.pulsacion(.a, contada: false)))
        #expect(sucesos.contains(.desconectado(error: "lejos")))
        // Las sueltas no se apuntan.
        #expect(sucesos.filter { if case .pulsacion = $0 { true } else { false } }.count == 2)
        let nombre = "Zwift Click \(left.uuidString.suffix(4))"
        #expect(hub.registroMandos.entradas.contains { $0.mando == nombre })
    }

    @Test("El izquierdo del 6-dic: se calla a los 9,5 min; la segunda vez se reconecta antes")
    func vigilantePreventivo() throws {
        let left = UUID()
        memory.save([RememberedDevice(id: left, name: "Zwift Click", kind: .controller)])
        let hub = makeHub()
        hub.start()
        let l = try #require(provider.made[left])
        /// Batería cada 5 s durante `segundos` y luego nada.
        func habla(_ segundos: Double) {
            var t = 0.0
            while t < segundos {
                l.send(.battery(percent: 80))
                clock.advance(by: 5)
                t += 5
            }
        }
        l.comeUp()
        habla(570)
        #expect(l.disconnectCalls == 0)
        clock.advance(by: 14)  // primera vez: hace falta el silencio
        #expect(l.disconnectCalls == 1)
        l.send(.disconnected(error: nil))
        clock.advance(by: 1)
        l.comeUp()

        habla(530)  // la última batería fue a los 565 s: vida 565, se reconecta a los 535
        #expect(l.disconnectCalls == 1)
        habla(10)  // a 30 s de callarse, sin pulsar: se reconecta antes
        #expect(l.disconnectCalls == 2)
        let sucesos = hub.registroMandos.entradas.map(\.suceso)
        #expect(sucesos.contains { if case .reconexionPreventiva = $0 { true } else { false } })
    }

    @Test("Un mando que manda batería y se calla se reconecta en silencio y se mide lo que tarda")
    func vigilante() throws {
        let left = UUID()
        memory.save([RememberedDevice(id: left, name: "Zwift Click", kind: .controller)])
        let hub = makeHub()
        hub.start()
        let l = try #require(provider.made[left])
        l.comeUp()
        l.send(.battery(percent: 80))
        l.send(.battery(percent: 80))  // la manda cada ~5 s: con dos ya se sabe que es periódica

        clock.advance(by: 11)
        #expect(l.disconnectCalls == 0)
        clock.advance(by: 3)  // más de 12 s callado; el vigilante mira cada 2 s
        #expect(l.disconnectCalls == 1)
        // Sigue queriéndolo: al desconectarse, se reconecta solo.
        l.send(.disconnected(error: nil))
        clock.advance(by: 1)
        #expect(l.connectCalls == 2)
        clock.advance(by: 0.5)
        l.comeUp()

        let sucesos = hub.registroMandos.entradas.map(\.suceso)
        #expect(sucesos.contains { if case .reconexionSilenciosa = $0 { true } else { false } })
        let recuperado = sucesos.compactMap { if case .recuperado(let t) = $0 { t } else { nil } }
        #expect(recuperado == [1.5])
        // Al usuario no se le dice nada.
        #expect(hub.message == nil)
    }

    @Test("Un mando callado que no manda batería periódica (el derecho en reposo) no se toca")
    func vigilanteDerecho() throws {
        let right = UUID()
        memory.save([RememberedDevice(id: right, name: "Zwift Click", kind: .controller)])
        let hub = makeHub()
        hub.start()
        let r = try #require(provider.made[right])
        r.comeUp()
        r.send(.battery(percent: 75))  // una vez al conectar
        r.send(.buttons(.a))
        r.send(.buttons([]))
        clock.advance(by: 300)
        #expect(r.disconnectCalls == 0)
    }

    @Test("Pulsaciones de los dos Click sin contar los ecos")
    func botonesSinEcos() throws {
        let left = UUID()
        let right = UUID()
        memory.save([
            RememberedDevice(id: left, name: "Click", kind: .controller),
            RememberedDevice(id: right, name: "Click", kind: .controller),
        ])
        let hub = makeHub()
        var presses: [ZwiftButton] = []
        hub.onButtonPress = { presses.append($0) }
        hub.start()
        let l = try #require(provider.made[left])
        let r = try #require(provider.made[right])
        l.comeUp()
        r.comeUp()

        r.send(.buttons(.shiftUpRight))
        clock.advance(by: 0.05)
        r.send(.buttons([]))
        clock.advance(by: 0.1)
        l.send(.buttons(.shiftUpRight))  // eco del izquierdo 150 ms después
        clock.advance(by: 0.05)
        l.send(.buttons([]))
        clock.advance(by: 1)
        l.send(.buttons(.a))

        #expect(presses == [.shiftUpRight, .a])
    }
}
