import Foundation

/// Una zona del perfil, lista para enseñar: «Z2 · Resistencia · 110–149 W».
public struct ZonaPerfil: Equatable, Sendable {
    public var etiqueta: String
    public var nombre: String
    public var rango: String
}

/// Zonas de potencia (7, tipo Coggan) y de pulso (5) calculadas desde el perfil.
public enum TablaZonas {
    static let nombresPotencia = [
        "Recuperación", "Resistencia", "Tempo", "Umbral", "VO2max", "Anaeróbico", "Neuromuscular",
    ]
    static let nombresPulso = ["Recuperación", "Resistencia", "Tempo", "Umbral", "Máximo"]

    /// `limites`: límites superiores de Z1…Z6 en fracción del FTP.
    public static func potencia(ftp: Int, limites: [Double]) -> [ZonaPerfil] {
        tabla(base: ftp, limites: limites, nombres: nombresPotencia, unidad: "W")
    }

    /// `limites`: límites inferiores de Z2…Z5 en fracción de la FC máxima. Sin FC máxima, ninguna.
    public static func pulso(fcMax: Int?, limites: [Double]) -> [ZonaPerfil] {
        guard let fcMax, fcMax > 0 else { return [] }
        return tabla(base: fcMax, limites: limites, nombres: nombresPulso, unidad: "ppm")
    }

    /// Cada zona empieza en su límite redondeado y acaba justo antes de la siguiente (sin solaparse).
    private static func tabla(base: Int, limites: [Double], nombres: [String], unidad: String) -> [ZonaPerfil] {
        let cortes = limites.map { Int((Double(base) * $0).rounded()) }
        return (0...cortes.count).map { i in
            let rango: String
            if i == 0 {
                rango = "hasta \(cortes[0] - 1) \(unidad)"
            } else if i == cortes.count {
                rango = "desde \(cortes[i - 1]) \(unidad)"
            } else {
                rango = "\(cortes[i - 1])–\(cortes[i] - 1) \(unidad)"
            }
            return ZonaPerfil(etiqueta: "Z\(i + 1)", nombre: i < nombres.count ? nombres[i] : "", rango: rango)
        }
    }
}

/// Lo que sale de un test de FTP: la estimación, cómo cambia frente al FTP de ahora y si hay que
/// tener cuidado antes de usarla. La app la propone y el usuario la confirma.
public struct ResultadoTestFTP: Equatable, Sendable {
    public let test: FTPTest
    public let estimado: Int?
    public let ftpActual: Int
    /// Por encima de este cambio se avisa antes de usar la estimación.
    public static let cambioGrande = 0.15

    /// `potencias`: una por segundo; los huecos cuentan como 0 (como en las métricas).
    public init(test: FTPTest, potencias: [Int?], ftpActual: Int) {
        self.test = test
        self.ftpActual = ftpActual
        estimado = test.estimate(from: PowerHistory(samples: potencias.map { $0 ?? 0 }))
    }

    /// Cambio frente al FTP de ahora (0,04 = +4 %).
    public var cambio: Double? {
        guard let e = estimado, ftpActual > 0 else { return nil }
        return Double(e) / Double(ftpActual) - 1
    }

    public var proponeCambio: Bool { estimado.map { $0 > 0 && $0 != ftpActual } ?? false }

    public var texto: String {
        guard let e = estimado else {
            switch test {
            case .ramp: return "Sin estimación: hace falta al menos un minuto de rampa."
            case .twentyMinutes:
                return "Sin estimación: hacen falta 20 minutos seguidos a tope y el test duró menos."
            }
        }
        if e == ftpActual { return "FTP estimado: \(e) W, igual que ahora." }
        return "FTP estimado: \(e) W (ahora \(ftpActual) W, \(porcentaje))."
    }

    public var aviso: String? {
        guard let c = cambio, abs(c) > Self.cambioGrande else { return nil }
        return "Es un cambio grande (\(porcentaje)). Úsalo solo si el test fue a tope y sin cortes."
    }

    private var porcentaje: String {
        let p = Int(((cambio ?? 0) * 100).rounded())
        return p >= 0 ? "+\(p) %" : "−\(-p) %"
    }
}
