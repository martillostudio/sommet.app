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
        let hoy = Date.now
        let plan = entorno.planActivo
        let semana = plan?.semana(en: hoy)
        Pantalla("Hoy") {
            ForEach(entorno.sesionesAMedias, id: \.url) { sesion in
                SesionAMedias(sesion: sesion)
            }

            if let plan, let semana {
                Text("Semana \(semana.numero) · \(semana.titulo) · \(semana.foco)")
                    .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                // Lo que han cambiado las reglas hoy, con su porqué.
                ForEach(
                    Array(
                        semana.ajustes.filter { Self.esDeHoy($0, hoy) }.map(\.texto).enumerated()), id: \.offset
                ) { _, texto in
                    Aviso(texto)
                }
                if let sesion = plan.sesion(en: hoy), !sesion.estaHecha {
                    SesionDelPlan(sesion: sesion, perfil: perfiles.first, empezar: empezar)
                } else {
                    VStack(alignment: .leading, spacing: Espacio.e2) {
                        if let hecha = plan.sesion(en: hoy) {
                            Text("Hecho: \(hecha.workout?.name ?? hecha.nota)").estilo(.titulo)
                                .foregroundStyle(Paleta.texto)
                        } else {
                            Text("Hoy descansas").estilo(.titulo).foregroundStyle(Paleta.texto)
                        }
                        if let siguiente = plan.siguiente(despuesDe: hoy) {
                            Text(
                                "Lo siguiente: \(siguiente.workout?.name ?? siguiente.nota) el \(siguiente.fecha.formatted(.dateTime.weekday(.wide)))."
                            )
                            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        }
                    }
                    // Adelantar: al hacerla hoy cuenta como hecha y su día queda libre.
                    if let adelantable = plan.adelantable(hoy: hoy), let w = adelantable.workout {
                        Button("Hacerlo hoy") { empezar(w) }.buttonStyle(.secundario)
                    }
                }
            } else if plan != nil {
                Aviso("El plan aún no ha empezado. Mira en Plan cuándo empieza.")
            } else {
                Aviso("Aún no sabemos en qué semana del plan estás. Elígela en Plan.")
            }

            if let hoy = entorno.forma.last {
                FormaHoy(hoy: hoy, haceUnaSemana: entorno.forma.dropLast(7).last)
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

    /// Un ajuste que toca a hoy (o que no tiene día, como revisar el FTP).
    static func esDeHoy(_ a: AjustePlan, _ hoy: Date) -> Bool {
        let cal = Calendar.current
        switch a.cambio {
        case .cambiar(let f, _, _), .quitar(let f, _), .ofrecer(let f, _, _): return cal.isDate(f, inSameDayAs: hoy)
        case .mover(let de, let a, _): return cal.isDate(de, inSameDayAs: hoy) || cal.isDate(a, inSameDayAs: hoy)
        case .revisarFTP: return true
        }
    }

    private func empezar(_ w: Workout) {
        entorno.prepararRodaje(w)
        abrirRodaje()
    }
}

/// Forma, fatiga y equilibrio de hoy, con cómo han cambiado en la última semana.
private struct FormaHoy: View {
    let hoy: DiaForma
    let haceUnaSemana: DiaForma?

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion("Forma")
            FilaFlexible {
                dato("Forma · CTL", hoy.ctl, antes: haceUnaSemana?.ctl)
                dato("Fatiga · ATL", hoy.atl, antes: haceUnaSemana?.atl)
                dato("Equilibrio · TSB", hoy.tsb, antes: haceUnaSemana?.tsb)
                VStack(alignment: .leading, spacing: Espacio.e1) {
                    Text("Estado").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    Text(hoy.estado.nombre).estilo(.dato).foregroundStyle(Paleta.texto)
                }
            }
            Text(hoy.estado.explicacion).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }

    private func dato(_ etiqueta: String, _ valor: Double, antes: Double?) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e1) {
            DatoMono(etiqueta, Medida(valor: Formato.entero(valor), unidad: ""))
            if let antes {
                Text("\(Formato.conSigno(valor - antes)) en 7 días").estilo(.etiqueta)
                    .foregroundStyle(Paleta.textoTerciario)
            }
        }
    }
}

/// El entreno que toca: duración, perfil, vatios con tu FTP, cadencias y «Empezar».
private struct SesionDelPlan: View {
    let sesion: SesionDelDia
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
                    if !sesion.nota.isEmpty {
                        Text(sesion.nota).estilo(.texto).foregroundStyle(Paleta.texto)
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
                Text(sesion.nota).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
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
