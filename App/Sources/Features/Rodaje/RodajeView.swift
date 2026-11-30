import SommetDesign
import SommetKit
import SwiftUI

/// Modo rodaje: la cifra protagonista es la potencia. El rodaje y los entrenos llegan en la Fase 3;
/// de momento enseña los datos en vivo de los dispositivos.
struct RodajeView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.dismiss) private var cerrar
    #if os(macOS)
        @Environment(\.openWindow) private var abrirVentana
    #else
        @State private var pip = ImagenEnImagen()
    #endif

    var body: some View {
        let hub = entorno.hub
        let datos = hub.bikeData
        VStack(alignment: .leading, spacing: Espacio.e8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Rodaje").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Spacer()
                IndicadorDispositivos()
                #if os(iOS)
                    Button("Cerrar") { cerrar() }.buttonStyle(.secundario)
                #endif
            }

            if !hub.trainerAvailable {
                Aviso(hub.message ?? "Conecta el rodillo en Ajustes → Dispositivos.")
            }

            HStack(alignment: .lastTextBaseline, spacing: Espacio.e8) {
                CifraProtagonista(Formato.potencia(datos.powerWatts), tamano: 160)
                if case .targetPower(let objetivo) = hub.trainerTarget {
                    DatoMono("Objetivo", Formato.potencia(objetivo))
                }
            }

            HStack(alignment: .top, spacing: Espacio.e12) {
                DatoMono("Cadencia", Formato.cadencia(datos.cadenceRpm))
                DatoMono("Pulso", Formato.pulso(hub.heartRateBpm))
                DatoMono("Velocidad", Formato.velocidad(datos.speedKmh))
            }

            Spacer()
            minimizar
            Text("El rodaje libre y los entrenos llegan en la Fase 3.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
        .padding(Espacio.e12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paleta.fondo)
        .teclasDemo()
    }

    /// Prototipos de vista minimizada (F2.8) para elegir uno rodando.
    private var minimizar: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion("Minimizar · prototipos")
            HStack(spacing: Espacio.e3) {
                #if os(macOS)
                    Button("Ventana flotante") { abrirVentana(id: VentanaMini.flotante) }.buttonStyle(.secundario)
                    Button("Barra fina") { abrirVentana(id: VentanaMini.barra) }.buttonStyle(.secundario)
                #else
                    Button("Imagen en imagen") {
                        let entorno = entorno
                        pip.empezar {
                            AnyView(MiniRodaje(formato: .flotante).marca(entorno).environment(\.desplazable, false))
                        }
                    }
                    .buttonStyle(.secundario)
                    .disabled(!pip.disponible)
                    Button("Barra fina") {
                        entorno.rodajeEnBarra = true
                        cerrar()
                    }
                    .buttonStyle(.secundario)
                #endif
            }
            #if os(iOS)
                // La capa de vídeo tiene que estar en pantalla para la imagen en imagen.
                VistaCapa(capa: pip.capa).frame(width: 160, height: 90)
                    .overlay(Rectangle().strokeBorder(Paleta.filete, lineWidth: Grosor.filete))
            #endif
            Text("Con datos de ejemplo: un sweet spot que avanza solo; en modo demo el rodillo simulado lo sigue.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }
}
