import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

/// ¿Está todo configurado?
struct AjustesView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.modelContext) private var context
    @Query private var perfiles: [Perfil]
    @State private var perfil = EdicionPerfil()
    @State private var galeria = false

    var body: some View {
        @Bindable var preferencias = entorno.preferencias
        Pantalla("Ajustes") {
            seccion("Dispositivos") { DispositivosAjustes() }

            seccion("Perfil") {
                FormularioPerfil(modelo: perfil)
                HStack(spacing: Espacio.e3) {
                    Button("Guardar perfil") { perfil.guardar(en: context) }.buttonStyle(.primario)
                    if perfil.guardado {
                        Text("Guardado").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    }
                }
            }

            if let p = perfiles.first {
                seccion("Zonas") { ZonasAjustes(perfil: p) }
            }

            seccion("Bici") { BiciAjustes() }

            seccion("Marchas virtuales") { MarchasAjustes() }

            seccion("Subir sesiones") { ConexionesView() }

            seccion("Importar de taylor-zwift") { ImportarTaylorView() }

            seccion("Copia de seguridad") { CopiaSeguridadView() }

            seccion("Botones de los mandos") { BotonesAjustes() }

            seccion("Avisos") { AvisosAjustes() }

            seccion("Apariencia") {
                FilaAjuste("Tema") {
                    SelectorOpciones(Tema.allCases.map { ($0, $0.nombre) }, seleccion: $preferencias.tema)
                        .frame(maxWidth: 360)
                }
                FilaAjuste("Color de la señal", detalle: "Va con la estación; puedes fijarla.") {
                    SelectorOpciones(
                        [(Estacion?.none, "Auto")] + Estacion.allCases.map { (Optional($0), $0.senal) },
                        seleccion: $preferencias.estacionFijada
                    )
                    .frame(maxWidth: 420)
                }
            }

            seccion("Modo demo") {
                FilaAjuste(
                    "Dispositivos simulados",
                    detalle: "Rodillo, banda y mandos de mentira. El teclado hace de mandos: + − A B Y Z y flechas."
                ) {
                    Interruptor(Binding(get: { entorno.modoDemo }, set: { entorno.cambiarModoDemo($0) }))
                }
            }

            seccion("Acerca de") {
                FilaAjuste("Versión") {
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                        .estilo(.dato).foregroundStyle(Paleta.texto)
                }
                FilaAjuste("Tipografía", detalle: "Geist, Geist Mono y Geist Pixel · SIL Open Font License 1.1") {
                    EmptyView()
                }
                FilaAjuste("Puertos", detalle: Puerto.atribucion) { EmptyView() }
                Button("Galería de componentes") { galeria = true }.buttonStyle(.secundario)
            }
        }
        .onAppear { if let p = perfiles.first { perfil.cargar(p) } }
        .sheet(isPresented: $galeria) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Cerrar") { galeria = false }.buttonStyle(.secundario)
                }
                .padding(Espacio.e4)
                GaleriaView()
            }
            .frame(minWidth: 900, minHeight: 700)
            .marca(entorno)
        }
    }

    private func seccion(_ titulo: String, @ViewBuilder _ contenido: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e4) {
            EncabezadoSeccion(titulo)
            contenido()
        }
    }
}

/// Zonas de potencia y de pulso calculadas desde el perfil guardado.
struct ZonasAjustes: View {
    let perfil: Perfil

    var body: some View {
        let potencia = TablaZonas.potencia(ftp: perfil.ftp, limites: perfil.limitesZonasPotencia)
        let pulso = TablaZonas.pulso(fcMax: perfil.fcMax, limites: perfil.limitesZonasPulso)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Espacio.e12) {
                tabla("Potencia · FTP \(perfil.ftp) W", potencia)
                tablaPulso(pulso)
            }
            VStack(alignment: .leading, spacing: Espacio.e6) {
                tabla("Potencia · FTP \(perfil.ftp) W", potencia)
                tablaPulso(pulso)
            }
        }
    }

    @ViewBuilder private func tablaPulso(_ zonas: [ZonaPerfil]) -> some View {
        if zonas.isEmpty {
            Text("Pon tu pulso máximo en el perfil para ver las zonas de pulso.").estilo(.texto)
                .foregroundStyle(Paleta.textoSecundario)
        } else {
            tabla("Pulso · máximo \(perfil.fcMax ?? 0) ppm", zonas)
        }
    }

    private func tabla(_ titulo: String, _ zonas: [ZonaPerfil]) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            Text(titulo).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            ForEach(zonas, id: \.etiqueta) { z in
                HStack(spacing: Espacio.e3) {
                    Text(z.etiqueta).estilo(.dato).foregroundStyle(Paleta.texto).frame(width: 40, alignment: .leading)
                    Text(z.nombre).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        .frame(width: 130, alignment: .leading)
                    Text(z.rango).estilo(.dato).foregroundStyle(Paleta.texto)
                }
            }
        }
    }
}

/// Aviso diario con el entreno de hoy y resumen del domingo.
struct AvisosAjustes: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let p = entorno.preferencias
        VStack(alignment: .leading, spacing: Espacio.e4) {
            FilaAjuste("Entreno del día", detalle: "Un aviso con la sesión que toca, a la hora que elijas.") {
                Interruptor(Binding(get: { p.avisoDiario }, set: { entorno.cambiarAvisoDiario($0) }))
            }
            if p.avisoDiario {
                FilaAjuste("Hora") {
                    HStack(spacing: Espacio.e3) {
                        Button("−15'") { entorno.cambiarHoraAviso(minutos: p.minutoAviso - 15) }
                            .buttonStyle(.secundario)
                        Text(String(format: "%02d:%02d", p.minutoAviso / 60, p.minutoAviso % 60))
                            .estilo(.dato).foregroundStyle(Paleta.texto)
                        Button("+15'") { entorno.cambiarHoraAviso(minutos: p.minutoAviso + 15) }
                            .buttonStyle(.secundario)
                    }
                }
            }
            FilaAjuste("Resumen de la semana", detalle: "El domingo a las 19:00: sesiones hechas, carga y forma.") {
                Interruptor(Binding(get: { p.resumenSemanal }, set: { entorno.cambiarResumenSemanal($0) }))
            }
            if entorno.avisosDenegados {
                Aviso("El sistema no deja avisar a SOMMET. Actívalo en Ajustes del sistema → Notificaciones → Sommet.")
            }
        }
    }
}

/// Dispositivos emparejados, buscar y emparejar nuevos.
struct DispositivosAjustes: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let hub = entorno.hub
        VStack(alignment: .leading, spacing: Espacio.e3) {
            if let mensaje = hub.message { Aviso(mensaje) }
            if hub.devices.isEmpty {
                Text("Ningún dispositivo emparejado.").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
            ForEach(hub.devices) { d in
                HStack(spacing: Espacio.e3) {
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        Text(d.name).estilo(.texto).foregroundStyle(Paleta.texto)
                        EstadoDispositivo(d.kind, estado: d.status, bateria: d.batteryPercent)
                    }
                    Spacer()
                    if d.status == .disconnected {
                        Button("Conectar") { hub.reconnect(d.id) }.buttonStyle(.secundario)
                    } else {
                        Button("Desconectar") { hub.disconnect(d.id) }.buttonStyle(.secundario)
                    }
                    Button("Olvidar") { hub.forget(d.id) }.buttonStyle(.secundario)
                }
                Filete()
            }

            HStack(spacing: Espacio.e3) {
                Button(hub.isScanning ? "Dejar de buscar" : "Buscar dispositivos") {
                    hub.isScanning ? hub.stopScan() : hub.startScan()
                }
                .buttonStyle(.secundario)
                if hub.isScanning {
                    Text("Buscando… enciende el rodillo, despierta los mandos y ponte la banda.")
                        .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
            }

            ForEach(hub.discovered) { d in
                HStack(spacing: Espacio.e3) {
                    Text(d.name).estilo(.texto).foregroundStyle(Paleta.texto)
                    Text(d.kind.displayName).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    Spacer()
                    Button("Emparejar") { hub.pair(d) }.buttonStyle(.primario)
                }
            }

            RegistroMandosView()
                .padding(.top, Espacio.e4)
        }
    }
}

/// Registro de los mandos (prueba larga del Click izquierdo): resumen y texto para compartir.
struct RegistroMandosView: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let hub = entorno.hub
        let registro = hub.registroMandos
        VStack(alignment: .leading, spacing: Espacio.e3) {
            Text("Registro de los mandos").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            if registro.entradas.isEmpty {
                Text("Aún no hay nada. Aquí queda cada pulsación, conexión y desconexión de los Click.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
            ForEach(registro.resumen, id: \.mando) { r in
                VStack(alignment: .leading, spacing: Espacio.e1) {
                    Text(r.mando + (r.esIzquierdo ? " · izquierdo" : "")).estilo(.texto).foregroundStyle(Paleta.texto)
                    Text(detalle(r)).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                }
            }
            if !registro.entradas.isEmpty {
                HStack(spacing: Espacio.e3) {
                    Button("Copiar registro") { copiar(registro.texto()) }.buttonStyle(.secundario)
                    ShareLink(item: registro.texto(), subject: Text("Registro de los mandos")) {
                        Text("Compartir")
                    }
                    .buttonStyle(.secundario)
                    Button("Borrar") { hub.borrarRegistroMandos() }.buttonStyle(.secundario)
                }
            }
        }
    }

    private func detalle(_ r: RegistroMandos.Resumen) -> String {
        var partes = [
            "\(r.pulsaciones) pulsaciones", "\(r.ecos) ecos", "\(r.desconexiones) desconexiones",
            "\(r.reconexionesSilenciosas) reconexiones",
        ]
        if r.reconexionesPreventivas > 0 { partes.append("\(r.reconexionesPreventivas) preventivas") }
        if let media = r.recuperacionMedia {
            partes.append("vuelve en \(Formato.decimal(media, cifras: 1)) s")
        }
        return partes.joined(separator: " · ")
    }

    private func copiar(_ texto: String) {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(texto, forType: .string)
        #else
            UIPasteboard.general.string = texto
        #endif
    }
}

/// Nombre y desarrollo de la bici activa.
struct BiciAjustes: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Bici.creada) private var bicis: [Bici]

    var body: some View {
        if let bici = bicis.first(where: \.activa) ?? bicis.first {
            @Bindable var bici = bici
            VStack(alignment: .leading, spacing: Espacio.e4) {
                CampoTexto("Nombre", texto: $bici.nombre)
                    .onSubmit { try? context.save() }
                SelectorDesarrollo(
                    seleccion: Binding(
                        get: { bici.desarrollo?.predefinido ?? "" },
                        set: { id in
                            if let preset = DrivetrainPreset.all.first(where: { $0.id == id }) {
                                try? RepositorioBicis(context: context).cambiarDesarrollo(bici, a: preset)
                            }
                        }))
            }
        }
    }
}

/// Cómo nota el rodillo las marchas (F3.3a: se elige rodando) y el piñón montado en el rodillo.
struct MarchasAjustes: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        @Bindable var p = entorno.preferencias
        VStack(alignment: .leading, spacing: Espacio.e4) {
            FilaAjuste(
                "Cómo las nota el rodillo", detalle: p.estrategiaMarchas.explicacion
            ) {
                SelectorOpciones(
                    EstrategiaMarchas.allCases.map { ($0, $0 == .pendienteEquivalente ? "Pendiente" : "Vatios") },
                    seleccion: $p.estrategiaMarchas
                )
                .frame(maxWidth: 260)
            }
            FilaAjuste(
                "Piñón del rodillo",
                detalle:
                    "Dientes del piñón montado en el rodillo. Con él, la marcha virtual parecida a la real no cambia nada."
            ) {
                HStack(spacing: Espacio.e3) {
                    Button("−") { p.pinonRodillo = max(p.pinonRodillo - 1, 9) }
                        .buttonStyle(.secundario)
                    Text("\(p.pinonRodillo)").estilo(.dato).foregroundStyle(Paleta.texto)
                    Button("+") { p.pinonRodillo = min(p.pinonRodillo + 1, 36) }
                        .buttonStyle(.secundario)
                }
            }
            Text(
                "Sin vatios fijos (rodaje libre o tramo libre), + y − cambian de marcha. Se aplica al empezar la sesión."
            )
            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }
}

/// Lista de desarrollos predefinidos; el elegido, marcado con un cuadrado relleno.
struct SelectorDesarrollo: View {
    @Binding var seleccion: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Desarrollo").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                .padding(.bottom, Espacio.e2)
            ForEach(DrivetrainPreset.all) { p in
                Button {
                    seleccion = p.id
                } label: {
                    HStack(spacing: Espacio.e3) {
                        Rectangle()
                            .fill(p.id == seleccion ? AnyShapeStyle(Paleta.texto) : AnyShapeStyle(Color.clear))
                            .frame(width: 10, height: 10)
                            .overlay(Rectangle().strokeBorder(Paleta.texto, lineWidth: Grosor.filete))
                        Text(p.name).estilo(.texto).foregroundStyle(Paleta.texto)
                        Spacer()
                    }
                    .padding(.vertical, Espacio.e2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(p.id == seleccion ? .isSelected : [])
                Filete()
            }
        }
    }
}

/// Qué hace cada botón de los Click.
struct BotonesAjustes: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let preferencias = entorno.preferencias
        VStack(alignment: .leading, spacing: 0) {
            ForEach(AccionMando.allCases, id: \.self) { accion in
                FilaAjuste(accion.nombre) {
                    Menu {
                        ForEach(MapaBotones.botones, id: \.rawValue) { boton in
                            let asignado = preferencias.mapaBotones.accion(para: boton) == accion
                            Button {
                                preferencias.mapaBotones.asignar(boton, a: asignado ? nil : accion)
                            } label: {
                                Text((asignado ? "■ " : "□ ") + (boton.names.first ?? "?"))
                            }
                        }
                    } label: {
                        let botones = preferencias.mapaBotones.botones(de: accion).compactMap(\.names.first)
                        Text(botones.isEmpty ? "Sin botón" : botones.joined(separator: " · "))
                            .estilo(.etiqueta)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.secundario)
                    .fixedSize()
                }
                Filete()
            }
            VStack(alignment: .leading, spacing: Espacio.e2) {
                SelectorOpciones(
                    [
                        (MapaBotones.porDefecto, "Los de siempre"),
                        (MapaBotones.respaldoDerecho, "Respaldo: todo en el derecho"),
                    ],
                    seleccion: Binding(
                        get: { preferencias.mapaBotones }, set: { preferencias.mapaBotones = $0 })
                )
                .frame(maxWidth: 480)
                Text(
                    "Si el Click izquierdo deja de responder, el respaldo pone también en el derecho bajar marcha (Z)."
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
            .padding(.top, Espacio.e4)
        }
    }
}
