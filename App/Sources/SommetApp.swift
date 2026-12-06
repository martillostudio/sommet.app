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
        #if os(macOS)
            // Una sola ventana: el rodaje y sus vistas minimizadas van dentro de ella (ver `ModoVentana`).
            Window("SOMMET", id: "sommet") {
                Raiz().marca(entorno)
            }
            .defaultSize(width: 1180, height: 760)
        #else
            WindowGroup("SOMMET") {
                Raiz().marca(entorno)
            }
        #endif
    }
}

/// La raíz: galería, primera configuración o la app.
struct Raiz: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        #if os(macOS)
            contenido.background(ControlVentana(modo: entorno.ventana))
        #else
            contenido
        #endif
    }

    @ViewBuilder
    private var contenido: some View {
        if entorno.opciones.modoGaleria {
            GaleriaView()
        } else if !entorno.preferencias.primeraConfiguracionHecha {
            PrimeraConfiguracionView()
        } else {
            #if os(macOS)
                switch entorno.ventana {
                case .app: NavegacionView()
                case .rodaje: RodajeView()
                case .mini(let formato): MiniVentana(formato: formato)
                }
            #else
                NavegacionView()
            #endif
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
