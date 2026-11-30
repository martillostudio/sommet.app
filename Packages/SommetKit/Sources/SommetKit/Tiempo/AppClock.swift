import Foundation

/// Una tarea programada que se puede cancelar.
@MainActor
public protocol ScheduledTask: AnyObject {
    func cancel()
}

/// Reloj inyectable (el `Clock` de CLAUDE.md; se llama así para no chocar con `Swift.Clock`).
/// Todo lo que dependa del tiempo (reconexiones, sesión, plan) lo recibe, y en los tests se usa
/// `ManualClock` para avanzar el tiempo sin esperar.
@MainActor
public protocol AppClock: AnyObject {
    /// Segundos desde un origen fijo; solo sirve para restar instantes.
    var now: Double { get }
    /// Fecha y hora de ahora (para los registros que lee una persona).
    var date: Date { get }
    /// Ejecuta `action` en el hilo principal dentro de `seconds` segundos.
    @discardableResult
    func schedule(after seconds: Double, _ action: @escaping @MainActor () -> Void) -> any ScheduledTask
}

/// El reloj de verdad.
@MainActor
public final class SystemClock: AppClock {
    public init() {}

    public var now: Double { ProcessInfo.processInfo.systemUptime }
    public var date: Date { Date() }

    @discardableResult
    public func schedule(after seconds: Double, _ action: @escaping @MainActor () -> Void) -> any ScheduledTask {
        let task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(seconds, 0)))
            guard !Task.isCancelled else { return }
            action()
        }
        return SystemTask(task)
    }

    private final class SystemTask: ScheduledTask {
        let task: Task<Void, Never>
        init(_ task: Task<Void, Never>) { self.task = task }
        func cancel() { task.cancel() }
    }
}

/// Reloj para tests y simulaciones: el tiempo solo avanza con `advance(by:)`.
@MainActor
public final class ManualClock: AppClock {
    public private(set) var now: Double
    private let origen: Date

    private var pending: [Pending] = []
    private var sequence = 0

    /// - Parameter fecha: la fecha que corresponde a `now == 0`.
    public init(now: Double = 0, fecha: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        self.now = now
        origen = fecha
    }

    public var date: Date { origen.addingTimeInterval(now) }

    @discardableResult
    public func schedule(after seconds: Double, _ action: @escaping @MainActor () -> Void) -> any ScheduledTask {
        sequence += 1
        let item = Pending(time: now + max(seconds, 0), order: sequence, action: action)
        pending.append(item)
        return item
    }

    /// Avanza el tiempo y dispara, en orden, todo lo que toque (también lo que se programe mientras).
    public func advance(by seconds: Double) {
        let end = now + seconds
        while let next = pending.filter({ !$0.cancelled && $0.time <= end })
            .min(by: { ($0.time, $0.order) < ($1.time, $1.order) })
        {
            pending.removeAll { $0 === next }
            now = next.time
            next.action()
        }
        pending.removeAll { $0.cancelled }
        now = end
    }

    private final class Pending: ScheduledTask {
        let time: Double
        let order: Int
        let action: @MainActor () -> Void
        var cancelled = false

        init(time: Double, order: Int, action: @escaping @MainActor () -> Void) {
            self.time = time
            self.order = order
            self.action = action
        }

        func cancel() { cancelled = true }
    }
}
