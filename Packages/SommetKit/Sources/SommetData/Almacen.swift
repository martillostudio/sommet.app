import Foundation
import SommetKit
import SwiftData

/// Crea el contenedor de SwiftData de la app.
public enum Almacen {
    /// - Parameter enMemoria: `true` en tests y en modo demo (no toca el disco).
    /// La sincronización con iCloud queda apagada hasta tener cuenta de desarrollador de pago.
    @MainActor
    public static func contenedor(enMemoria: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: PlanMigracion.Actual.self)
        let configuracion = ModelConfiguration(
            "Sommet", schema: schema, isStoredInMemoryOnly: enMemoria, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: PlanMigracion.self, configurations: configuracion)
    }
}

/// Lo que se crea la primera vez que se abre la app. Nada queda fijo: todo se edita en Ajustes.
public enum ConfiguracionInicial {
    @MainActor
    public static func crearSiFalta(en context: ModelContext) throws {
        _ = try RepositorioPerfil(context: context).perfil()
        let bicis = RepositorioBicis(context: context)
        if try bicis.todas().isEmpty {
            let bici = try bicis.crear(nombre: "Carretera", desarrollo: .default)
            try bicis.activar(bici)
        }
    }
}
