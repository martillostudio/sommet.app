/// Un tramo de un perfil: de entreno (longitud en segundos, valor en fracción del FTP)
/// o de ruta (longitud en metros, valor en % de pendiente).
public struct Tramo: Equatable, Sendable {
    public var longitud: Double
    public var valor: Double

    public init(longitud: Double, valor: Double) {
        self.longitud = longitud
        self.valor = valor
    }
}

/// El gráfico principal de SOMMET: el perfil en barras iguales con «ESTÁS AQUÍ».
/// Aquí solo el cálculo; lo dibuja `PerfilEtapa` (SommetDesign).
public struct PerfilBarras: Equatable, Sendable {
    /// Valor de cada barra (media ponderada de los tramos que cubre).
    public let valores: [Double]
    /// Barra de la posición actual; `nil` si no se está rodando.
    public let indiceActual: Int?

    public init(tramos: [Tramo], barras: Int, posicion: Double? = nil) {
        let total = tramos.reduce(0) { $0 + max($1.longitud, 0) }
        guard barras > 0, total > 0 else {
            valores = []
            indiceActual = nil
            return
        }
        let ancho = total / Double(barras)
        var resultado: [Double] = []
        resultado.reserveCapacity(barras)
        var inicioTramo = 0.0
        var i = 0
        for b in 0..<barras {
            let desde = Double(b) * ancho
            let hasta = desde + ancho
            var suma = 0.0
            // Avanza por los tramos que se solapan con [desde, hasta).
            var j = i
            var inicio = inicioTramo
            while j < tramos.count {
                let fin = inicio + max(tramos[j].longitud, 0)
                let solape = min(fin, hasta) - max(inicio, desde)
                if solape > 0 { suma += solape * tramos[j].valor }
                if fin >= hasta { break }
                inicio = fin
                j += 1
                if fin <= hasta {
                    i = j
                    inicioTramo = inicio
                }
            }
            resultado.append(suma / ancho)
        }
        valores = resultado
        indiceActual = posicion.map { min(max(Int($0 / ancho), 0), barras - 1) }
    }

    public var minimo: Double { valores.min() ?? 0 }
    public var maximo: Double { valores.max() ?? 0 }
}

/// Zonas para colorear el perfil.
public enum Zonas {
    /// Zona de potencia 1…7. `limites` son los límites superiores de Z1…Z6 en fracción del FTP.
    public static func potencia(fraccionFTP: Double, limites: [Double]) -> Int {
        (limites.firstIndex { fraccionFTP < $0 } ?? limites.count) + 1
    }

    /// Zona de pulso 1…5. `limites` son los límites inferiores de Z2…Z5 en fracción de la FC máxima.
    public static func pulso(fraccionFCMax: Double, limites: [Double]) -> Int {
        (limites.lastIndex { fraccionFCMax >= $0 } ?? -1) + 2
    }

    /// Dureza de una pendiente: 0 (bajada o llano), 1 (<3 %), 2 (<6 %), 3 (<9 %), 4 (<12 %), 5 (más).
    public static func pendiente(_ porcentaje: Double) -> Int {
        if porcentaje <= 0 { return 0 }
        return ([3.0, 6, 9, 12].firstIndex { porcentaje < $0 } ?? 4) + 1
    }
}
