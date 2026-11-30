import SommetDesign
import SommetKit
import SwiftUI

/// ¿Qué toca hoy y estoy listo?
struct HoyView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje

    var body: some View {
        Pantalla("Hoy") {
            let w = Ejemplos.workout
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("Entreno de hoy · ejemplo").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Medida(valor: "\(w.durationSeconds / 60)", unidad: "min"))
            }

            Tarjeta {
                VStack(alignment: .leading, spacing: Espacio.e4) {
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        Text(w.name).estilo(.titulo).foregroundStyle(Paleta.texto)
                        Text("\(w.shortDescription) · TSS \(Int(w.tss.rounded()))")
                            .estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    }
                    PerfilEtapa(
                        PerfilBarras(tramos: Ejemplos.entreno, barras: 48),
                        coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas)
                    )
                    .frame(height: 72)
                    Text("El plan del día llega en la Fase 4.")
                        .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Dispositivos")
                if entorno.hub.devices.isEmpty {
                    Aviso("Aún no hay dispositivos. Emparéjalos en Ajustes → Dispositivos.")
                }
                ForEach(entorno.hub.devices) { d in
                    HStack {
                        Text(d.name).estilo(.texto).foregroundStyle(Paleta.texto)
                        Spacer()
                        EstadoDispositivo(d.kind, estado: d.status, bateria: d.batteryPercent)
                    }
                }
            }

            Button("Empezar") { abrirRodaje() }
                .buttonStyle(.primario)
        }
    }
}
