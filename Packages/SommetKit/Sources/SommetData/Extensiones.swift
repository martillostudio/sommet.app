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
    /// Falló y se reintentará sola (sin red, servidor caído…).
    case error
    /// Falló y no se reintenta hasta que el usuario haga algo (clave incorrecta, archivo rechazado…).
    case necesitaAccion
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
    public convenience init(nombre: String, descripcion: String = "", pasos: [WorkoutStep], origen: String = "usuario")
    {
        self.init(nombre: nombre)
        self.descripcion = descripcion
        self.pasos = pasos
        self.origen = origen
    }

    /// Pasos del entreno (`WorkoutStep` en JSON en `bloquesJSON`).
    public var pasos: [WorkoutStep] {
        get { bloquesJSON.flatMap { try? JSONDecoder().decode([WorkoutStep].self, from: $0) } ?? [] }
        set { bloquesJSON = try? JSONEncoder().encode(newValue) }
    }

    /// El entreno listo para seguirlo (tramos, objetivos, TSS…). Los guardados cuentan como importados.
    public var workout: Workout {
        Workout(
            id: "guardado-\(creado.timeIntervalSince1970)", name: nombre, category: .imported,
            summary: descripcion.isEmpty ? "Importado de un fichero .zwo." : descripcion, steps: pasos)
    }

    public var duracionSegundos: Int {
        workout.durationSeconds
    }
}

extension EsquemaV1.Desarrollo {
    public convenience init(_ preset: DrivetrainPreset) {
        self.init(nombre: preset.name, platos: preset.chainrings, pinones: preset.cogs)
        predefinido = preset.id
        circunferenciaRuedaMetros = DrivetrainPreset.roadWheelCircumference
    }
}
