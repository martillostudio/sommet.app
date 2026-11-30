import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

@main
struct SommetApp: App {
    @State private var entorno = Entorno(opciones: OpcionesArranque(argumentos: ProcessInfo.processInfo.arguments))

    /// Solo en modo demo: las teclas hacen de mandos.
    private var tecla: ((String) -> Bool)? {
        guard entorno.simulados != nil else { return nil }
        let entorno = entorno
        return { entorno.teclaDemo($0) }
    }

    var body: some Scene {
        WindowGroup("SOMMET") {
            if entorno.opciones.modoGaleria {
                GaleriaView()
            } else {
                RaizView(tecla: tecla)
            }
        }
        .modelContainer(entorno.contenedor)
        #if os(macOS)
            .defaultSize(width: 1100, height: 720)
        #endif
    }
}
