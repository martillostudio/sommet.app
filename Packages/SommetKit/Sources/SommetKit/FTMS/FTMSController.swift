/// Decide qué comandos mandar al Control Point del rodillo (FTMS) y cuándo.
///
/// Reglas (las del laboratorio `taylor-zwift`, probadas con el Kickr Core 2):
/// - Antes de cualquier comando hay que pedir el control (`0x00`). Si otra app lo tiene, se rechaza.
/// - El rodillo recuerda el último modo mientras está encendido (p. ej. un ERG de otra app).
///   Al conectar lo ponemos en llano; si es una reconexión, recuperamos el último objetivo.
/// - No mandamos un objetivo que daría los mismos bytes que el actual.
///
/// No toca Bluetooth: devuelve los comandos y la capa de Bluetooth los escribe.
public struct FTMSController: Sendable {
    public enum State: Equatable, Sendable {
        case noControl
        case requestingControl
        case inControl
        /// El rodillo ha rechazado darnos el control (otra app lo tiene).
        case rejected
    }

    /// Algo que conviene contar al usuario o al log.
    public enum Notice: Equatable, Sendable {
        case controlGranted
        case anotherAppHasControl
        case controlLost
        case commandRejected(opcode: UInt8, result: ControlPointResponse.Result)

        /// Texto para el usuario: qué pasa y qué hacer.
        public var message: String {
            switch self {
            case .controlGranted:
                "Rodillo listo."
            case .anotherAppHasControl:
                "Cierra Zwift o MyWhoosh: el rodillo ya tiene otra app al mando."
            case .controlLost:
                "El rodillo ha dejado de obedecer: ¿se ha abierto otra app? Ciérrala y SOMMET lo recuperará."
            case .commandRejected(let opcode, let result):
                "El rodillo no ha aceptado «\(FTMSCommand.name(ofOpcode: opcode))»: \(result.description)."
            }
        }
    }

    public private(set) var state: State = .noControl
    /// Lo que queremos que haga el rodillo. Se conserva al desconectar para recuperarlo.
    public private(set) var target: TrainerTarget?
    /// Comando que espera a que nos concedan el control.
    private var pending: FTMSCommand?

    public init() {}

    /// El Control Point está listo para recibir (conexión o reconexión).
    public mutating func controlPointReady() -> [FTMSCommand] {
        let next = target ?? .flat
        target = next
        pending = next.command
        state = .requestingControl
        return [.requestControl]
    }

    /// Pide un objetivo nuevo (ERG o SIM).
    public mutating func apply(_ newTarget: TrainerTarget) -> [FTMSCommand] {
        let previous = target
        target = newTarget
        switch state {
        case .inControl:
            return newTarget.isSameOnTheWire(as: previous) ? [] : [newTarget.command]
        case .requestingControl:
            pending = newTarget.command
            return []
        case .noControl, .rejected:
            pending = newTarget.command
            state = .requestingControl
            return [.requestControl]
        }
    }

    /// Respuesta del rodillo a un comando.
    public mutating func receive(_ response: ControlPointResponse) -> (commands: [FTMSCommand], notice: Notice?) {
        if response.requestOpcode == FTMSCommand.requestControl.opcode {
            if response.result == .success {
                state = .inControl
                let next = pending
                pending = nil
                return (next.map { [$0] } ?? [], .controlGranted)
            }
            state = .rejected
            pending = nil
            return ([], .anotherAppHasControl)
        }
        switch response.result {
        case .success:
            return ([], nil)
        case .controlNotPermitted:
            state = .noControl
            return ([], .controlLost)
        default:
            return ([], .commandRejected(opcode: response.requestOpcode, result: response.result))
        }
    }

    /// Aviso del rodillo (Machine Status).
    public mutating func receive(_ status: MachineStatus) -> Notice? {
        guard status == .controlPermissionLost else { return nil }
        state = .noControl
        return .controlLost
    }

    /// Se ha perdido la conexión. El objetivo se conserva para recuperarlo al volver.
    public mutating func disconnected() {
        state = .noControl
        pending = nil
    }

    /// El usuario ha desconectado el rodillo a propósito: la próxima vez empezamos en llano.
    public mutating func forgetTarget() {
        target = nil
    }
}
