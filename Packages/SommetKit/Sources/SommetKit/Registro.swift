import os

/// Punto único para crear `Logger`: subsistema `app.sommet` y una categoría por módulo.
/// `make logs` filtra por este subsistema.
public enum Registro {
    public static let subsistema = "app.sommet"

    public enum Categoria: String, CaseIterable, Sendable {
        case app
        case kit
        case bluetooth
        case datos
        case diseno
        case conectores
        case dispositivos
        case fit
    }

    public static func logger(_ categoria: Categoria) -> Logger {
        Logger(subsystem: subsistema, category: categoria.rawValue)
    }
}

enum Modulo {
    static let categoria = Registro.Categoria.kit
    static let log = Registro.logger(categoria)
}
