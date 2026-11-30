import Foundation
import SommetKit

/// Rodillo FTMS (Kickr Core 2). La lógica de control es `FTMSController` (SommetKit).
@MainActor
final class BluetoothTrainer: BluetoothDevice, TrainerDevice {
    private var ftms = FTMSController()
    private var data = IndoorBikeData()

    func apply(_ target: TrainerTarget) {
        send(ftms.apply(target))
    }

    override func reset() {
        ftms.disconnected()
        data = IndoorBikeData()
    }

    override func didFind(_ characteristics: [String], in service: String) {
        super.didFind(characteristics, in: service)
        guard service == FTMSUUID.service else { return }
        for c in [FTMSUUID.indoorBikeData, FTMSUUID.machineStatus, FTMSUUID.controlPoint]
        where characteristics.contains(c) {
            provider.subscribe(id, c)
        }
        if !characteristics.contains(FTMSUUID.controlPoint) {
            log.error("«\(self.name, privacy: .public)» no tiene Control Point FTMS: no se podrá controlar")
        }
    }

    override func didSubscribe(_ characteristic: String) {
        // Las respuestas del Control Point llegan por «indicate»: hasta estar suscritos no se pide nada.
        guard characteristic == FTMSUUID.controlPoint else { return }
        emit(.ready)
        send(ftms.controlPointReady())
    }

    override func didReceive(_ bytes: [UInt8], from characteristic: String) {
        super.didReceive(bytes, from: characteristic)
        do {
            switch characteristic {
            case FTMSUUID.indoorBikeData:
                data = data.merging(try IndoorBikeData(parsing: bytes))
                emit(.trainerData(data))
            case FTMSUUID.controlPoint:
                let (commands, notice) = ftms.receive(try ControlPointResponse(parsing: bytes))
                send(commands)
                if let notice { emit(.control(notice)) }
            case FTMSUUID.machineStatus:
                if let notice = ftms.receive(try MachineStatus(parsing: bytes)) { emit(.control(notice)) }
            default:
                break
            }
        } catch {
            log.error(
                "Mensaje del rodillo no válido en \(characteristic, privacy: .public) [\(bytes.hexString, privacy: .public)]: \(String(describing: error), privacy: .public)"
            )
        }
    }

    private func send(_ commands: [FTMSCommand]) {
        for command in commands {
            provider.write(command.bytes, to: id, FTMSUUID.controlPoint)
        }
    }
}

/// Banda de pecho estándar (0x180D).
@MainActor
final class BluetoothHeartRate: BluetoothDevice, HeartRateDevice {
    override func didFind(_ characteristics: [String], in service: String) {
        super.didFind(characteristics, in: service)
        if service == HeartRateUUID.service, characteristics.contains(HeartRateUUID.measurement) {
            provider.subscribe(id, HeartRateUUID.measurement)
        }
    }

    override func didSubscribe(_ characteristic: String) {
        if characteristic == HeartRateUUID.measurement { emit(.ready) }
    }

    override func didReceive(_ bytes: [UInt8], from characteristic: String) {
        super.didReceive(bytes, from: characteristic)
        guard characteristic == HeartRateUUID.measurement else { return }
        do {
            emit(.heartRate(try HeartRateMeasurement(parsing: bytes)))
        } catch {
            log.error("Medida del pulsómetro no válida [\(bytes.hexString, privacy: .public)]")
        }
    }
}

/// Zwift Click V2: saludo «RideOn», botones (`0x23`) y batería (`0x19`).
@MainActor
final class BluetoothController: BluetoothDevice, ControllerDevice {
    private var handshakeDone = false

    override func reset() {
        handshakeDone = false
    }

    override func didFind(_ characteristics: [String], in service: String) {
        super.didFind(characteristics, in: service)
        guard service == ZwiftClickUUID.service else { return }
        for c in [ZwiftClickUUID.async, ZwiftClickUUID.syncTX] where characteristics.contains(c) {
            provider.subscribe(id, c)
        }
    }

    override func didSubscribe(_ characteristic: String) {
        // Con las respuestas ya escuchadas, saludamos.
        if characteristic == ZwiftClickUUID.syncTX {
            provider.write(ZwiftClickProtocol.rideOn, to: id, ZwiftClickUUID.syncRX)
        }
    }

    override func didReceive(_ bytes: [UInt8], from characteristic: String) {
        super.didReceive(bytes, from: characteristic)
        guard characteristic == ZwiftClickUUID.async || characteristic == ZwiftClickUUID.syncTX else { return }
        do {
            switch try ZwiftClickMessage(parsing: bytes) {
            case .rideOnAck:
                markReady()
            case .buttons(let pressed, _):
                markReady()
                emit(.buttons(pressed))
            case .battery(let percent):
                emit(.battery(percent: percent))
            case .other:
                break
            }
        } catch {
            log.error("Mensaje del mando no válido [\(bytes.hexString, privacy: .public)]")
        }
    }

    private func markReady() {
        guard !handshakeDone else { return }
        handshakeDone = true
        emit(.ready)
    }
}
