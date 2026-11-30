/// Dónde estás dentro de un entreno hecho de tramos: tramo actual, lo que le queda y el siguiente.
public struct PosicionEnTramos: Equatable, Sendable {
    /// Tramo actual; `nil` si ya se ha terminado.
    public let indice: Int?
    /// Segundos que le quedan al tramo actual.
    public let quedaEnTramo: Double
    public let total: Double
    public let transcurrido: Double
    private let cuantos: Int

    public init(tramos: [Tramo], transcurrido: Double) {
        self.transcurrido = max(transcurrido, 0)
        cuantos = tramos.count
        total = tramos.reduce(0) { $0 + max($1.longitud, 0) }
        var fin = 0.0
        for (i, tramo) in tramos.enumerated() {
            fin += max(tramo.longitud, 0)
            if self.transcurrido < fin {
                indice = i
                quedaEnTramo = fin - self.transcurrido
                return
            }
        }
        indice = nil
        quedaEnTramo = 0
    }

    public var terminado: Bool { indice == nil }

    /// Siguiente tramo, si lo hay.
    public var siguiente: Int? {
        guard let indice, indice + 1 < cuantos else { return nil }
        return indice + 1
    }

    /// Segundos que quedan de entreno.
    public var queda: Double { max(total - transcurrido, 0) }
}
