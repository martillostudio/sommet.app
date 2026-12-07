import Foundation
import Observation

/// Estado de un dispositivo tal como se le enseña al usuario.
public enum DeviceStatus: Hashable, Sendable {
    /// Esperando a que aparezca (apagado, lejos o entre reintentos).
    case searching
    /// Enlazado, preparándose.
    case connecting
    case connected
    /// Rodillo conectado pero sin control (otra app lo tiene).
    case noControl
    /// Desconectado a propósito: no se reconecta solo.
    case disconnected

    public var displayName: String {
        switch self {
        case .searching: "Buscando"
        case .connecting: "Conectando"
        case .connected: "Conectado"
        case .noControl: "Sin control"
        case .disconnected: "Desconectado"
        }
    }
}

/// Un dispositivo emparejado y su estado.
public struct DeviceEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let kind: DeviceKind
    public var status: DeviceStatus
    public var batteryPercent: Int?
}

/// Gestiona todos los dispositivos: emparejar, recordar, conectar al abrir, reconectar con
/// espera creciente, estado y batería, datos en vivo y pulsaciones de los mandos sin ecos.
///
/// No sabe nada de CoreBluetooth: trabaja con `Device` (real o simulado) y un reloj inyectable.
@MainActor
@Observable
public final class DeviceHub {
    // MARK: Estado visible

    public private(set) var devices: [DeviceEntry] = []
    /// Encontrados al escanear que aún no están emparejados.
    public private(set) var discovered: [DiscoveredDevice] = []
    public private(set) var isScanning = false
    public private(set) var bikeData = IndoorBikeData()
    public private(set) var heartRateBpm: Int?
    /// Último objetivo pedido al rodillo; se vuelve a mandar cuando el rodillo vuelve.
    public private(set) var trainerTarget: TrainerTarget?
    /// Aviso para el usuario (qué pasa y qué hacer). `nil` si no hay nada que decir.
    public private(set) var message: String?
    /// Lo que han hecho los mandos (F2.4): pulsaciones, ecos, conexiones y reconexiones silenciosas.
    public private(set) var registroMandos = RegistroMandos()

    /// El rodillo está (true) o deja de estar (false) listo y con control: la sesión se pausa o reanuda.
    @ObservationIgnored public var onTrainerAvailabilityChanged: (@MainActor (Bool) -> Void)?
    /// Una pulsación nueva (ya sin ecos del otro mando).
    @ObservationIgnored public var onButtonPress: (@MainActor (ZwiftButton) -> Void)?
    /// Cada mensaje del rodillo (para la sesión en curso).
    @ObservationIgnored public var onDatosRodillo: (@MainActor (IndoorBikeData) -> Void)?
    /// Cada lectura de pulso (de la banda o, si no hay banda, del rodillo); `nil` = sin lectura.
    @ObservationIgnored public var onPulso: (@MainActor (Int?) -> Void)?

    public var trainerAvailable: Bool {
        devices.contains { $0.kind == .trainer && $0.status == .connected }
    }

    // MARK: Interno

    @ObservationIgnored private let provider: any DeviceProvider
    @ObservationIgnored private let memory: any DeviceMemory
    @ObservationIgnored private let clock: any AppClock
    @ObservationIgnored private let backoff: ReconnectionBackoff
    @ObservationIgnored private let log = Registro.logger(.dispositivos)

    @ObservationIgnored private var live: [UUID: any Device] = [:]
    /// Los que el usuario quiere conectados (se reconectan solos).
    @ObservationIgnored private var wanted: Set<UUID> = []
    @ObservationIgnored private var attempts: [UUID: Int] = [:]
    @ObservationIgnored private var retries: [UUID: any ScheduledTask] = [:]
    @ObservationIgnored private var buttons = ZwiftButtonAggregator<UUID>()
    @ObservationIgnored private var wasTrainerAvailable = false
    @ObservationIgnored private var vigilante: VigilanteMandos
    @ObservationIgnored private var vigilancia: (any ScheduledTask)?
    /// Botones que cada mando tenía pulsados (para apuntar solo las pulsaciones nuevas).
    @ObservationIgnored private var pulsadosPorMando: [UUID: ZwiftButton] = [:]
    /// Instante en que empezó la reconexión silenciosa de cada mando.
    @ObservationIgnored private var reconexionesEnCurso: [UUID: Double] = [:]

    /// Cada cuánto mira el vigilante si algún mando se ha quedado callado.
    public static let intervaloVigilancia: Double = 2

    public init(
        provider: any DeviceProvider,
        memory: any DeviceMemory,
        clock: any AppClock,
        backoff: ReconnectionBackoff = ReconnectionBackoff(),
        silencioMaximoMandos: Double = 12
    ) {
        self.provider = provider
        self.memory = memory
        self.clock = clock
        self.backoff = backoff
        vigilante = VigilanteMandos(silencioMaximo: silencioMaximoMandos)
        provider.onDiscovered = { [weak self] found in self?.handleDiscovered(found) }
    }

    // MARK: Acciones

    /// Conecta los dispositivos recordados. Se llama al abrir la app.
    public func start() {
        for remembered in memory.load() where !live.keys.contains(remembered.id) {
            add(remembered)
        }
        if vigilancia == nil { programarVigilancia() }
    }

    public func borrarRegistroMandos() {
        registroMandos.borrar()
    }

    public func startScan() {
        discovered = []
        isScanning = true
        provider.startScan()
    }

    public func stopScan() {
        isScanning = false
        provider.stopScan()
    }

    /// Empareja: lo recuerda y lo conecta. Solo hay un rodillo y una banda; los mandos se suman.
    public func pair(_ found: DiscoveredDevice) {
        guard found.kind != .other, !live.keys.contains(found.id) else { return }
        if found.kind == .trainer || found.kind == .heartRate {
            for old in devices where old.kind == found.kind {
                forget(old.id)
            }
        }
        let remembered = RememberedDevice(id: found.id, name: found.name, kind: found.kind)
        memory.save(memory.load().filter { $0.id != found.id } + [remembered])
        discovered.removeAll { $0.id == found.id }
        add(remembered)
    }

    /// Desconecta todo sin olvidarlo (p. ej. al pasar a modo demo). Nada se reconecta solo.
    public func stop() {
        vigilancia?.cancel()
        vigilancia = nil
        if isScanning { stopScan() }
        for id in Array(live.keys) {
            disconnect(id)
        }
    }

    /// Desconecta a petición del usuario: no se reconecta solo hasta `reconnect(_:)`.
    public func disconnect(_ id: UUID) {
        wanted.remove(id)
        cancelRetry(id)
        live[id]?.disconnect()
        update(id) { $0.status = .disconnected }
    }

    public func reconnect(_ id: UUID) {
        guard let device = live[id] else { return }
        wanted.insert(id)
        attempts[id] = 0
        cancelRetry(id)
        update(id) { $0.status = .searching }
        device.connect()
    }

    /// Olvida un dispositivo: lo desconecta y deja de recordarlo.
    public func forget(_ id: UUID) {
        wanted.remove(id)
        cancelRetry(id)
        if let device = live[id] {
            device.onEvent = nil
            device.disconnect()
        }
        live[id] = nil
        attempts[id] = nil
        buttons.remove(source: id)
        vigilante.olvidar(id)
        pulsadosPorMando[id] = nil
        reconexionesEnCurso[id] = nil
        devices.removeAll { $0.id == id }
        memory.save(memory.load().filter { $0.id != id })
        refreshTrainerAvailability()
    }

    /// Manda un objetivo al rodillo y lo recuerda para cuando vuelva tras una desconexión.
    public func apply(_ target: TrainerTarget) {
        trainerTarget = target
        if let trainer = connectedTrainer() {
            trainer.apply(target)
        }
    }

    // MARK: Eventos

    private func add(_ remembered: RememberedDevice) {
        guard let device = provider.device(id: remembered.id, name: remembered.name, kind: remembered.kind) else {
            return
        }
        live[remembered.id] = device
        wanted.insert(remembered.id)
        attempts[remembered.id] = 0
        devices.append(
            DeviceEntry(id: remembered.id, name: remembered.name, kind: remembered.kind, status: .searching))
        let id = remembered.id
        device.onEvent = { [weak self] event in self?.handle(event, from: id) }
        log.notice(
            "Conectando «\(remembered.name, privacy: .public)» (\(remembered.kind.displayName, privacy: .public))")
        device.connect()
    }

    private func handleDiscovered(_ found: DiscoveredDevice) {
        guard isScanning, found.kind != .other, !live.keys.contains(found.id),
            !discovered.contains(where: { $0.id == found.id })
        else { return }
        discovered.append(found)
    }

    private func handle(_ event: DeviceEvent, from id: UUID) {
        guard let entry = devices.first(where: { $0.id == id }) else { return }
        switch event {
        case .linked:
            update(id) { $0.status = .connecting }

        case .ready:
            attempts[id] = 0
            update(id) { $0.status = .connected }
            log.notice("«\(entry.name, privacy: .public)» listo")
            if entry.kind == .controller {
                apuntar(.conectado, entry)
                vigilante.conectado(id, en: clock.now)
                if let inicio = reconexionesEnCurso.removeValue(forKey: id) {
                    apuntar(.recuperado(tras: clock.now - inicio), entry)
                }
            }
            if entry.kind == .trainer, let trainerTarget, let trainer = live[id] as? any TrainerDevice {
                trainer.apply(trainerTarget)
            }

        case .disconnected(let error):
            log.notice("«\(entry.name, privacy: .public)» desconectado: \(error ?? "sin error", privacy: .public)")
            buttons.remove(source: id)
            pulsadosPorMando[id] = nil
            if entry.kind == .controller {
                apuntar(.desconectado(error: error), entry)
                vigilante.desconectado(id)
            }
            if entry.kind == .trainer { bikeData = IndoorBikeData() }
            if entry.kind == .heartRate { heartRateBpm = nil }
            if wanted.contains(id) {
                update(id) { $0.status = .searching }
                scheduleRetry(id)
            } else {
                update(id) { $0.status = .disconnected }
            }

        case .battery(let percent):
            if entry.kind == .controller {
                vigilante.bateria(id, en: clock.now)
                if entry.batteryPercent != percent { apuntar(.bateria(percent), entry) }
            }
            update(id) { $0.batteryPercent = percent }

        case .trainerData(let data):
            bikeData = data
            onDatosRodillo?(data)
            if !hasConnectedHeartRateStrap, let bpm = data.heartRateBpm, bpm > 0 {
                heartRateBpm = bpm
                onPulso?(bpm)
            }

        case .control(let notice):
            handleControl(notice, id: id)

        case .heartRate(let measurement):
            heartRateBpm = measurement.reading
            onPulso?(measurement.reading)

        case .buttons(let pressed):
            vigilante.pulsacion(id, en: clock.now)
            let counted = buttons.update(source: id, pressed: pressed, at: clock.now)
            let nuevos = pressed.subtracting(pulsadosPorMando[id] ?? [])
            pulsadosPorMando[id] = pressed
            for bit in 0..<32 {
                let boton = ZwiftButton(rawValue: 1 << bit)
                if nuevos.contains(boton) { apuntar(.pulsacion(boton, contada: counted.contains(boton)), entry) }
            }
            if !counted.isEmpty {
                onButtonPress?(counted)
            }
        }
        refreshTrainerAvailability()
    }

    private func handleControl(_ notice: FTMSController.Notice, id: UUID) {
        switch notice {
        case .controlGranted:
            message = nil
            update(id) { if $0.status == .noControl { $0.status = .connected } }
        case .anotherAppHasControl, .controlLost:
            message = notice.message
            update(id) { $0.status = .noControl }
            log.notice("\(notice.message, privacy: .public)")
        case .commandRejected:
            log.notice("\(notice.message, privacy: .public)")
        }
    }

    // MARK: Mandos

    private func apuntar(_ suceso: RegistroMandos.Suceso, _ entry: DeviceEntry) {
        let nombre = "\(entry.name) \(entry.id.uuidString.suffix(4))"
        registroMandos.apuntar(suceso, mando: nombre, fecha: clock.date, instante: clock.now)
    }

    /// Mira cada pocos segundos si algún mando que manda batería se ha quedado callado
    /// (el Click izquierdo puede bloquearse para apps que no son Zwift) y lo reconecta sin avisar.
    private func programarVigilancia() {
        vigilancia = clock.schedule(after: Self.intervaloVigilancia) { [weak self] in
            guard let self else { return }
            self.vigilar()
            self.programarVigilancia()
        }
    }

    private func vigilar() {
        let conectados = Set(devices.filter { $0.kind == .controller && $0.status == .connected }.map(\.id))
        for r in vigilante.revisar(en: clock.now, conectados: conectados) {
            guard let entry = devices.first(where: { $0.id == r.id }), let device = live[r.id] else { continue }
            switch r.motivo {
            case .silencio(let silencio):
                log.notice("«\(entry.name, privacy: .public)» lleva \(Int(silencio)) s sin noticias: lo reconecto")
                apuntar(.reconexionSilenciosa(silencio: silencio), entry)
            case .preventiva(let tras):
                log.notice(
                    "«\(entry.name, privacy: .public)» lleva \(Int(tras)) s conectado y suele callarse pronto: lo reconecto antes"
                )
                apuntar(.reconexionPreventiva(tras: tras), entry)
            }
            reconexionesEnCurso[r.id] = clock.now
            // Sigue en `wanted`: al llegar la desconexión, se reconecta solo con la espera de siempre.
            device.disconnect()
        }
    }

    private func scheduleRetry(_ id: UUID) {
        cancelRetry(id)
        let attempt = attempts[id, default: 0]
        attempts[id] = attempt + 1
        let wait = backoff.delay(forAttempt: attempt)
        retries[id] = clock.schedule(after: wait) { [weak self] in
            guard let self, self.wanted.contains(id), let device = self.live[id] else { return }
            self.retries[id] = nil
            device.connect()
        }
    }

    private func cancelRetry(_ id: UUID) {
        retries[id]?.cancel()
        retries[id] = nil
    }

    private func update(_ id: UUID, _ change: (inout DeviceEntry) -> Void) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        var entry = devices[i]
        change(&entry)
        if entry != devices[i] { devices[i] = entry }
    }

    private var hasConnectedHeartRateStrap: Bool {
        devices.contains { $0.kind == .heartRate && $0.status == .connected }
    }

    /// El rodillo listo, con o sin control: si no lo tiene, al mandarle algo lo vuelve a pedir
    /// (así se recupera cuando el usuario cierra la otra app).
    private func connectedTrainer() -> (any TrainerDevice)? {
        let ready: Set<DeviceStatus> = [.connected, .noControl]
        guard let entry = devices.first(where: { $0.kind == .trainer && ready.contains($0.status) }) else {
            return nil
        }
        return live[entry.id] as? any TrainerDevice
    }

    private func refreshTrainerAvailability() {
        let available = trainerAvailable
        guard available != wasTrainerAvailable else { return }
        wasTrainerAvailable = available
        onTrainerAvailabilityChanged?(available)
    }
}
