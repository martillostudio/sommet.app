import Foundation

/// Las métricas de una sesión a partir de sus muestras (una por segundo rodado).
///
/// Mismos criterios que intervals.icu y TrainingPeaks:
/// - los segundos sin potencia (sin dato) cuentan como 0, igual que los de rueda libre;
/// - potencia normalizada: media móvil de 30 s, a la cuarta, media y raíz cuarta (si hay menos
///   de 30 s, la media);
/// - IF = NP / FTP; TSS = horas × IF² × 100; kJ = suma de vatios de cada segundo / 1000;
/// - la cadencia media no cuenta los ceros; el pulso, solo los segundos con lectura.
public struct ResumenSesion: Equatable, Sendable {
    /// Duraciones de las mejores potencias que se guardan: 5 s, 1, 5, 20 y 60 min.
    public static let duracionesMejores = [5, 60, 300, 1200, 3600]

    public let segundos: Int
    public let distancia: Double
    public let potenciaMedia: Int?
    public let potenciaMaxima: Int?
    public let potenciaNormalizada: Double?
    public let factorIntensidad: Double?
    public let tss: Double?
    public let kilojulios: Double
    public let cadenciaMedia: Int?
    public let pulsoMedio: Int?
    public let pulsoMaximo: Int?
    /// km/h.
    public let velocidadMedia: Double?
    /// Segundos en cada zona de potencia (Z1…Z7).
    public let tiempoEnZonasPotencia: [Int]
    /// Segundos en cada zona de pulso (Z1…Z5); `nil` si no se sabe la FC máxima.
    public let tiempoEnZonasPulso: [Int]?
    /// Duración (s) → mejor potencia media (W).
    public let mejoresPotencias: [Int: Int]

    /// - Parameters:
    ///   - limitesZonasPotencia: límites superiores de Z1…Z6 en fracción del FTP (perfil).
    ///   - limitesZonasPulso: límites inferiores de Z2…Z5 en fracción de la FC máxima (perfil).
    public init(
        muestras: [Muestra], ftp: Int, fcMax: Int?, limitesZonasPotencia: [Double], limitesZonasPulso: [Double]
    ) {
        segundos = muestras.count
        distancia = muestras.last?.distancia ?? 0

        let hayPotencia = muestras.contains { $0.potencia != nil }
        let vatios = muestras.map { Double(max($0.potencia ?? 0, 0)) }
        let suma = vatios.reduce(0, +)
        kilojulios = suma / 1000
        potenciaMedia = hayPotencia ? Int((suma / Double(vatios.count)).rounded()) : nil
        potenciaMaxima = muestras.compactMap(\.potencia).max()

        if hayPotencia {
            let np = vatios.count >= 30 ? Workout.normalized(vatios) : suma / Double(vatios.count)
            potenciaNormalizada = np
            if ftp > 0 {
                let intensidad = np / Double(ftp)
                factorIntensidad = intensidad
                tss = Double(segundos) / 3600 * intensidad * intensidad * 100
            } else {
                factorIntensidad = nil
                tss = nil
            }
        } else {
            potenciaNormalizada = nil
            factorIntensidad = nil
            tss = nil
        }

        let cadencias = muestras.compactMap(\.cadencia).filter { $0 > 0 }
        cadenciaMedia = Self.media(cadencias)
        let pulsos = muestras.compactMap(\.pulso).filter { $0 > 0 }
        pulsoMedio = Self.media(pulsos)
        pulsoMaximo = pulsos.max()
        velocidadMedia = segundos > 0 ? distancia / Double(segundos) * 3.6 : nil

        var zonas = Array(repeating: 0, count: 7)
        if ftp > 0 {
            for p in muestras.compactMap(\.potencia) {
                let z = Zonas.potencia(fraccionFTP: Double(p) / Double(ftp), limites: limitesZonasPotencia)
                zonas[min(max(z, 1), 7) - 1] += 1
            }
        }
        tiempoEnZonasPotencia = zonas

        if let fcMax, fcMax > 0 {
            var zonasPulso = Array(repeating: 0, count: 5)
            for p in pulsos {
                let fraccion = Double(p) / Double(fcMax)
                let z = (limitesZonasPulso.lastIndex { fraccion >= $0 } ?? -1) + 2
                zonasPulso[min(max(z, 1), 5) - 1] += 1
            }
            tiempoEnZonasPulso = zonasPulso
        } else {
            tiempoEnZonasPulso = nil
        }

        let historia = PowerHistory(samples: vatios.map { Int($0) })
        var mejores: [Int: Int] = [:]
        if hayPotencia {
            for d in Self.duracionesMejores {
                if let m = historia.bestAverage(seconds: d) { mejores[d] = Int(m.rounded()) }
            }
        }
        mejoresPotencias = mejores
    }

    private static func media(_ valores: [Int]) -> Int? {
        valores.isEmpty ? nil : Int((Double(valores.reduce(0, +)) / Double(valores.count)).rounded())
    }
}
