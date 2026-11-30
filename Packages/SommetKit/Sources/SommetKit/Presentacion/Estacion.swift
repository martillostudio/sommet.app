import Foundation

/// La estación del año, que decide el color de la señal «ahora» (manual de marca).
/// Se calcula por fecha con los equinoccios y solsticios del hemisferio norte
/// (20-mar, 21-jun, 23-sep, 21-dic) y se puede fijar en Ajustes.
public enum Estacion: String, CaseIterable, Codable, Sendable {
    case invierno
    case primavera
    case verano
    case otono

    public init(fecha: Date, calendario: Calendar = Calendar(identifier: .gregorian)) {
        let mes = calendario.component(.month, from: fecha)
        let dia = calendario.component(.day, from: fecha)
        let clave = mes * 100 + dia
        switch clave {
        case 320..<621: self = .primavera
        case 621..<923: self = .verano
        case 923..<1221: self = .otono
        default: self = .invierno
        }
    }

    /// La que manda: la fijada en Ajustes o, si no hay, la de la fecha.
    public static func actual(fecha: Date = .now, fijada: Estacion?) -> Estacion {
        fijada ?? Estacion(fecha: fecha)
    }

    /// Nombre de la señal de color de la estación.
    public var senal: String {
        switch self {
        case .invierno: "Hielo"
        case .primavera: "Brote"
        case .verano: "Sol"
        case .otono: "Teja"
        }
    }
}
