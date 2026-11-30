import Foundation
import SommetKit

/// Modo captura (`make captura`): conecta solo el rodillo, los Zwift Click y la banda de pecho, recorre una
/// secuencia corta de SIM y ERG y apunta en el log **cada mensaje en bruto**:
///
///     CAPTURA ← 2AD2 «KICKR CORE 7A53» [44 02 …]
///     CAPTURA → 2AD9 «KICKR CORE 7A53» [00]
///
/// Sirve para tener bytes reales con los que escribir tests (y para diagnosticar aparatos nuevos).
/// No es el gestor de dispositivos de la app: ese es `DeviceHub` (F2.3).
@MainActor
public final class BluetoothCapture {
    /// Pasos de la secuencia: (segundos desde que hay control, objetivo).
    public static let sequence: [(seconds: Double, target: TrainerTarget)] = [
        (30, .targetPower(watts: 120)),
        (60, .simulation(SimulationParameters(gradePercent: 3))),
        (90, .simulation(SimulationParameters(gradePercent: -2))),
        (120, .flat),
    ]

    private let central = BluetoothCentral(services: [FTMSUUID.service, ZwiftClickUUID.service, HeartRateUUID.service])
    private let log = Registro.logger(.bluetooth)
    private let now: @MainActor () -> Double

    private var kinds: [UUID: DeviceKind] = [:]
    private var trainer: UUID?
    private var controllers: Set<UUID> = []
    private var heartRate: UUID?
    private var ftms = FTMSController()
    private var buttons = ZwiftButtonAggregator<UUID>()
    private var sequenceTask: Task<Void, Never>?

    /// - Parameter now: reloj en segundos (inyectable para los tests de quien lo use).
    public init(now: @escaping @MainActor () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
        central.onEvent = { [weak self] event in self?.handle(event) }
    }

    public func start() {
        log.notice(
            "Captura: busco el rodillo, los Zwift Click y la banda. Pedalea y pulsa todos los botones de los dos mandos."
        )
        if central.power == .on { startScanning() }
    }

    // MARK: Eventos

    private func handle(_ event: BluetoothEvent) {
        switch event {
        case .power(let power):
            log.notice("Bluetooth: \(power.message, privacy: .public)")
            if power == .on { startScanning() }

        case .discovered(let ad):
            discovered(ad)

        case .connected(let id):
            log.notice("Conectado a «\(self.label(id), privacy: .public)»")

        case .failedToConnect(let id, let error):
            log.error("No se pudo conectar a «\(self.label(id), privacy: .public)»: \(error ?? "-", privacy: .public)")
            central.connect(id)

        case .disconnected(let id, let error):
            log.notice("Desconectado «\(self.label(id), privacy: .public)» \(error ?? "", privacy: .public); reconecto")
            if id == trainer {
                ftms.disconnected()
                sequenceTask?.cancel()
            }
            buttons.remove(source: id)
            central.connect(id)

        case .characteristics(let id, let service, let found):
            log.notice(
                "Servicio \(service, privacy: .public) de «\(self.label(id), privacy: .public)»: \(found.joined(separator: ", "), privacy: .public)"
            )
            for c in found where Self.subscribed.contains(c) {
                central.subscribe(id, characteristic: c)
            }

        case .subscribed(let id, let characteristic):
            subscribed(id, characteristic)

        case .subscriptionFailed(let id, let characteristic, let error):
            log.error(
                "No me pude suscribir a \(characteristic, privacy: .public) de «\(self.label(id), privacy: .public)»: \(error, privacy: .public)"
            )

        case .value(let id, let characteristic, let bytes):
            log.notice(
                "CAPTURA ← \(characteristic, privacy: .public) «\(self.label(id), privacy: .public)» [\(bytes.hexString, privacy: .public)]"
            )
            interpret(id, characteristic, bytes)

        case .writeFailed(let id, let characteristic, let error):
            log.error(
                "Error al escribir en \(characteristic, privacy: .public) de «\(self.label(id), privacy: .public)»: \(error, privacy: .public)"
            )
        }
    }

    private static let subscribed: Set<String> = [
        FTMSUUID.indoorBikeData, FTMSUUID.controlPoint, FTMSUUID.machineStatus,
        ZwiftClickUUID.async, ZwiftClickUUID.syncTX,
        HeartRateUUID.measurement,
    ]

    private func startScanning() {
        central.scan()
        // Lo que ya está conectado al sistema (por otra app o por macOS) no se anuncia: se pide aparte.
        for service in [ZwiftClickUUID.service, HeartRateUUID.service, FTMSUUID.service] {
            for ad in central.connectedToSystem(withService: service) {
                log.notice(
                    "Ya conectado al sistema: «\(ad.name ?? "?", privacy: .public)» (\(service, privacy: .public))")
                discovered(ad)
            }
        }
    }

    /// Todo lo que se ve al escanear, una vez por aparato (para diagnosticar lo que no se reconoce).
    private var seen: Set<UUID> = []

    private func discovered(_ ad: Advertisement) {
        let kind = DeviceKind(name: ad.name, advertisedServices: ad.services)
        if seen.insert(ad.id).inserted {
            log.notice(
                "Visto «\(ad.name ?? "sin nombre", privacy: .public)» [\(ad.id.uuidString.suffix(4), privacy: .public)] RSSI \(ad.rssi) servicios \(ad.services.joined(separator: ","), privacy: .public) → \(kind.displayName, privacy: .public)"
            )
        }
        guard kinds[ad.id] == nil else { return }
        switch kind {
        case .trainer where trainer == nil:
            trainer = ad.id
        case .controller:
            controllers.insert(ad.id)
        case .heartRate where heartRate == nil:
            heartRate = ad.id
        default:
            return
        }
        kinds[ad.id] = kind
        log.notice(
            "Encontrado \(kind.displayName, privacy: .public) «\(ad.name ?? "?", privacy: .public)» (RSSI \(ad.rssi)); conecto"
        )
        central.connect(ad.id)
    }

    private func subscribed(_ id: UUID, _ characteristic: String) {
        if id == trainer, characteristic == FTMSUUID.controlPoint {
            send(ftms.controlPointReady())
        }
        if controllers.contains(id), characteristic == ZwiftClickUUID.syncTX {
            write(ZwiftClickProtocol.rideOn, to: id, characteristic: ZwiftClickUUID.syncRX)
        }
    }

    // MARK: Interpretar (solo para que el log se entienda)

    private func interpret(_ id: UUID, _ characteristic: String, _ bytes: [UInt8]) {
        do {
            switch characteristic {
            case FTMSUUID.indoorBikeData:
                let d = try IndoorBikeData(parsing: bytes)
                log.info("  → \(d.powerWatts ?? -1) W · \(d.cadenceRpm ?? -1) rpm · \(d.speedKmh ?? -1) km/h")

            case FTMSUUID.controlPoint:
                let response = try ControlPointResponse(parsing: bytes)
                let (commands, notice) = ftms.receive(response)
                log.notice(
                    "  → \(FTMSCommand.name(ofOpcode: response.requestOpcode), privacy: .public): \(response.result.description, privacy: .public)"
                )
                if let notice { log.notice("  → \(notice.message, privacy: .public)") }
                send(commands)
                if notice == .controlGranted, sequenceTask == nil { runSequence() }

            case FTMSUUID.machineStatus:
                let status = try MachineStatus(parsing: bytes)
                log.notice("  → estado: \(status.description, privacy: .public)")
                if let notice = ftms.receive(status) { log.notice("  → \(notice.message, privacy: .public)") }

            case HeartRateUUID.measurement:
                let m = try HeartRateMeasurement(parsing: bytes)
                let rr = m.rrIntervals.map { String(format: "%.3f", $0) }.joined(separator: ", ")
                log.notice(
                    "  → \(m.reading.map { "\($0) ppm" } ?? "sin lectura", privacy: .public) · contacto \(String(describing: m.skinContact), privacy: .public) · RR [\(rr, privacy: .public)]"
                )

            case ZwiftClickUUID.async, ZwiftClickUUID.syncTX:
                switch try ZwiftClickMessage(parsing: bytes) {
                case .buttons(let pressed, _):
                    let counted = buttons.update(source: id, pressed: pressed, at: now())
                    if !counted.isEmpty {
                        log.notice("  → botón \(counted.names.joined(separator: " + "), privacy: .public)")
                    } else if !pressed.isEmpty {
                        log.notice("  → eco o mantenido: \(pressed.names.joined(separator: " + "), privacy: .public)")
                    }
                case .battery(let percent):
                    log.notice("  → batería \(percent) %")
                case .rideOnAck(let extra):
                    log.notice("  → RideOn aceptado (extra [\(extra.hexString, privacy: .public)])")
                case .other(let opcode, _):
                    log.notice(
                        "  → opcode 0x\(String(opcode, radix: 16, uppercase: true), privacy: .public) sin interpretar")
                }

            default:
                break
            }
        } catch {
            log.error("  → no se pudo interpretar: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Escribir

    private func send(_ commands: [FTMSCommand]) {
        guard let trainer else { return }
        for command in commands {
            write(command.bytes, to: trainer, characteristic: FTMSUUID.controlPoint)
        }
    }

    private func write(_ bytes: [UInt8], to id: UUID, characteristic: String) {
        let ok = central.write(bytes, to: id, characteristic: characteristic)
        log.notice(
            "CAPTURA → \(characteristic, privacy: .public) «\(self.label(id), privacy: .public)» [\(bytes.hexString, privacy: .public)]\(ok ? "" : " (no enviado)", privacy: .public)"
        )
    }

    private func runSequence() {
        sequenceTask = Task { [weak self] in
            var elapsed = 0.0
            for step in Self.sequence {
                try? await Task.sleep(for: .seconds(step.seconds - elapsed))
                guard !Task.isCancelled, let self else { return }
                elapsed = step.seconds
                self.log.notice("Secuencia: \(step.target.description, privacy: .public)")
                self.send(self.ftms.apply(step.target))
            }
            self?.log.notice("Secuencia terminada. Sigue pulsando botones si quieres; cierra la app para acabar.")
        }
    }

    private func label(_ id: UUID) -> String {
        let name = central.name(of: id) ?? "?"
        return controllers.contains(id) ? "\(name) \(id.uuidString.prefix(4))" : name
    }
}
