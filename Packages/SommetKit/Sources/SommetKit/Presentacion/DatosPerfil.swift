import Foundation

/// Lo que el usuario escribe de su perfil, antes de guardarlo.
public struct DatosPerfil: Equatable, Sendable {
    public var nombre: String
    public var pesoKg: Double
    public var ftp: Int
    public var fcMax: Int?
    public var fcReposo: Int?

    public init(nombre: String, pesoKg: Double, ftp: Int, fcMax: Int?, fcReposo: Int?) {
        self.nombre = nombre
        self.pesoKg = pesoKg
        self.ftp = ftp
        self.fcMax = fcMax
        self.fcReposo = fcReposo
    }

    public static let rangoFTP = 50...600
    public static let rangoPeso = 30.0...200.0
    public static let rangoFCMax = 120...230
    public static let rangoFCReposo = 30...100

    /// Lee los textos del formulario. Si algo no es un número o no es razonable, devuelve los errores.
    public static func leer(
        nombre: String, peso: String, ftp: String, fcMax: String, fcReposo: String
    ) -> Result<DatosPerfil, ErroresPerfil> {
        var errores: [ErrorPerfil] = []
        let pesoKg = Formato.leerDecimal(peso)
        let ftpW = Formato.leerEntero(ftp)
        let max = fcMax.trimmingCharacters(in: .whitespaces).isEmpty ? .some(nil) : Formato.leerEntero(fcMax).map { $0 }
        let reposo =
            fcReposo.trimmingCharacters(in: .whitespaces).isEmpty ? .some(nil) : Formato.leerEntero(fcReposo).map { $0 }
        if pesoKg == nil { errores.append(.peso) }
        if ftpW == nil { errores.append(.ftp) }
        if max == nil { errores.append(.fcMax) }
        if reposo == nil { errores.append(.fcReposo) }
        guard errores.isEmpty, let pesoKg, let ftpW, let max, let reposo else {
            return .failure(ErroresPerfil(errores: errores))
        }
        let datos = DatosPerfil(
            nombre: nombre.trimmingCharacters(in: .whitespaces), pesoKg: pesoKg, ftp: ftpW, fcMax: max, fcReposo: reposo
        )
        let e = datos.errores
        return e.isEmpty ? .success(datos) : .failure(ErroresPerfil(errores: e))
    }

    public var errores: [ErrorPerfil] {
        var e: [ErrorPerfil] = []
        if !Self.rangoFTP.contains(ftp) { e.append(.ftp) }
        if !Self.rangoPeso.contains(pesoKg) { e.append(.peso) }
        if let fcMax, !Self.rangoFCMax.contains(fcMax) { e.append(.fcMax) }
        if let fcReposo, !Self.rangoFCReposo.contains(fcReposo) { e.append(.fcReposo) }
        if let fcMax, let fcReposo, fcReposo >= fcMax { e.append(.reposoMayorQueMax) }
        return e
    }
}

public struct ErroresPerfil: Error, Equatable, Sendable {
    public let errores: [ErrorPerfil]
}

public enum ErrorPerfil: Equatable, Hashable, Sendable {
    case ftp
    case peso
    case fcMax
    case fcReposo
    case reposoMayorQueMax

    /// Qué pasa y qué hacer.
    public var mensaje: String {
        switch self {
        case .ftp:
            "El FTP tiene que estar entre \(DatosPerfil.rangoFTP.lowerBound) y \(DatosPerfil.rangoFTP.upperBound) W. Si no lo sabes, deja 185 W y haz un test más adelante."
        case .peso:
            "Escribe tu peso en kilos (entre 30 y 200)."
        case .fcMax:
            "El pulso máximo tiene que estar entre 120 y 230 ppm. Si no lo sabes, déjalo vacío."
        case .fcReposo:
            "El pulso en reposo tiene que estar entre 30 y 100 ppm. Si no lo sabes, déjalo vacío."
        case .reposoMayorQueMax:
            "El pulso en reposo tiene que ser menor que el máximo."
        }
    }
}

extension Formato {
    /// Lee un número escrito con coma o punto decimal («71,5», «71.5»). `nil` si no es un número.
    public static func leerDecimal(_ texto: String) -> Double? {
        let limpio = texto.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !limpio.isEmpty, limpio.filter({ $0 == "." }).count <= 1 else { return nil }
        return Double(limpio)
    }

    public static func leerEntero(_ texto: String) -> Int? {
        leerDecimal(texto).map { Int($0.rounded()) }
    }
}
