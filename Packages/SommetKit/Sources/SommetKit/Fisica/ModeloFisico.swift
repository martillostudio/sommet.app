import Foundation

/// Física de una bici en carretera: cuánta potencia pide ir a una velocidad por una pendiente, y al revés.
///
/// `P = (m·g·(Crr·cos θ + sen θ) + ½·ρ·CdA·v²) · v / η`, sin viento. Es lo que calcula el rodillo en modo
/// SIM con los mismos parámetros (salvo la masa, que el Kickr toma de su propia configuración).
public struct ModeloFisico: Equatable, Codable, Sendable {
    /// Ciclista + bici, en kg.
    public var masaKg: Double
    /// Coeficiente de rodadura.
    public var crr: Double
    /// Superficie frontal por coeficiente aerodinámico, en m².
    public var cdA: Double
    /// Densidad del aire en kg/m³ (1,225 a nivel del mar y 15 °C).
    public var densidadAire: Double
    /// Rendimiento de la transmisión (lo que llega a la rueda de lo que sale de las piernas).
    public var eficiencia: Double

    public static let gravedad = 9.81

    public init(masaKg: Double, crr: Double, cdA: Double, densidadAire: Double = 1.225, eficiencia: Double = 0.975) {
        self.masaKg = masaKg
        self.crr = crr
        self.cdA = cdA
        self.densidadAire = densidadAire
        self.eficiencia = eficiencia
    }

    /// Bici de carretera con las manos en las manetas: 8,5 kg, Crr 0,004 y CdA 0,32 m².
    public static func carretera(pesoCiclistaKg: Double) -> ModeloFisico {
        ModeloFisico(masaKg: pesoCiclistaKg + 8.5, crr: 0.004, cdA: 0.32)
    }

    /// Gravel con cubiertas anchas en pista: 10 kg, Crr 0,007 y CdA 0,38 m².
    public static func gravel(pesoCiclistaKg: Double) -> ModeloFisico {
        ModeloFisico(masaKg: pesoCiclistaKg + 10, crr: 0.007, cdA: 0.38)
    }

    /// El de un tipo de desarrollo (la MTB rueda con los valores de gravel).
    public static func para(_ tipo: DrivetrainPreset.Kind, pesoCiclistaKg: Double) -> ModeloFisico {
        switch tipo {
        case .road: carretera(pesoCiclistaKg: pesoCiclistaKg)
        case .gravel, .mtb: gravel(pesoCiclistaKg: pesoCiclistaKg)
        }
    }

    /// ½·ρ·CdA en kg/m: lo que el rodillo llama «coeficiente de resistencia del viento».
    public var resistenciaViento: Double { 0.5 * densidadAire * cdA }

    /// Fuerza que se opone al avance, en N (negativa si la pendiente empuja más que lo que frena).
    public func fuerza(velocidad v: Double, pendiente: Double) -> Double {
        let theta = atan(pendiente / 100)
        return masaKg * Self.gravedad * (crr * cos(theta) + sin(theta)) + resistenciaViento * v * v
    }

    /// Potencia en los pedales para ir a `v` m/s por una `pendiente` en %. Negativa si sobra
    /// (bajada en la que se iría más rápido sin pedalear).
    public func potencia(velocidad v: Double, pendiente: Double) -> Double {
        fuerza(velocidad: v, pendiente: pendiente) * v / eficiencia
    }

    /// Velocidad en m/s a la que se va con `potencia` vatios por una `pendiente` en %.
    /// Con 0 W en bajada da la velocidad a la que se rueda sin pedalear; en subida, 0.
    public func velocidad(potencia: Double, pendiente: Double) -> Double {
        let objetivo = max(potencia, 0)
        // P(v) − objetivo empieza en ≤ 0, puede bajar un poco (bajadas) y luego sube sin parar:
        // un solo cruce, que la bisección encuentra entre 0 y un tope con P(tope) > objetivo.
        var bajo = 0.0
        var alto = 20.0
        while self.potencia(velocidad: alto, pendiente: pendiente) <= objetivo, alto < 200 { alto *= 2 }
        for _ in 0..<60 {
            let medio = (bajo + alto) / 2
            if self.potencia(velocidad: medio, pendiente: pendiente) > objetivo { alto = medio } else { bajo = medio }
        }
        return (bajo + alto) / 2
    }
}
