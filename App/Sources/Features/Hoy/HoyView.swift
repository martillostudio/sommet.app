import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

/// ¿Qué toca hoy y estoy listo?
struct HoyView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje
    @Query private var perfiles: [Perfil]

    var body: some View {
        let plan = entorno.planDeHoy
        Pantalla("Hoy") {
            ForEach(entorno.sesionesAMedias, id: \.url) { sesion in
                SesionAMedias(sesion: sesion)
            }

            if let plan {
                Text("Semana \(plan.week.number) · \(plan.week.block) · \(plan.week.focus)")
                    .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                if let sesion = plan.session {
                    SesionDelPlan(sesion: sesion, perfil: perfiles.first, empezar: empezar)
                } else {
                    VStack(alignment: .leading, spacing: Espacio.e2) {
                        Text("Hoy descansas").estilo(.titulo).foregroundStyle(Paleta.texto)
                        if let siguiente = plan.next {
                            Text(
                                "Lo siguiente: \(siguiente.workout?.name ?? siguiente.note) el \(siguiente.day.lowercased())."
                            )
                            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        }
                    }
                }
            } else {
                Aviso("Aún no sabemos en qué semana del plan estás. Elígela en Plan.")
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
        }
    }

    private func empezar(_ w: Workout) {
        entorno.prepararRodaje(w)
        abrirRodaje()
    }
}

/// El entreno que toca: duración, perfil, vatios con tu FTP, cadencias y «Empezar».
private struct SesionDelPlan: View {
    let sesion: PlanSession
    let perfil: Perfil?
    let empezar: (Workout) -> Void

    var body: some View {
        if let w = sesion.workout {
            let ftp = perfil?.ftp ?? 185
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("Entreno de hoy").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Medida(valor: "\(w.durationSeconds / 60)", unidad: "min"))
            }
            Tarjeta {
                VStack(alignment: .leading, spacing: Espacio.e4) {
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        Text(w.name).estilo(.titulo).foregroundStyle(Paleta.texto)
                        Text(
                            "\(w.shortDescription)\(w.ftpTest == nil ? " · TSS \(Int(w.tss.rounded()))" : "") · FTP \(ftp) W"
                        )
                        .estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    }
                    PerfilEtapa(
                        PerfilBarras(tramos: w.tramos, barras: 48),
                        coloreado: .zonasPotencia(
                            limites: perfil?.limitesZonasPotencia ?? [0.55, 0.75, 0.90, 1.05, 1.20, 1.50])
                    )
                    .frame(height: 72)
                    Text(w.summary).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        .fixedSize(horizontal: false, vertical: true)
                    if !sesion.note.isEmpty {
                        Text(sesion.note).estilo(.texto).foregroundStyle(Paleta.texto)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        ForEach(w.segments) { s in
                            Text(Self.linea(w, s, ftp: ftp, perfil: perfil)).estilo(.dato).foregroundStyle(
                                Paleta.textoSecundario)
                        }
                    }
                }
            }
            Button("Empezar") { empezar(w) }.buttonStyle(.primario)
        } else {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("Salida en exterior").estilo(.titulo).foregroundStyle(Paleta.texto)
                Text(sesion.note).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
        }
    }

    /// «10' · 154 W · Z3 130–148 ppm · ideal 90 (85–95 rpm)».
    static func linea(_ w: Workout, _ s: WorkoutSegment, ftp: Int, perfil: Perfil?) -> String {
        let d = s.durationSeconds % 60 == 0 ? "\(s.durationSeconds / 60)'" : "\(s.durationSeconds) s"
        let g = w.guia(
            s.id, ftp: ftp, fcMax: perfil?.fcMax, limitesPulso: perfil?.limitesZonasPulso ?? [0.60, 0.70, 0.80, 0.90])
        let pulso = g.textoPulso.map { [$0] } ?? []
        return ([d, g.textoVatios] + pulso + [g.textoCadencia]).joined(separator: " · ")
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
