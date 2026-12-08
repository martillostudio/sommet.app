import Foundation
import SwiftData

/// Segunda versión (8-dic-2026): `Sesion.entrenoID`, el entreno que se siguió, para comparar sesiones
/// y reconocerlas en el plan sin depender del nombre. Igual que la V1 en todo lo demás, con sus mismas
/// reglas para CloudKit (las vigila `EsquemaTests`).
///
/// Para cambiar un modelo: copia este archivo como `EsquemaV3`, cambia allí y añade la etapa
/// en `PlanMigracion`. Nunca edites un esquema que ya se haya usado de verdad.
public enum EsquemaV2: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [
            Perfil.self, Bici.self, Desarrollo.self, DispositivoRecordado.self, Entreno.self, Sesion.self,
            SubidaSesion.self, SemanaPlan.self, SesionPlanificada.self, SalidaExterior.self,
        ]
    }

    // MARK: Perfil y equipo

    @Model
    public final class Perfil {
        public var nombre: String = ""
        public var pesoKg: Double = 75
        public var alturaCm: Double?
        public var ftp: Int = 185
        public var fcMax: Int?
        public var fcReposo: Int?
        /// Límites superiores de las zonas de potencia, en fracción del FTP (Z1…Z6; Z7 por encima).
        public var limitesZonasPotencia: [Double] = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
        /// Límites inferiores de Z2…Z5 de pulso, en fracción de la FC máxima.
        public var limitesZonasPulso: [Double] = [0.60, 0.70, 0.80, 0.90]
        public var actualizado: Date = Date.now

        public init() {}
    }

    @Model
    public final class Bici {
        public var nombre: String = ""
        public var activa: Bool = false
        public var creada: Date = Date.now
        @Relationship(deleteRule: .cascade, inverse: \Desarrollo.bici)
        public var desarrollo: Desarrollo?

        public init(nombre: String) {
            self.nombre = nombre
        }
    }

    @Model
    public final class Desarrollo {
        /// Id del predefinido del que salió (`DrivetrainPreset.id`), si salió de uno.
        public var predefinido: String?
        public var nombre: String = ""
        public var platos: [Int] = []
        public var pinones: [Int] = []
        public var circunferenciaRuedaMetros: Double = 2.105
        public var bici: Bici?

        public init(nombre: String, platos: [Int], pinones: [Int]) {
            self.nombre = nombre
            self.platos = platos
            self.pinones = pinones
        }
    }

    @Model
    public final class DispositivoRecordado {
        /// Identificador de CoreBluetooth (UUID en texto).
        public var identificador: String = ""
        public var nombre: String = ""
        /// `DeviceKind` en texto.
        public var tipo: String = ""
        public var orden: Int = 0
        public var emparejado: Date = Date.now

        public init(identificador: String, nombre: String, tipo: String, orden: Int) {
            self.identificador = identificador
            self.nombre = nombre
            self.tipo = tipo
            self.orden = orden
        }
    }

    // MARK: Entrenos y sesiones

    @Model
    public final class Entreno {
        public var nombre: String = ""
        public var descripcion: String = ""
        /// Pasos (`WorkoutStep`) en JSON (un solo atributo: más sencillo para CloudKit).
        public var bloquesJSON: Data?
        /// biblioteca, zwo, usuario…
        public var origen: String = "usuario"
        public var creado: Date = Date.now
        @Relationship(deleteRule: .nullify, inverse: \Sesion.entreno)
        public var sesiones: [Sesion]? = []
        @Relationship(deleteRule: .nullify, inverse: \SesionPlanificada.entreno)
        public var planificadas: [SesionPlanificada]? = []

        public init(nombre: String) {
            self.nombre = nombre
        }
    }

    @Model
    public final class Sesion {
        public var fecha: Date = Date.now
        public var nombre: String = ""
        public var duracionSegundos: Double = 0
        public var distanciaMetros: Double = 0
        public var kilojulios: Double = 0
        public var potenciaMedia: Double?
        public var potenciaNormalizada: Double?
        public var factorIntensidad: Double?
        public var tss: Double?
        public var fcMedia: Double?
        public var fcMaxima: Double?
        public var cadenciaMedia: Double?
        /// FTP con el que se calcularon IF y TSS.
        public var ftpUsado: Int?
        /// `Sensacion` en texto.
        public var sensacionesTexto: String?
        /// Esfuerzo percibido 1–10.
        public var esfuerzoValor: Int?
        public var notas: String = ""
        /// Archivo con las muestras por segundo, relativo a la carpeta de sesiones de la app.
        public var archivoMuestras: String?
        /// Id del entreno que se siguió (`Workout.id`: de la biblioteca o «guardado-…»); `nil` en rutas y rodaje libre.
        public var entrenoID: String?
        public var entreno: Entreno?
        @Relationship(deleteRule: .cascade, inverse: \SubidaSesion.sesion)
        public var subidas: [SubidaSesion]? = []
        @Relationship(deleteRule: .nullify, inverse: \SesionPlanificada.hecha)
        public var planificada: SesionPlanificada?

        public init(fecha: Date) {
            self.fecha = fecha
        }
    }

    /// Estado de la subida de una sesión a un servicio.
    @Model
    public final class SubidaSesion {
        /// `Conector` en texto.
        public var conector: String = ""
        /// `EstadoSubida` en texto.
        public var estado: String = ""
        public var intentos: Int = 0
        public var idRemoto: String?
        public var ultimoError: String?
        public var actualizado: Date = Date.now
        public var sesion: Sesion?

        public init(conector: String, estado: String) {
            self.conector = conector
            self.estado = estado
        }
    }

    // MARK: Plan (se rellena en la Fase 4)

    @Model
    public final class SemanaPlan {
        public var inicio: Date = Date.now
        public var fase: String?
        public var notas: String = ""
        @Relationship(deleteRule: .cascade, inverse: \SesionPlanificada.semana)
        public var sesiones: [SesionPlanificada]? = []

        public init(inicio: Date) {
            self.inicio = inicio
        }
    }

    @Model
    public final class SesionPlanificada {
        public var fecha: Date = Date.now
        public var tssPrevisto: Double?
        public var semana: SemanaPlan?
        public var entreno: Entreno?
        public var hecha: Sesion?

        public init(fecha: Date) {
            self.fecha = fecha
        }
    }

    /// Salida en bici fuera del rodillo (llega de intervals.icu en la Fase 4; solo lectura).
    @Model
    public final class SalidaExterior {
        public var fecha: Date = Date.now
        public var nombre: String = ""
        public var duracionSegundos: Double = 0
        public var tss: Double?
        public var idRemoto: String?

        public init(fecha: Date) {
            self.fecha = fecha
        }
    }
}

public typealias Perfil = EsquemaV2.Perfil
public typealias Bici = EsquemaV2.Bici
public typealias Desarrollo = EsquemaV2.Desarrollo
public typealias DispositivoRecordado = EsquemaV2.DispositivoRecordado
public typealias Entreno = EsquemaV2.Entreno
public typealias Sesion = EsquemaV2.Sesion
public typealias SubidaSesion = EsquemaV2.SubidaSesion
public typealias SemanaPlan = EsquemaV2.SemanaPlan
public typealias SesionPlanificada = EsquemaV2.SesionPlanificada
public typealias SalidaExterior = EsquemaV2.SalidaExterior

/// Migraciones entre versiones del esquema.
public enum PlanMigracion: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [EsquemaV1.self, EsquemaV2.self] }
    /// V1 → V2 solo añade un atributo opcional. `entrenoID` se rellena después, al abrir la app
    /// (`RepositorioSesiones.completarEntrenoID`), porque necesita leer los archivos de muestras.
    public static var stages: [MigrationStage] {
        [.lightweight(fromVersion: EsquemaV1.self, toVersion: EsquemaV2.self)]
    }

    /// El esquema en uso.
    public typealias Actual = EsquemaV2
}
