/// Cuánto esperar antes de cada intento de reconexión: 1, 2, 4, 8… hasta `maximum` segundos.
public struct ReconnectionBackoff: Equatable, Sendable {
    public var initial: Double
    public var maximum: Double

    public init(initial: Double = 1, maximum: Double = 10) {
        self.initial = initial
        self.maximum = maximum
    }

    /// Espera antes del intento número `attempt` (empezando en 0).
    public func delay(forAttempt attempt: Int) -> Double {
        let exponent = min(max(attempt, 0), 30)
        return min(initial * Double(1 << exponent), maximum)
    }
}
