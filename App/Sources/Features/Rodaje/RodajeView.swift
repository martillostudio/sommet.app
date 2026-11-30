import SommetDesign
import SommetKit
import SwiftUI

/// Modo rodaje: la cifra protagonista es la potencia. El rodaje y los entrenos llegan en la Fase 3;
/// de momento enseña los datos en vivo de los dispositivos.
struct RodajeView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.dismiss) private var cerrar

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
            Text("El rodaje libre y los entrenos llegan en la Fase 3.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
        .padding(Espacio.e12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paleta.fondo)
        .teclasDemo()
    }
}
