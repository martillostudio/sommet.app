import SommetDesign
import SommetKit
import SwiftUI

/// ¿Qué toca hoy y estoy listo?
struct HoyView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje

    var body: some View {
        Pantalla("Hoy") {
            ForEach(entorno.sesionesAMedias, id: \.url) { sesion in
                SesionAMedias(sesion: sesion)
            }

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

            Button("Empezar") {
                entorno.prepararRodaje(Ejemplos.workout)
                abrirRodaje()
            }
            .buttonStyle(.primario)
        }
    }
}

/// Una sesión que se quedó a medias (la app se cerró rodando): conservarla o descartarla.
struct SesionAMedias: View {
    @Environment(Entorno.self) private var entorno
    let sesion: SesionGrabada

    var body: some View {
        Tarjeta {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                Text("Sesión a medias").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Text(sesion.cabecera.nombre).estilo(.titulo).foregroundStyle(Paleta.texto)
                Text(
                    "\(sesion.cabecera.inicio.formatted(date: .abbreviated, time: .shortened)) · "
                        + "\(Formato.duracion(Double(sesion.muestras.count))) grabados · "
                        + Formato.distancia(sesion.muestras.last?.distancia).texto
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                Text("La app se cerró mientras rodabas. Lo grabado está a salvo.")
                    .estilo(.texto).foregroundStyle(Paleta.texto)
                HStack(spacing: Espacio.e3) {
                    Button("Conservar") { entorno.conservar(sesion) }.buttonStyle(.primario)
                    Button("Descartar") { entorno.descartar(sesion) }.buttonStyle(.secundario)
                }
            }
        }
    }
}
