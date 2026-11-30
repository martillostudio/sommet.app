import SommetDesign
import SommetKit
import SwiftUI

/// Formatos de la vista minimizada que se prueban en F2.8.
enum FormatoMini {
    /// Ventana pequeña siempre encima (Mac) o imagen en imagen (iPad/iPhone): 16:9.
    case flotante
    /// Tira fina.
    case barra
}

/// Lo esencial del rodaje en poco sitio: potencia y objetivo, cadencia, pulso, lo que queda
/// del tramo y el perfil. La única señal es la barra de «ahora» del perfil.
struct MiniRodaje: View {
    @Environment(Entorno.self) private var entorno
    let formato: FormatoMini

    var body: some View {
        let hub = entorno.hub
        let entreno = entorno.entrenoDeEjemplo
        let datos = hub.bikeData
        Group {
            switch formato {
            case .flotante: flotante(datos: datos, hub: hub, entreno: entreno)
            case .barra: barra(datos: datos, hub: hub, entreno: entreno)
            }
        }
        .background(Paleta.fondo)
        .onAppear { entreno.empezar() }
    }

    private func flotante(datos: IndoorBikeData, hub: DeviceHub, entreno: EntrenoDeEjemplo) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            HStack(spacing: Espacio.e2) {
                Text(tramo(entreno)).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                Spacer()
                Text(Formato.duracion(entreno.posicion.quedaEnTramo)).estilo(.dato).foregroundStyle(Paleta.texto)
            }
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e2) {
                CifraProtagonista(Formato.potencia(datos.powerWatts), tamano: 56)
                if let objetivo = entreno.objetivo {
                    Text("/ \(objetivo)").estilo(.dato).foregroundStyle(Paleta.textoSecundario)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: Espacio.e1) {
                    dato(Formato.cadencia(datos.cadenceRpm))
                    dato(Formato.pulso(hub.heartRateBpm))
                }
            }
            PerfilEtapa(
                entreno.barras, coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas), compacto: true
            )
            .frame(height: 22)
        }
        .padding(Espacio.e3)
        .frame(width: 320, height: 180)
    }

    private func barra(datos: IndoorBikeData, hub: DeviceHub, entreno: EntrenoDeEjemplo) -> some View {
        HStack(spacing: Espacio.e4) {
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e1) {
                Text(Formato.potencia(datos.powerWatts).valor).estilo(.dato).foregroundStyle(Paleta.texto)
                Text(entreno.objetivo.map { "/ \($0) W" } ?? "W").estilo(.unidad).foregroundStyle(
                    Paleta.textoSecundario)
            }
            dato(Formato.cadencia(datos.cadenceRpm))
            dato(Formato.pulso(hub.heartRateBpm))
            Text(Formato.duracion(entreno.posicion.quedaEnTramo)).estilo(.dato).foregroundStyle(Paleta.texto)
            PerfilEtapa(entreno.barras, coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas), compacto: true)
                .frame(height: 18)
        }
        .padding(.horizontal, Espacio.e4)
        .frame(height: 44)
        .frame(minWidth: 560)
    }

    private func dato(_ m: Medida) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Espacio.e1) {
            Text(m.valor).estilo(.dato).font(EstiloTexto.dato.font).foregroundStyle(Paleta.texto)
            Text(m.unidad).estilo(.unidad).foregroundStyle(Paleta.textoSecundario)
        }
    }

    private func tramo(_ entreno: EntrenoDeEjemplo) -> String {
        guard let i = entreno.posicion.indice else { return "Terminado" }
        return "Tramo \(i + 1)/\(entreno.tramos.count) · ejemplo"
    }
}
