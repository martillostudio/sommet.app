import Foundation
import SommetKit

/// Cómo se sintió la sesión.
public enum Sensacion: String, CaseIterable, Sendable {
    case muyMal
    case mal
    case normal
    case bien
    case muyBien
}

public enum EstadoSubida: String, Sendable {
    case pendiente
    case subiendo
    case subida
    case error
}

extension EsquemaV1.Sesion {
    public var sensaciones: Sensacion? {
        get { sensacionesTexto.flatMap(Sensacion.init(rawValue:)) }
        set { sensacionesTexto = newValue?.rawValue }
    }

    /// Esfuerzo percibido; se recorta al rango 1–10.
    public var esfuerzo: Int? {
        get { esfuerzoValor }
        set { esfuerzoValor = newValue.map { min(max($0, 1), 10) } }
    }

    public func estadoSubida(_ conector: Conector) -> EstadoSubida? {
        (subidas ?? []).first { $0.conector == conector.rawValue }.flatMap { EstadoSubida(rawValue: $0.estado) }
    }
}

extension EsquemaV1.Entreno {
    public convenience init(nombre: String, bloques: [BloqueEntreno]) {
        self.init(nombre: nombre)
        self.bloques = bloques
    }

    public var bloques: [BloqueEntreno] {
        get { bloquesJSON.flatMap { try? JSONDecoder().decode([BloqueEntreno].self, from: $0) } ?? [] }
        set { bloquesJSON = try? JSONEncoder().encode(newValue) }
    }

    public var duracionSegundos: Int {
        bloques.reduce(0) { $0 + $1.segundos }
    }
}

extension EsquemaV1.Desarrollo {
    public convenience init(_ preset: DrivetrainPreset) {
        self.init(nombre: preset.name, platos: preset.chainrings, pinones: preset.cogs)
        predefinido = preset.id
        circunferenciaRuedaMetros = DrivetrainPreset.roadWheelCircumference
    }
}
