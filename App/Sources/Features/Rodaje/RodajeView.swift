import SommetData
import SommetDesign
import SommetKit
import SwiftUI

/// Modo rodaje: preparar, rodar (potencia como cifra protagonista, perfil con «ESTÁS AQUÍ»,
/// siguiente intervalo, mandos) y terminar (resumen, guardar o descartar).
struct RodajeView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.dismiss) private var cerrar
    #if os(iOS)
        @State private var pip = ImagenEnImagen()
        @Environment(\.horizontalSizeClass) private var clase
        private var margen: CGFloat { clase == .compact ? Espacio.e4 : Espacio.e8 }
    #else
        private let margen = Espacio.e8
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e6) {
            HStack(alignment: .firstTextBaseline) {
                Text(entorno.rodaje?.nombre ?? "Rodaje").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    .lineLimit(1)
                Spacer(minLength: Espacio.e2)
                IndicadorDispositivos()
                #if os(iOS)
                    Button("Cerrar") { cerrar() }.buttonStyle(.secundario)
                #else
                    Button("Cerrar") { entorno.ventana = .app }.buttonStyle(.secundario)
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
        .padding(margen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paleta.fondo)
        .teclasDemo()
    }

    /// Prototipos de vista minimizada (F2.8).
    private var minimizar: some View {
        HStack(spacing: Espacio.e3) {
            Text("Minimizar").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            #if os(macOS)
                Button("Ventana flotante") { entorno.ventana = .mini(.flotante) }.buttonStyle(.secundario)
                Button("Barra fina") { entorno.ventana = .mini(.barra) }.buttonStyle(.secundario)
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
    @State private var oferta: OfertaCansado?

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
            } else if let ruta = rodaje.ruta {
                FilaFlexible {
                    DatoMono("Distancia", Formato.distancia(ruta.distancia))
                    DatoMono("Desnivel", Medida(valor: Formato.entero(ruta.desnivelPositivo), unidad: "m"))
                    DatoMono("FTP", Formato.potencia(rodaje.ftp))
                }
                PerfilEtapa(PerfilBarras(tramos: ruta.tramos(cada: 100), barras: 60), coloreado: .pendiente)
                    .frame(height: 96)
                Text(
                    rodaje.sesion.usaMarchas
                        ? "El rodillo sigue la pendiente de la ruta según avanzas. Cambias de marcha con + y −."
                        : "El rodillo sigue la pendiente de la ruta según avanzas. Para cambiar de marcha, elige una bici en Ajustes."
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                SelectorModoLibre(rodaje: rodaje)
            }
            if let oferta {
                VStack(alignment: .leading, spacing: Espacio.e3) {
                    Text(oferta.texto).estilo(.texto).foregroundStyle(Paleta.texto)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Espacio.e3) {
                        Button("Hacer Z2 60'") { entorno.empezarVersionSuave(oferta) }.buttonStyle(.primario)
                        Button("Seguir con lo previsto") { rodaje.empezar(comoVienes: .cansado) }
                            .buttonStyle(.secundario)
                        Spacer()
                        Button("Volver") { self.oferta = nil }.buttonStyle(.secundario)
                    }
                }
            } else {
                ComoVienesBotones(rodaje: rodaje, oferta: $oferta)
            }
        }
    }
}

/// «¿Cómo vienes?»: si vienes cansado a una sesión que no es suave, antes de empezar se ofrece la versión suave.
private struct ComoVienesBotones: View {
    @Environment(Entorno.self) private var entorno
    let rodaje: RodajeEnCurso
    @Binding var oferta: OfertaCansado?

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            Text("¿Cómo vienes?").estilo(.titulo).foregroundStyle(Paleta.texto)
            HStack(spacing: Espacio.e3) {
                ForEach(ComoVienes.allCases, id: \.self) { c in
                    Button(c.nombre) { contestar(c) }.buttonStyle(.primario)
                }
                Button("Empezar sin decir") { rodaje.empezar() }.buttonStyle(.secundario)
                Spacer()
                Button("Cambiar de entreno") { entorno.descartarRodaje() }.buttonStyle(.secundario)
            }
        }
    }

    private func contestar(_ c: ComoVienes) {
        if c == .cansado, let id = rodaje.workout?.id, let o = ReglasPlan.ofertaSiCansado(id) {
            oferta = o
        } else {
            rodaje.empezar(comoVienes: c)
        }
    }
}

/// Cómo rodar sin entreno: pendiente, vatios o mantener una zona, con su valor (F3.7).
private struct SelectorModoLibre: View {
    @Environment(Entorno.self) private var entorno
    let rodaje: RodajeEnCurso

    var body: some View {
        let modo = rodaje.sesion.modoLibre
        VStack(alignment: .leading, spacing: Espacio.e3) {
            SelectorOpciones(
                ModoLibre.Tipo.allCases.map { ($0, $0.nombre) },
                seleccion: Binding(get: { modo.tipo }, set: { cambiar(modo.con(tipo: $0, ftp: rodaje.ftp)) })
            )
            .frame(maxWidth: 560)
            HStack(spacing: Espacio.e3) {
                Button("−") { cambiar(modo.bajar()) }.buttonStyle(.secundario)
                Text(rodaje.sesion.textoLibre ?? "").estilo(.dato).foregroundStyle(Paleta.texto)
                Button("+") { cambiar(modo.subir()) }.buttonStyle(.secundario)
            }
            Text(modo.tipo.explicacion).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
            Text("Se graba todo, como en cualquier entreno.").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }

    private func cambiar(_ nuevo: ModoLibre) {
        rodaje.cambiarModoLibre(nuevo)
        entorno.preferencias.modoLibre = nuevo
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
            FilaFlexible(espacio: Espacio.e6, entreLineas: Espacio.e2) {
                if case .pausada(let motivo) = sesion.motor.estado {
                    Text(textoPausa(motivo)).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                }
                if let erg = sesion.erg {
                    Text("Intensidad \(erg.intensidadTexto)").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    if erg.protegiendo {
                        Text("Cadencia baja: objetivo rebajado").estilo(.etiqueta).foregroundStyle(Paleta.texto)
                    }
                }
                if let texto = sesion.textoLibre {
                    Text(texto).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                }
                if sesion.usaMarchas, let m = sesion.marchas {
                    Text("Marcha \(m.numero)/\(m.total) · \(m.descripcion)").estilo(.etiqueta)
                        .foregroundStyle(Paleta.texto)
                }
                if rodaje.ruta != nil {
                    Text("Pendiente \(Formato.pendiente(sesion.pendiente).texto)").estilo(.etiqueta)
                        .foregroundStyle(Paleta.texto)
                }
                if sesion.entrenoTerminado {
                    Text(
                        rodaje.ruta == nil
                            ? "Entreno completado · sigue o termina" : "Ruta completada · sigue o termina"
                    ).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                }
                if let queda = rodaje.silencioRestante {
                    Text("Avisos en silencio · \(Formato.duracion(queda))").estilo(.etiqueta)
                        .foregroundStyle(Paleta.textoSecundario)
                }
            }

            if let aviso = sesion.avisos.actual {
                Aviso(aviso.nivel == .alerta ? "Alerta · \(aviso.texto)" : aviso.texto)
            }

            PanelPrincipal(rodaje: rodaje)

            FilaFlexible {
                // Con ruta, la velocidad es la de la bici virtual (la que mueve por la ruta).
                DatoMono(
                    "Velocidad",
                    Formato.velocidad(rodaje.ruta == nil ? datos.speedKmh : rodaje.muestras.last?.velocidad))
                DatoMono("Tiempo", Medida(valor: Formato.duracion(sesion.motor.tiempoActivo), unidad: ""))
                DatoMono("Distancia", Formato.distancia(sesion.motor.distancia))
                if let ruta = rodaje.ruta, let queda = sesion.distanciaRestante {
                    DatoMono("Queda", Formato.distancia(queda))
                    DatoMono(
                        "Altitud",
                        Medida(valor: Formato.entero(ruta.altitud(en: sesion.motor.distancia)), unidad: "m"))
                }
            }

            if let ruta = rodaje.ruta {
                PerfilEtapa(
                    PerfilBarras(
                        tramos: ruta.tramos(cada: 100), barras: 60,
                        posicion: min(sesion.motor.distancia, ruta.distancia)),
                    coloreado: .pendiente
                )
                .frame(height: 110)
            }

            if let w = rodaje.workout {
                if let p = sesion.progreso {
                    let ahora = DatoMono("Ahora", Medida(valor: p.segment.summary, unidad: ""))
                    let queda = DatoMono("Queda", Medida(valor: Formato.duracion(p.secondsLeftInSegment), unidad: ""))
                    let entreno = DatoMono(
                        "Entreno", Medida(valor: Formato.duracion(p.secondsLeftInWorkout), unidad: ""))
                    let siguiente = p.next.map { s in
                        let g = sesion.guia(s)
                        return DatoMono(
                            "Siguiente",
                            Medida(
                                valor: ([s.summary, g.textoVatios, CadenceGuide.text(g.rangoCadencia)]
                                    + [g.zonaPulso].compactMap { $0 }).joined(separator: " · "),
                                unidad: ""))
                    }
                    // En estrecho: lo del tramo en una fila y «Siguiente» debajo, entero.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Espacio.e6) {
                            ahora
                            queda
                            siguiente
                            entreno
                        }
                        .fixedSize()
                        VStack(alignment: .leading, spacing: Espacio.e4) {
                            FilaFlexible(espacio: Espacio.e6) {
                                ahora
                                queda
                                entreno
                            }
                            siguiente
                        }
                    }
                }
                PerfilEtapa(
                    PerfilBarras(
                        tramos: w.tramos, barras: 60, posicion: min(sesion.tiempoEntreno, Double(w.durationSeconds))),
                    coloreado: .zonasPotencia(limites: rodaje.limitesPotencia)
                )
                .frame(height: 110)
            }

            if let libre = sesion.libre {
                // Rodaje libre: se puede cambiar de modo sin parar; el valor se mueve con los mandos.
                SelectorOpciones(
                    ModoLibre.Tipo.allCases.map { ($0, $0.nombre) },
                    seleccion: Binding(
                        get: { libre.tipo },
                        set: {
                            rodaje.cambiarTipoLibre($0)
                            entorno.preferencias.modoLibre = rodaje.sesion.modoLibre
                        })
                )
                .frame(maxWidth: 560)
            }

            // En estrecho, los mandos en dos filas para que no se aplasten.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Espacio.e3) {
                    mandos(sesion)
                    Spacer()
                    Button("Terminar") { rodaje.terminar() }.buttonStyle(.primario)
                }
                VStack(alignment: .leading, spacing: Espacio.e3) {
                    HStack(spacing: Espacio.e3) {
                        botonPausa(sesion)
                        if rodaje.workout != nil {
                            Button("Saltar (B)") { rodaje.accion(.saltarIntervalo) }.buttonStyle(.secundario)
                            botonSilencio
                        }
                    }
                    HStack(spacing: Espacio.e3) {
                        if rodaje.workout != nil {
                            Button("−5 %") { rodaje.accion(.intensidadMenos) }.buttonStyle(.secundario)
                            Button("+5 %") { rodaje.accion(.intensidadMas) }.buttonStyle(.secundario)
                        }
                        Button("Terminar") { rodaje.terminar() }.buttonStyle(.primario)
                    }
                }
            }
        }
    }

    @ViewBuilder private func mandos(_ sesion: SesionEntreno) -> some View {
        botonPausa(sesion)
        if rodaje.workout != nil {
            Button("Saltar (B)") { rodaje.accion(.saltarIntervalo) }.buttonStyle(.secundario)
            Button("−5 %") { rodaje.accion(.intensidadMenos) }.buttonStyle(.secundario)
            Button("+5 %") { rodaje.accion(.intensidadMas) }.buttonStyle(.secundario)
            botonSilencio
        }
    }

    private func botonPausa(_ sesion: SesionEntreno) -> some View {
        Button(sesion.motor.estado == .rodando ? "Pausa (A)" : "Seguir (A)") { rodaje.accion(.pausa) }
            .buttonStyle(.secundario)
    }

    private var botonSilencio: some View {
        Button(rodaje.silencioRestante == nil ? "Silenciar" : "Quitar silencio") { rodaje.accion(.silenciarAvisos) }
            .buttonStyle(.secundario)
    }

    private func textoPausa(_ motivo: MotorSesion.MotivoPausa) -> String {
        switch motivo {
        case .manual: "En pausa"
        case .automatica: "En pausa · pedalea para seguir"
        case .sinRodillo: "En pausa · sin rodillo"
        }
    }
}

/// Lo que más se mira al rodar, en grande: vatios, pulso y cadencia, cada uno con su ideal.
/// En ancho, tres columnas; en estrecho (iPhone en vertical), una debajo de otra.
private struct PanelPrincipal: View {
    @Environment(Entorno.self) private var entorno
    let rodaje: RodajeEnCurso

    var body: some View {
        let sesion = rodaje.sesion
        let datos = entorno.hub.bikeData
        let guia = sesion.guia
        var objetivo: Int? = nil
        if case .vatios(let w) = sesion.objetivoActual { objetivo = w }
        let potencia = PanelRodaje.potencia(datos.powerWatts, objetivo: objetivo)
        let pulso = PanelRodaje.pulso(
            entorno.hub.heartRateBpm, fcMax: rodaje.fcMax, limites: rodaje.limitesPulso, guia: guia)
        let cadencia = PanelRodaje.cadencia(datos.cadenceRpm, guia: guia)
        return ViewThatFits(in: .horizontal) {
            // En columnas, la fila del valor tiene el mismo alto en las tres para alinear «Ideal».
            HStack(alignment: .top, spacing: Espacio.e6) {
                DatoRodaje("Vatios", potencia, protagonista: true, tamano: 140, alto: 150).frame(minWidth: 300)
                Filete(vertical: true)
                DatoRodaje("Pulso", pulso, alto: 150).frame(minWidth: 260)
                Filete(vertical: true)
                DatoRodaje("Cadencia", cadencia, alto: 150).frame(minWidth: 260)
            }
            .fixedSize(horizontal: false, vertical: true)
            // iPhone en vertical: la cifra protagonista y, debajo, pulso y cadencia con su estado (F5.4).
            VStack(alignment: .leading, spacing: Espacio.e4) {
                DatoRodaje("Vatios", potencia, protagonista: true, tamano: 120)
                Filete()
                FilaFlexible(espacio: Espacio.e6) {
                    datoCompacto("Pulso", pulso)
                    datoCompacto("Cadencia", cadencia)
                }
            }
        }
    }

    /// Un dato pequeño con su estado («Pulso · Z1 · por debajo»), para el rodaje compacto.
    private func datoCompacto(_ etiqueta: String, _ l: PanelRodaje.Lectura) -> some View {
        let partes = [etiqueta, l.detalle, l.estado.texto?.lowercased()].compactMap { $0 }
        return DatoMono(partes.joined(separator: " · "), Medida(valor: l.valor, unidad: l.unidad))
    }
}

/// Tras un test de FTP: la estimación y «Usar» o «Mantener». Nada cambia sin confirmar.
private struct PropuestaFTP: View {
    @Environment(Entorno.self) private var entorno
    let resultado: ResultadoTestFTP
    @State private var decidido: String?

    var body: some View {
        Tarjeta {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                Text("Test de FTP").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Text(resultado.texto).estilo(.texto).foregroundStyle(Paleta.texto)
                if let aviso = resultado.aviso {
                    Text(aviso).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
                if let decidido {
                    Text(decidido).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                } else if resultado.proponeCambio, let nuevo = resultado.estimado {
                    HStack(spacing: Espacio.e3) {
                        Button("Usar \(nuevo) W") {
                            entorno.usarFTP(nuevo)
                            decidido = "FTP cambiado a \(nuevo) W"
                        }
                        .buttonStyle(.primario)
                        Button("Mantener \(resultado.ftpActual) W") {
                            decidido = "Mantienes \(resultado.ftpActual) W"
                        }
                        .buttonStyle(.secundario)
                    }
                }
            }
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
            if let test = rodaje.workout?.ftpTest {
                PropuestaFTP(
                    resultado: ResultadoTestFTP(
                        test: test, potencias: rodaje.muestras.map(\.potencia), ftpActual: rodaje.ftp))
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
