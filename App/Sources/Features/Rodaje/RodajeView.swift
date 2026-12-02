import SommetData
import SommetDesign
import SommetKit
import SwiftUI

/// Modo rodaje: preparar, rodar (potencia como cifra protagonista, perfil con «ESTÁS AQUÍ»,
/// siguiente intervalo, mandos) y terminar (resumen, guardar o descartar).
struct RodajeView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.dismiss) private var cerrar
    #if os(macOS)
        @Environment(\.openWindow) private var abrirVentana
    #else
        @State private var pip = ImagenEnImagen()
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e6) {
            HStack(alignment: .firstTextBaseline) {
                Text(entorno.rodaje?.nombre ?? "Rodaje").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Spacer()
                IndicadorDispositivos()
                #if os(iOS)
                    Button("Cerrar") { cerrar() }.buttonStyle(.secundario)
                #endif
            }
            if !entorno.hub.trainerAvailable {
                Aviso(entorno.hub.message ?? "Conecta el rodillo en Ajustes → Dispositivos.")
            }

            if let rodaje = entorno.rodaje {
                switch rodaje.fase {
                case .preparada: Preparada(rodaje: rodaje)
                case .rodando: Rodando(rodaje: rodaje)
                case .terminada(let resumen): Terminada(rodaje: rodaje, resumen: resumen)
                }
            } else {
                SinSesion()
            }

            Spacer(minLength: 0)
            minimizar
        }
        .padding(Espacio.e8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paleta.fondo)
        .teclasDemo()
    }

    /// Prototipos de vista minimizada (F2.8).
    private var minimizar: some View {
        HStack(spacing: Espacio.e3) {
            Text("Minimizar").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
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
                VistaCapa(capa: pip.capa).frame(width: 64, height: 36)
            #endif
        }
    }
}

/// Sin sesión: datos en vivo y cómo empezar.
private struct SinSesion: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let datos = entorno.hub.bikeData
        VStack(alignment: .leading, spacing: Espacio.e6) {
            CifraProtagonista(Formato.potencia(datos.powerWatts), tamano: 120)
            HStack(alignment: .top, spacing: Espacio.e12) {
                DatoMono("Cadencia", Formato.cadencia(datos.cadenceRpm))
                DatoMono("Pulso", Formato.pulso(entorno.hub.heartRateBpm))
                DatoMono("Velocidad", Formato.velocidad(datos.speedKmh))
            }
            Text("Elige un entreno en Entrenar o empieza un rodaje libre.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            Button("Rodaje libre") { entorno.prepararRodaje(nil) }.buttonStyle(.secundario)
        }
    }
}

/// Antes de empezar: el entreno, su perfil y «Empezar».
private struct Preparada: View {
    @Environment(Entorno.self) private var entorno
    let rodaje: RodajeEnCurso

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e6) {
            Text(rodaje.nombre).estilo(.titulo).foregroundStyle(Paleta.texto)
            if let w = rodaje.workout {
                HStack(spacing: Espacio.e8) {
                    DatoMono("Duración", Medida(valor: "\(w.durationSeconds / 60)", unidad: "min"))
                    DatoMono("FTP", Formato.potencia(rodaje.ftp))
                    if w.ftpTest == nil { DatoMono("TSS", Medida(valor: "\(Int(w.tss.rounded()))", unidad: "")) }
                }
                PerfilEtapa(
                    PerfilBarras(tramos: w.tramos, barras: 60),
                    coloreado: .zonasPotencia(limites: rodaje.limitesPotencia)
                )
                .frame(height: 96)
                Text(w.summary).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Sin entreno: el rodillo va en llano y se graba todo.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
            VStack(alignment: .leading, spacing: Espacio.e3) {
                Text("¿Cómo vienes?").estilo(.titulo).foregroundStyle(Paleta.texto)
                HStack(spacing: Espacio.e3) {
                    ForEach(ComoVienes.allCases, id: \.self) { c in
                        Button(c.nombre) { rodaje.empezar(comoVienes: c) }.buttonStyle(.primario)
                    }
                    Button("Empezar sin decir") { rodaje.empezar() }.buttonStyle(.secundario)
                    Spacer()
                    Button("Cambiar de entreno") { entorno.descartarRodaje() }.buttonStyle(.secundario)
                }
            }
        }
    }
}

/// Rodando.
private struct Rodando: View {
    @Environment(Entorno.self) private var entorno
    let rodaje: RodajeEnCurso

    var body: some View {
        let sesion = rodaje.sesion
        let datos = entorno.hub.bikeData
        VStack(alignment: .leading, spacing: Espacio.e6) {
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e6) {
                if case .pausada(let motivo) = sesion.motor.estado {
                    Text(textoPausa(motivo)).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                }
                if let erg = sesion.erg {
                    Text("Intensidad \(erg.intensidadTexto)").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    if erg.protegiendo {
                        Text("Cadencia baja: objetivo rebajado").estilo(.etiqueta).foregroundStyle(Paleta.texto)
                    }
                }
                if sesion.entrenoTerminado {
                    Text("Entreno completado · sigue o termina").estilo(.etiqueta).foregroundStyle(Paleta.texto)
                }
                if let queda = rodaje.silencioRestante {
                    Text("Avisos en silencio · \(Formato.duracion(queda))").estilo(.etiqueta)
                        .foregroundStyle(Paleta.textoSecundario)
                }
            }

            if let aviso = sesion.avisos.actual {
                Aviso(aviso.nivel == .alerta ? "Alerta · \(aviso.texto)" : aviso.texto)
            }

            HStack(alignment: .lastTextBaseline, spacing: Espacio.e8) {
                CifraProtagonista(Formato.potencia(datos.powerWatts), tamano: 160)
                if case .vatios(let w) = sesion.objetivoActual {
                    DatoMono("Objetivo", Formato.potencia(w))
                }
            }

            HStack(alignment: .top, spacing: Espacio.e12) {
                VStack(alignment: .leading, spacing: Espacio.e1) {
                    DatoMono("Cadencia", Formato.cadencia(datos.cadenceRpm))
                    if let guia = sesion.guia {
                        Text(guia.textoCadencia).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    }
                }
                VStack(alignment: .leading, spacing: Espacio.e1) {
                    DatoMono("Pulso", Formato.pulso(entorno.hub.heartRateBpm))
                    if let pulso = sesion.guia?.textoPulso {
                        Text(pulso).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    }
                }
                DatoMono("Velocidad", Formato.velocidad(datos.speedKmh))
                DatoMono("Tiempo", Medida(valor: Formato.duracion(sesion.motor.tiempoActivo), unidad: ""))
                DatoMono("Distancia", Formato.distancia(sesion.motor.distancia))
            }

            if let w = rodaje.workout {
                if let p = sesion.progreso {
                    HStack(spacing: Espacio.e6) {
                        DatoMono("Ahora", Medida(valor: p.segment.summary, unidad: ""))
                        DatoMono("Queda", Medida(valor: Formato.duracion(p.secondsLeftInSegment), unidad: ""))
                        if let siguiente = p.next {
                            let g = sesion.guia(siguiente)
                            DatoMono(
                                "Siguiente",
                                Medida(
                                    valor: ([siguiente.summary, g.textoVatios, CadenceGuide.text(g.rangoCadencia)]
                                        + [g.zonaPulso].compactMap { $0 }).joined(separator: " · "),
                                    unidad: ""))
                        }
                        DatoMono("Entreno", Medida(valor: Formato.duracion(p.secondsLeftInWorkout), unidad: ""))
                    }
                }
                PerfilEtapa(
                    PerfilBarras(
                        tramos: w.tramos, barras: 60, posicion: min(sesion.tiempoEntreno, Double(w.durationSeconds))),
                    coloreado: .zonasPotencia(limites: rodaje.limitesPotencia)
                )
                .frame(height: 110)
            }

            HStack(spacing: Espacio.e3) {
                Button(sesion.motor.estado == .rodando ? "Pausa (A)" : "Seguir (A)") { rodaje.accion(.pausa) }
                    .buttonStyle(.secundario)
                if rodaje.workout != nil {
                    Button("Saltar (B)") { rodaje.accion(.saltarIntervalo) }.buttonStyle(.secundario)
                    Button("−5 %") { rodaje.accion(.intensidadMenos) }.buttonStyle(.secundario)
                    Button("+5 %") { rodaje.accion(.intensidadMas) }.buttonStyle(.secundario)
                    Button(rodaje.silencioRestante == nil ? "Silenciar avisos" : "Quitar silencio") {
                        rodaje.accion(.silenciarAvisos)
                    }
                    .buttonStyle(.secundario)
                }
                Spacer()
                Button("Terminar") { rodaje.terminar() }.buttonStyle(.primario)
            }
        }
    }

    private func textoPausa(_ motivo: MotorSesion.MotivoPausa) -> String {
        switch motivo {
        case .manual: "En pausa"
        case .automatica: "En pausa · pedalea para seguir"
        case .sinRodillo: "En pausa · sin rodillo"
        }
    }
}

/// Terminada: resumen, perfil hecho, esfuerzo, notas y guardar o descartar.
private struct Terminada: View {
    @Environment(Entorno.self) private var entorno
    let rodaje: RodajeEnCurso
    let resumen: ResumenSesion
    @State private var esfuerzo = 0
    @State private var notas = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e6) {
            Text("Hecho").estilo(.titulo).foregroundStyle(Paleta.texto)
            HStack(alignment: .lastTextBaseline, spacing: Espacio.e8) {
                CifraProtagonista(
                    Medida(valor: resumen.tss.map { Formato.entero($0) } ?? "—", unidad: "TSS"), tamano: 96)
                DatoMono("Tiempo", Medida(valor: Formato.duracion(Double(resumen.segundos)), unidad: ""))
                DatoMono("Distancia", Formato.distancia(resumen.distancia))
            }
            HStack(spacing: Espacio.e8) {
                DatoMono("Media", Formato.potencia(resumen.potenciaMedia))
                DatoMono("NP", Formato.potencia(resumen.potenciaNormalizada.map { Int($0.rounded()) }))
                DatoMono("Trabajo", Formato.energia(resumen.kilojulios))
                DatoMono("Pulso", Formato.pulso(resumen.pulsoMedio))
            }
            let fuera = rodaje.sesion.avisos.fueraDeZona.filas
            if rodaje.workout != nil {
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    Text("Fuera de zona").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    if fuera.isEmpty {
                        Text("Todo el entreno dentro de lo que pedía.").estilo(.texto).foregroundStyle(Paleta.texto)
                    } else {
                        HStack(spacing: Espacio.e8) {
                            ForEach(fuera, id: \.etiqueta) { fila in
                                DatoMono(fila.etiqueta, Medida(valor: Formato.duracion(fila.segundos), unidad: ""))
                            }
                        }
                    }
                }
            }
            if rodaje.ftp > 0, !rodaje.muestras.isEmpty {
                let tramos = rodaje.muestras.map {
                    Tramo(longitud: 1, valor: Double($0.potencia ?? 0) / Double(rodaje.ftp))
                }
                PerfilEtapa(
                    PerfilBarras(tramos: tramos, barras: 60), coloreado: .zonasPotencia(limites: rodaje.limitesPotencia)
                )
                .frame(height: 80)
            }
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("Esfuerzo (1 muy fácil · 10 al límite)").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                SelectorOpciones([(0, "—")] + (1...10).map { ($0, "\($0)") }, seleccion: $esfuerzo)
                    .frame(maxWidth: 560)
            }
            CampoTexto("Notas", texto: $notas, ayuda: "Opcional")
            HStack(spacing: Espacio.e3) {
                Button("Guardar") { entorno.guardarRodaje(esfuerzo: esfuerzo == 0 ? nil : esfuerzo, notas: notas) }
                    .buttonStyle(.primario)
                Button("Descartar") { entorno.descartarRodaje() }.buttonStyle(.secundario)
            }
        }
    }
}
