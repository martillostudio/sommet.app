import Foundation
import SommetKit

/// El ciclista simulado que comparten el rodillo y la banda simulados.
@MainActor
public final class SimRider {
    public private(set) var state: DemoRider
    public var target: TrainerTarget?
    private let clock: any AppClock
    private var lastStep: Double?

    init(clock: any AppClock, ftp: Double, maxHeartRate: Double) {
        self.clock = clock
        var rider = DemoRider(ftp: ftp)
        rider.maxHeartRate = maxHeartRate
        state = rider
    }

    /// Avanza hasta ahora (en pasos de 0,5 s como mucho).
    func advance() {
        let now = clock.now
        var dt = lastStep.map { min(now - $0, 60) } ?? 0
        lastStep = now
        while dt > 0 {
            state.step(target: target, dt: min(dt, 0.5))
            dt -= 0.5
        }
    }
}

/// Base de los dispositivos simulados: se «enlaza» en 0,2 s, está listo en 0,5 s y emite datos
/// periódicamente. `simulateDropout(seconds:)` imita apagar el aparato un rato.
@MainActor
public class SimDevice: Device {
    public let id: UUID
    public let name: String
    public let kind: DeviceKind
    public var onEvent: (@MainActor (DeviceEvent) -> Void)?

    let clock: any AppClock
    /// `nil` si va enchufado (el rodillo).
    let battery: Int?
    private(set) var isReady = false
    private var wantsConnection = false
    private var unavailableUntil: Double = -.infinity
    private var tasks: [any ScheduledTask] = []

    init(id: UUID, name: String, kind: DeviceKind, battery: Int?, clock: any AppClock) {
        self.id = id
        self.name = name
        self.kind = kind
        self.battery = battery
        self.clock = clock
    }

    public func connect() {
        guard !wantsConnection else { return }
        wantsConnection = true
        // Como CoreBluetooth: si el aparato no está, la conexión queda pendiente hasta que vuelva.
        let wait = max(unavailableUntil - clock.now, 0)
        later(wait + 0.2) { $0.emit(.linked) }
        later(wait + 0.5) { device in
            device.isReady = true
            device.emit(.ready)
            if let battery = device.battery { device.emit(.battery(percent: battery)) }
            device.didBecomeReady()
        }
    }

    public func disconnect() {
        guard wantsConnection else { return }
        stop()
        emit(.disconnected(error: nil))
    }

    /// Imita que el aparato se apaga `seconds` segundos.
    public func simulateDropout(seconds: Double) {
        unavailableUntil = clock.now + seconds
        guard wantsConnection else { return }
        stop()
        emit(.disconnected(error: "Simulado: el dispositivo se ha apagado"))
    }

    /// Para las subclases: empezar a emitir datos.
    func didBecomeReady() {}

    func emit(_ event: DeviceEvent) {
        onEvent?(event)
    }

    /// Ejecuta `action` dentro de `seconds` mientras siga conectado.
    func later(_ seconds: Double, _ action: @escaping @MainActor (SimDevice) -> Void) {
        tasks.append(
            clock.schedule(after: seconds) { [weak self] in
                guard let self, self.wantsConnection else { return }
                action(self)
            })
    }

    /// Repite `action` cada `interval` segundos mientras siga conectado.
    func every(_ interval: Double, _ action: @escaping @MainActor (SimDevice) -> Void) {
        later(interval) { device in
            action(device)
            device.every(interval, action)
        }
    }

    private func stop() {
        wantsConnection = false
        isReady = false
        tasks.forEach { $0.cancel() }
        tasks = []
    }
}

/// Rodillo simulado: potencia que sigue el ERG con ruido, cadencia 85–95, SIM con física.
@MainActor
public final class SimTrainer: SimDevice, TrainerDevice {
    let rider: SimRider

    init(rider: SimRider, clock: any AppClock) {
        self.rider = rider
        super.init(
            id: SimDeviceProvider.trainerID, name: "Rodillo simulado", kind: .trainer, battery: nil, clock: clock)
    }

    public var target: TrainerTarget? { rider.target }

    public func apply(_ target: TrainerTarget) {
        rider.advance()
        rider.target = target
    }

    override func didBecomeReady() {
        emit(.control(.controlGranted))
        // 4 veces por segundo, como el Kickr.
        every(0.25) { device in
            guard let trainer = device as? SimTrainer else { return }
            trainer.rider.advance()
            trainer.emit(.trainerData(trainer.rider.state.bikeData))
        }
    }
}

/// Banda de pecho simulada: el pulso del ciclista simulado, una vez por segundo.
@MainActor
public final class SimHeartRate: SimDevice, HeartRateDevice {
    let rider: SimRider

    init(rider: SimRider, clock: any AppClock) {
        self.rider = rider
        super.init(
            id: SimDeviceProvider.heartRateID, name: "Banda simulada", kind: .heartRate, battery: 90, clock: clock)
    }

    override func didBecomeReady() {
        every(1) { device in
            guard let strap = device as? SimHeartRate else { return }
            strap.rider.advance()
            let bpm = strap.rider.state.heartRateBpm
            strap.emit(
                .heartRate(
                    HeartRateMeasurement(bpm: bpm, skinContact: true, rrIntervals: bpm > 0 ? [60 / Double(bpm)] : [])
                ))
        }
    }
}

/// Mando simulado. Las pulsaciones llegan desde el teclado (`SimKeyMap`).
/// Como los reales, el izquierdo manda la batería cada ~5 s y el derecho calla en reposo.
@MainActor
public final class SimController: SimDevice, ControllerDevice {
    let periodicBattery: Bool
    /// Bloqueado: sigue «conectado» pero no manda nada (lo que le pasa al izquierdo real
    /// con apps que no son Zwift). Se arregla al reconectarlo.
    public private(set) var isBlocked = false

    init(id: UUID, name: String, battery: Int, periodicBattery: Bool, clock: any AppClock) {
        self.periodicBattery = periodicBattery
        super.init(id: id, name: name, kind: .controller, battery: battery, clock: clock)
    }

    /// Pulsa y suelta (100 ms) un botón.
    public func press(_ button: ZwiftButton) {
        guard isReady, !isBlocked else { return }
        emit(.buttons(button))
        later(0.1) { $0.emit(.buttons([])) }
    }

    /// Imita el bloqueo del Click izquierdo.
    public func simulateBlock() {
        isBlocked = true
    }

    override func didBecomeReady() {
        isBlocked = false
        guard periodicBattery else { return }
        every(5) { device in
            guard let c = device as? SimController, !c.isBlocked, let battery = c.battery else { return }
            c.emit(.battery(percent: battery))
        }
    }
}

/// Dispositivos simulados para el modo demo (`make demo`).
@MainActor
public final class SimDeviceProvider: DeviceProvider {
    static let trainerID = UUID(uuidString: "5E300000-0000-0000-0000-000000000001") ?? UUID()
    static let heartRateID = UUID(uuidString: "5E300000-0000-0000-0000-000000000002") ?? UUID()
    static let leftID = UUID(uuidString: "5E300000-0000-0000-0000-000000000003") ?? UUID()
    static let rightID = UUID(uuidString: "5E300000-0000-0000-0000-000000000004") ?? UUID()

    public var onDiscovered: (@MainActor (DiscoveredDevice) -> Void)?

    public let trainer: SimTrainer
    public let heartRate: SimHeartRate
    public let left: SimController
    public let right: SimController

    private let clock: any AppClock
    private var scanTasks: [any ScheduledTask] = []

    public init(clock: any AppClock, ftp: Double, maxHeartRate: Double) {
        self.clock = clock
        let rider = SimRider(clock: clock, ftp: ftp, maxHeartRate: maxHeartRate)
        trainer = SimTrainer(rider: rider, clock: clock)
        heartRate = SimHeartRate(rider: rider, clock: clock)
        left = SimController(
            id: Self.leftID, name: "Click izquierdo simulado", battery: 80, periodicBattery: true, clock: clock)
        right = SimController(
            id: Self.rightID, name: "Click derecho simulado", battery: 75, periodicBattery: false, clock: clock)
    }

    private var all: [SimDevice] { [trainer, heartRate, left, right] }

    /// Los cuatro, para arrancar el modo demo ya emparejado.
    public var allRemembered: [RememberedDevice] {
        all.map { RememberedDevice(id: $0.id, name: $0.name, kind: $0.kind) }
    }

    public func startScan() {
        stopScan()
        for (i, device) in all.enumerated() {
            scanTasks.append(
                clock.schedule(after: 0.3 * Double(i + 1)) { [weak self] in
                    self?.onDiscovered?(
                        DiscoveredDevice(id: device.id, name: device.name, kind: device.kind, rssi: -40 - 5 * i))
                })
        }
    }

    public func stopScan() {
        scanTasks.forEach { $0.cancel() }
        scanTasks = []
    }

    public func device(id: UUID, name: String, kind: DeviceKind) -> (any Device)? {
        all.first { $0.id == id }
    }

    /// Una pulsación desde el teclado. Como en los Click reales, el izquierdo reenvía lo del
    /// derecho unos 80 ms después (el gestor debe ignorar ese eco).
    public func press(_ button: ZwiftButton) {
        if SimKeyMap.isLeft(button) {
            left.press(button)
        } else {
            right.press(button)
            clock.schedule(after: 0.08) { [weak self] in self?.left.press(button) }
        }
    }
}

/// Teclas del modo demo → botones de los Click.
public enum SimKeyMap {
    /// `key` es el carácter pulsado; las flechas llegan como «↑ ↓ ← →».
    public static func button(for key: String) -> ZwiftButton? {
        switch key.lowercased() {
        case "+", "=": .shiftUpRight
        case "-": .shiftDownLeft
        case "a": .a
        case "b": .b
        case "y": .y
        case "z": .z
        case "↑": .up
        case "↓": .down
        case "←": .left
        case "→": .right
        default: nil
        }
    }

    /// Botones que están en el Click izquierdo.
    public static func isLeft(_ button: ZwiftButton) -> Bool {
        button.isLeftSide
    }
}
