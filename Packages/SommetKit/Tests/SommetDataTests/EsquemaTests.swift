import SwiftData
import Testing

@testable import SommetData

/// CLAUDE.md: modelos compatibles con CloudKit desde el primer día.
@Suite("Esquema compatible con CloudKit")
struct EsquemaTests {
    let schema = Schema(versionedSchema: EsquemaV1.self)

    @Test("Versión 1.0.0 con todos los modelos")
    func version() {
        #expect(EsquemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        let nombres = Set(schema.entities.map(\.name))
        for modelo in [
            "Perfil", "Bici", "Desarrollo", "DispositivoRecordado", "Entreno", "Sesion", "SubidaSesion",
            "SemanaPlan", "SesionPlanificada", "SalidaExterior",
        ] {
            #expect(nombres.contains(modelo), "Falta \(modelo)")
        }
    }

    @Test("Ningún atributo es único")
    func sinUnicos() {
        for entidad in schema.entities {
            for atributo in entidad.attributes {
                #expect(!atributo.options.contains(.unique), "\(entidad.name).\(atributo.name) es único")
            }
        }
    }

    @Test("Todos los atributos son opcionales o tienen valor por defecto")
    func atributos() {
        for entidad in schema.entities {
            for atributo in entidad.attributes {
                #expect(
                    atributo.isOptional || atributo.defaultValue != nil,
                    "\(entidad.name).\(atributo.name) no es opcional ni tiene valor por defecto")
            }
        }
    }

    @Test("Todas las relaciones son opcionales y tienen inversa")
    func relaciones() {
        for entidad in schema.entities {
            for relacion in entidad.relationships {
                #expect(relacion.isOptional, "\(entidad.name).\(relacion.name) no es opcional")
                #expect(relacion.inverseName != nil, "\(entidad.name).\(relacion.name) no tiene inversa")
            }
        }
    }
}
