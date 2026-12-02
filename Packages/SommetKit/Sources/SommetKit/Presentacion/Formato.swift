import Foundation

/// Una cifra lista para enseñar: valor y unidad por separado (los datos en mono los pintan
/// con tamaños distintos) y juntos en `texto`.
public struct Medida: Equatable, Sendable {
    public let valor: String
    public let unidad: String

    public init(valor: String, unidad: String) {
        self.valor = valor
        self.unidad = unidad
    }

    /// «185 W», con espacio que no se parte.
    public var texto: String {
        unidad.isEmpty ? valor : "\(valor)\(Formato.espacio)\(unidad)"
    }
}

/// Cómo se escriben las cifras en SOMMET (manual de marca): coma decimal, espacio antes de la
/// unidad, signo menos tipográfico, sin separador de miles y raya cuando no hay dato.
/// No depende del idioma del sistema: la app está en español.
public enum Formato {
    /// Espacio de no separación entre cifra y unidad.
    public static let espacio = "\u{00A0}"
    public static let sinDato = "—"
    static let menos = "\u{2212}"

    public static func potencia(_ vatios: Int?) -> Medida {
        Medida(valor: vatios.map(String.init) ?? sinDato, unidad: "W")
    }

    public static func cadencia(_ rpm: Double?) -> Medida {
        Medida(valor: rpm.map(entero) ?? sinDato, unidad: "rpm")
    }

    public static func pulso(_ ppm: Int?) -> Medida {
        Medida(valor: ppm.map(String.init) ?? sinDato, unidad: "ppm")
    }

    public static func energia(_ kilojulios: Double?) -> Medida {
        Medida(valor: kilojulios.map(entero) ?? sinDato, unidad: "kJ")
    }

    public static func velocidad(_ kmh: Double?) -> Medida {
        Medida(valor: kmh.map { decimal($0, cifras: 1) } ?? sinDato, unidad: "km/h")
    }

    public static func pendiente(_ porcentaje: Double?) -> Medida {
        Medida(valor: porcentaje.map { decimal($0, cifras: 1) } ?? sinDato, unidad: "%")
    }

    /// Fracción (0,85) como porcentaje entero («85 %»).
    public static func porcentaje(_ fraccion: Double?) -> Medida {
        Medida(valor: fraccion.map { entero($0 * 100) } ?? sinDato, unidad: "%")
    }

    /// Metros por debajo de 1 km; si no, km con un decimal.
    public static func distancia(_ metros: Double?) -> Medida {
        guard let metros else { return Medida(valor: sinDato, unidad: "km") }
        if metros.rounded() < 1000 {
            return Medida(valor: entero(metros), unidad: "m")
        }
        return Medida(valor: decimal(metros / 1000, cifras: 1), unidad: "km")
    }

    /// «45:07» o «1:02:03».
    public static func duracion(_ segundos: Double) -> String {
        let total = max(Int(segundos.rounded()), 0)
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        let ss = s < 10 ? "0\(s)" : "\(s)"
        if h > 0 {
            let mm = m < 10 ? "0\(m)" : "\(m)"
            return "\(h):\(mm):\(ss)"
        }
        return "\(m):\(ss)"
    }

    /// Cambio redondeado a entero con su signo: «+3», «−2» (menos tipográfico), «0».
    public static func conSigno(_ valor: Double) -> String {
        let n = Int(valor.rounded())
        return n > 0 ? "+\(n)" : n < 0 ? menos + String(-n) : "0"
    }

    /// Entero redondeado, con signo menos tipográfico.
    public static func entero(_ valor: Double) -> String {
        let n = Int(valor.rounded())
        return n < 0 ? menos + String(-n) : String(n)
    }

    /// Con `cifras` decimales y coma. Un valor que redondea a cero no lleva signo.
    public static func decimal(_ valor: Double, cifras: Int) -> String {
        let escala = pow(10, Double(cifras))
        let redondeado = (valor * escala).rounded() / escala
        let positivo = abs(redondeado)
        var texto = String(format: "%.\(cifras)f", positivo).replacingOccurrences(of: ".", with: ",")
        if redondeado < 0 { texto = menos + texto }
        return texto
    }
}
