import Foundation

/// Cómo se le hace notar al rodillo la marcha virtual (mini-spike F3.3a: se elige rodando).
public enum EstrategiaMarchas: String, CaseIterable, Codable, Sendable {
    /// SIM con la pendiente corregida para que, a la velocidad real del rodillo, se pida la potencia
    /// que pediría la marcha virtual.
    case pendienteEquivalente
    /// ERG con la potencia que pide la velocidad virtual (cadencia × marcha) en esa pendiente.
    case vatiosVirtuales

    public var nombre: String {
        switch self {
        case .pendienteEquivalente: "Pendiente equivalente (SIM)"
        case .vatiosVirtuales: "Vatios virtuales (ERG)"
        }
    }

    public var explicacion: String {
        switch self {
        case .pendienteEquivalente:
            "El rodillo simula la cuesta y cada marcha la endurece o la suaviza. Se nota la inercia, como en la calle."
        case .vatiosVirtuales:
            "El rodillo fija los vatios que pediría tu velocidad con esa marcha. Más estable, menos parecido a la calle."
        }
    }
}

/// Qué pedirle al rodillo para rodar con marchas virtuales por una pendiente.
public struct FisicaRodaje: Equatable, Sendable {
    public var modelo: ModeloFisico
    public var estrategia: EstrategiaMarchas
    /// Relación real de la bici en el rodillo (plato montado / piñón del rodillo).
    public var relacionRodillo: Double
    /// Circunferencia de la rueda en metros.
    public var circunferencia: Double

    /// Lo que se le manda al rodillo como mucho y como poco, en %.
    public static let pendienteMaxima = 20.0
    public static let pendienteMinima = -10.0
    /// Por debajo de esta cadencia no se pedalea: rueda libre.
    public static let cadenciaMinima = 30.0
    /// ERG nunca por debajo de esto (en bajadas): el rodillo no sabe ir a 0 W.
    public static let vatiosMinimos = 25
    public static let vatiosMaximos = 1500

    public init(
        modelo: ModeloFisico, estrategia: EstrategiaMarchas, relacionRodillo: Double,
        circunferencia: Double = DrivetrainPreset.roadWheelCircumference
    ) {
        self.modelo = modelo
        self.estrategia = estrategia
        self.relacionRodillo = relacionRodillo > 0 ? relacionRodillo : 50.0 / 17
        self.circunferencia = circunferencia > 0 ? circunferencia : DrivetrainPreset.roadWheelCircumference
    }

    /// El objetivo para el rodillo. `velocidadRodillo` (m/s) es la que mide el rodillo; si falta, sale
    /// de la cadencia con la relación real.
    public func objetivo(
        pendiente: Double, relacion: Double, cadencia: Double?, velocidadRodillo: Double?
    ) -> ObjetivoRodillo {
        switch estrategia {
        case .pendienteEquivalente:
            let v = velocidadRodillo ?? (cadencia ?? 0) / 60 * relacionRodillo * circunferencia
            return .simulacion(parametros(pendiente: pendienteEquivalente(pendiente, relacion: relacion, velocidad: v)))
        case .vatiosVirtuales:
            guard let cadencia, cadencia >= Self.cadenciaMinima else { return .llano }
            let v = cadencia / 60 * relacion * circunferencia
            let w = modelo.potencia(velocidad: v, pendiente: pendiente)
            let redondeado = Int((w / 5).rounded()) * 5
            return .vatios(min(max(redondeado, Self.vatiosMinimos), Self.vatiosMaximos))
        }
    }

    /// Parámetros SIM con la rodadura y el viento del modelo.
    public func parametros(pendiente: Double) -> SimulationParameters {
        SimulationParameters(gradePercent: pendiente, crr: modelo.crr, windResistanceKgPerM: modelo.resistenciaViento)
    }

    /// Pendiente (en %, redondeada a 0,1) que hace que el rodillo, a su velocidad `v`, pida lo mismo que
    /// la marcha virtual (`v · r`, con `r` = marcha virtual / marcha real) por la pendiente de verdad:
    ///
    /// `m·g·(Crr + s')·v + k·v³ = m·g·(Crr + s)·v·r + k·(v·r)³`  →  `s' = (Crr + s)·r + k·v²·(r³ − 1)/(m·g) − Crr`
    func pendienteEquivalente(_ pendiente: Double, relacion: Double, velocidad v: Double) -> Double {
        let r = relacion / relacionRodillo
        let m = modelo.masaKg
        let s = pendiente / 100
        let equivalente =
            (modelo.crr + s) * r + modelo.resistenciaViento * v * v * (r * r * r - 1) / (m * ModeloFisico.gravedad)
            - modelo.crr
        let porcentaje = (equivalente * 1000).rounded() / 10
        return min(max(porcentaje, Self.pendienteMinima), Self.pendienteMaxima)
    }
}
