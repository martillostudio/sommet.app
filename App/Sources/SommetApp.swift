import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

@main
struct SommetApp: App {
    @State private var entorno: Entorno

    init() {
        let entorno = Entorno(opciones: OpcionesArranque(argumentos: ProcessInfo.processInfo.arguments))
        if let carpeta = entorno.opciones.carpetaCapturas {
            CapturaPantallas.guardar(en: carpeta, entorno: entorno)
        }
        _entorno = State(initialValue: entorno)
    }

    var body: some Scene {
        WindowGroup("SOMMET") {
            Raiz()
                .marca(entorno)
        }
        #if os(macOS)
            .defaultSize(width: 1180, height: 760)
        #endif

        #if os(macOS)
            // El modo rodaje va en su propia ventana en el Mac.
            Window("Rodaje", id: VentanaRodaje.id) {
                RodajeView().marca(entorno)
            }
            .defaultSize(width: 1100, height: 700)

            // Prototipos de vista minimizada (F2.8): siempre encima de las demás ventanas.
            Window("Rodaje flotante", id: VentanaMini.flotante) {
                MiniRodaje(formato: .flotante)
                    .background(SiempreEncima())
                    .marca(entorno)
            }
            .windowResizability(.contentSize)
            .windowStyle(.hiddenTitleBar)

            Window("Barra de rodaje", id: VentanaMini.barra) {
                MiniRodaje(formato: .barra)
                    .background(SiempreEncima())
                    .marca(entorno)
            }
            .windowResizability(.contentSize)
            .windowStyle(.hiddenTitleBar)
        #endif
    }
}

/// La raíz: galería, primera configuración o la app.
struct Raiz: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        if entorno.opciones.modoGaleria {
            GaleriaView()
        } else if !entorno.preferencias.primeraConfiguracionHecha {
            PrimeraConfiguracionView()
        } else {
            NavegacionView()
        }
    }
}

extension View {
    /// Entorno, datos, tema y estación de la señal.
    func marca(_ entorno: Entorno) -> some View {
        self
            .environment(entorno)
            .environment(\.estacion, Estacion.actual(fijada: entorno.preferencias.estacionFijada))
            .preferredColorScheme(entorno.preferencias.tema.esquema)
            .modelContainer(entorno.contenedor)
            .tint(Paleta.texto)
    }
}
