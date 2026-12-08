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

/// «¿Cómo vienes?» antes de empezar (un toque). Se guarda en `Sesion.sensaciones`; el plan lo usará.
public enum ComoVienes: String, CaseIterable, Sendable {
    case bien
    case normal
    case cansado

    public var nombre: String {
        switch self {
        case .bien: "Bien"
        case .normal: "Normal"
        case .cansado: "Cansado"
        }
    }

    public var sensacion: Sensacion {
        switch self {
        case .bien: .bien
        case .normal: .normal
        case .cansado: .mal
        }
    }

    public init?(_ sensacion: Sensacion?) {
        switch sensacion {
        case .bien, .muyBien: self = .bien
        case .normal: self = .normal
        case .mal, .muyMal: self = .cansado
        case nil: return nil
        }
    }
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

extension Sesion {
    public var sensaciones: Sensacion? {
        get { sensacionesTexto.flatMap(Sensacion.init(rawValue:)) }
        set { sensacionesTexto = newValue?.rawValue }
    }

    /// Esfuerzo percibido; se recorta al rango 1–10.
    public var esfuerzo: Int? {
        get { esfuerzoValor }
        set { esfuerzoValor = newValue.map { min(max($0, 1), 10) } }
    }

    /// Lo que se compara con otras sesiones (Historial → «Frente a la anterior»).
    public var datos: DatosSesion {
        DatosSesion(
            id: String(describing: persistentModelID), fecha: fecha, nombre: nombre, duracion: duracionSegundos,
            tss: tss, potenciaNormalizada: potenciaNormalizada, fcMedia: fcMedia, cadenciaMedia: cadenciaMedia,
            entrenoID: entrenoID)
    }

    public func estadoSubida(_ conector: Conector) -> EstadoSubida? {
        (subidas ?? []).first { $0.conector == conector.rawValue }.flatMap { EstadoSubida(rawValue: $0.estado) }
    }
}

extension Entreno {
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

extension Desarrollo {
    public convenience init(_ preset: DrivetrainPreset) {
        self.init(nombre: preset.name, platos: preset.chainrings, pinones: preset.cogs)
        predefinido = preset.id
        circunferenciaRuedaMetros = DrivetrainPreset.roadWheelCircumference
    }

    /// Tipo de bici (carretera, gravel, MTB) según el predefinido del que salió; carretera si no se sabe.
    public var tipo: DrivetrainPreset.Kind {
        DrivetrainPreset.all.first { $0.id == predefinido }?.kind ?? .road
    }

    /// Las marchas virtuales de este desarrollo.
    public var marchas: MarchasVirtuales {
        MarchasVirtuales(platos: platos, pinones: pinones, circunferencia: circunferenciaRuedaMetros)
    }
}
