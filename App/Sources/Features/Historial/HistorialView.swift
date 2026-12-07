import SommetConnectors
import SommetData
import SommetDesign
import SommetFIT
import SommetKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// ¿Qué he hecho y estoy mejorando?
struct HistorialView: View {
    @Environment(Entorno.self) private var entorno
    @Query private var perfiles: [Perfil]
    @Query(sort: \Sesion.fecha, order: .reverse) private var sesiones: [Sesion]
    @State private var detalle: Sesion?

    var body: some View {
        Pantalla("Historial") {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("FTP actual").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Formato.potencia(perfiles.first?.ftp))
            }

            EvolucionFTPView(cambios: evolucionFTP)

            CargaFormaView(serie: entorno.serieForma(dias: Self.diasForma))

            VStack(alignment: .leading, spacing: Espacio.e2) {
                EncabezadoSeccion("Sesiones")
                if sesiones.isEmpty {
                    Text(
                        "Aún no hay sesiones. Cuando ruedes, aparecerán aquí; las de taylor-zwift se importan en Ajustes."
                    )
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
                // En estrecho no hay columnas: cada sesión lleva sus datos debajo del nombre.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Fecha").frame(width: 150, alignment: .leading)
                        Text("Sesión").frame(minWidth: FilaSesion.anchoNombre, maxWidth: .infinity, alignment: .leading)
                        Text("Tiempo").frame(width: 110, alignment: .trailing)
                        Text("NP").frame(width: 70, alignment: .trailing)
                        Text("TSS").frame(width: 60, alignment: .trailing)
                    }
                    Color.clear.frame(height: 0)
                }
                .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                .opacity(sesiones.isEmpty ? 0 : 1)
                ForEach(sesiones) { s in
                    Button {
                        detalle = s
                    } label: {
                        FilaSesion(sesion: s)
                    }
                    .buttonStyle(.plain)
                    Filete()
                }
            }
        }
        .sheet(item: $detalle) { s in
            SesionDetalle(sesion: s) { detalle = nil }
                #if os(macOS)
                    .frame(minWidth: 720, minHeight: 640)
                #endif
        }
    }

    static let diasForma = 90

    /// FTP de cada sesión (el que tenía al hacerla) y el de ahora, solo los cambios.
    private var evolucionFTP: [CambioFTP] {
        var puntos = sesiones.compactMap { s in s.ftpUsado.map { (fecha: s.fecha, ftp: $0) } }
        if let ftp = perfiles.first?.ftp { puntos.append((fecha: .now, ftp: ftp)) }
        return Progreso.evolucionFTP(puntos)
    }
}

/// Cada cambio de FTP, del más reciente al más antiguo.
struct EvolucionFTPView: View {
    let cambios: [CambioFTP]
    static let maximo = 6

    var body: some View {
        if cambios.count > 1 {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                EncabezadoSeccion("Evolución del FTP")
                ForEach(Array(cambios.reversed().prefix(Self.maximo).enumerated()), id: \.offset) { _, c in
                    HStack {
                        Text(c.fecha.formatted(.dateTime.day().month(.abbreviated).year()))
                            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                            .frame(width: 120, alignment: .leading)
                        Text(Formato.potencia(c.ftp).texto).estilo(.dato).foregroundStyle(Paleta.texto)
                            .frame(width: 90, alignment: .trailing)
                        Text(c.cambio.map { Formato.conSigno(Double($0)) + Formato.espacio + "W" } ?? Formato.sinDato)
                            .estilo(.dato).foregroundStyle(Paleta.textoSecundario)
                            .lineLimit(1)
                            .frame(width: 110, alignment: .trailing)
                        Spacer()
                    }
                    .padding(.vertical, Espacio.e1)
                    Filete()
                }
            }
        }
    }
}

/// CTL de los últimos días en barras (hoy, en la señal) y la forma de hoy.
struct CargaFormaView: View {
    let serie: [DiaForma]

    var body: some View {
        if let hoy = serie.last, serie.contains(where: { $0.ctl > 0.5 }) {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Carga y forma · \(serie.count) días")
                PerfilEtapa(
                    PerfilBarras(
                        tramos: serie.map { Tramo(longitud: 1, valor: $0.ctl) }, barras: serie.count,
                        posicion: Double(serie.count - 1)),
                    etiquetaAqui: "Hoy"
                )
                .frame(height: 96)
                FilaFlexible {
                    DatoMono("Forma · CTL", Medida(valor: Formato.entero(hoy.ctl), unidad: ""))
                    DatoMono("Fatiga · ATL", Medida(valor: Formato.entero(hoy.atl), unidad: ""))
                    DatoMono("Equilibrio · TSB", Medida(valor: Formato.entero(hoy.tsb), unidad: ""))
                    if let primero = serie.first {
                        DatoMono(
                            "CTL en \(serie.count) días",
                            Medida(valor: Formato.conSigno(hoy.ctl - primero.ctl), unidad: ""))
                    }
                    DatoMono("Estado", Medida(valor: hoy.estado.nombre, unidad: ""))
                }
                Text("Las barras son la forma (CTL) de cada día: sube cuando entrenas con constancia.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
        }
    }
}

struct FilaSesion: View {
    let sesion: Sesion
    /// Ancho mínimo del nombre en la fila con columnas; si no cabe, la fila compacta.
    static let anchoNombre: CGFloat = 160

    var body: some View {
        ViewThatFits(in: .horizontal) {
            columnas
            compacta
        }
    }

    private var nombre: String { sesion.nombre.isEmpty ? "Sesión" : sesion.nombre }

    /// iPhone en vertical: nombre y fecha arriba; tiempo, NP y TSS debajo.
    private var compacta: some View {
        VStack(alignment: .leading, spacing: Espacio.e1) {
            HStack(alignment: .firstTextBaseline) {
                Text(nombre).estilo(.texto).foregroundStyle(Paleta.texto).lineLimit(1)
                Spacer(minLength: Espacio.e2)
                Text(sesion.fecha.formatted(.dateTime.day().month(.abbreviated)))
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario).fixedSize()
            }
            Text(
                [
                    Formato.duracion(sesion.duracionSegundos),
                    sesion.potenciaNormalizada.map { "NP \(Formato.entero($0))" },
                    sesion.tss.map { "TSS \(Formato.entero($0))" },
                ].compactMap { $0 }.joined(separator: " · ")
            )
            .estilo(.dato).font(EstiloTexto.dato.font(tamano: 15)).foregroundStyle(Paleta.textoSecundario)
            .lineLimit(1)
        }
        .padding(.vertical, Espacio.e2)
        .contentShape(Rectangle())
    }

    private var columnas: some View {
        HStack {
            Text(sesion.fecha.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .frame(width: 150, alignment: .leading)
            Text(nombre).estilo(.texto).foregroundStyle(Paleta.texto)
                .lineLimit(1)
                .frame(minWidth: Self.anchoNombre, maxWidth: .infinity, alignment: .leading)
            Group {
                Text(Formato.duracion(sesion.duracionSegundos)).frame(width: 110, alignment: .trailing)
                Text(sesion.potenciaNormalizada.map { Formato.entero($0) } ?? Formato.sinDato)
                    .frame(width: 70, alignment: .trailing)
                Text(sesion.tss.map { Formato.entero($0) } ?? Formato.sinDato).frame(width: 60, alignment: .trailing)
            }
            .estilo(.dato).font(EstiloTexto.dato.font(tamano: 15)).foregroundStyle(Paleta.texto)
            .lineLimit(1)
        }
        .padding(.vertical, Espacio.e2)
        .contentShape(Rectangle())
    }
}

/// Detalle de una sesión: métricas, perfil de potencia, zonas y mejores potencias (leídos de su archivo).
struct SesionDetalle: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.desplazable) private var desplazable
    @Query private var perfiles: [Perfil]
    @Query(sort: \Sesion.fecha, order: .reverse) private var todas: [Sesion]
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var clase
        private var margen: CGFloat { clase == .compact ? Espacio.e4 : Espacio.e8 }
    #else
        private let margen = Espacio.e8
    #endif
    @State private var exportando: ArchivoFIT?
    @State private var avisoExportar: String?
    let sesion: Sesion
    let cerrar: () -> Void

    var body: some View {
        let grabada = sesion.archivoMuestras.flatMap {
            try? GrabadorSesion.leer(entorno.carpetaSesiones.appendingPathComponent($0))
        }
        let perfil = perfiles.first
        let ftp = sesion.ftpUsado ?? perfil?.ftp ?? 185
        let resumen = grabada.map {
            ResumenSesion(
                muestras: $0.muestras, ftp: ftp, fcMax: perfil?.fcMax,
                limitesZonasPotencia: perfil?.limitesZonasPotencia ?? Ejemplos.limitesZonas,
                limitesZonasPulso: perfil?.limitesZonasPulso ?? [0.6, 0.7, 0.8, 0.9])
        }
        let contenido = VStack(alignment: .leading, spacing: Espacio.e6) {
            HStack(alignment: .firstTextBaseline) {
                Text(sesion.fecha.formatted(date: .complete, time: .shortened))
                    .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Spacer()
                Button("Cerrar", action: cerrar).buttonStyle(.secundario)
            }
            Text(sesion.nombre).estilo(.titulo).foregroundStyle(Paleta.texto)
            FilaFlexible {
                CifraProtagonista(
                    Medida(valor: sesion.tss.map { Formato.entero($0) } ?? "—", unidad: "TSS"), tamano: 72)
                DatoMono("Tiempo", Medida(valor: Formato.duracion(sesion.duracionSegundos), unidad: ""))
                DatoMono("Distancia", Formato.distancia(sesion.distanciaMetros))
                DatoMono("FTP", Formato.potencia(ftp))
            }
            FilaFlexible {
                DatoMono("Media", Formato.potencia(sesion.potenciaMedia.map { Int($0) }))
                DatoMono("NP", Formato.potencia(sesion.potenciaNormalizada.map { Int($0.rounded()) }))
                DatoMono(
                    "IF",
                    Medida(valor: sesion.factorIntensidad.map { Formato.decimal($0, cifras: 2) } ?? "—", unidad: "")
                )
                DatoMono("Trabajo", Formato.energia(sesion.kilojulios))
                DatoMono("Pulso", Formato.pulso(sesion.fcMedia.map { Int($0) }))
                DatoMono("Cadencia", Formato.cadencia(sesion.cadenciaMedia))
            }

            if let grabada, ftp > 0 {
                let tramos = grabada.muestras.map {
                    Tramo(longitud: 1, valor: Double($0.potencia ?? 0) / Double(ftp))
                }
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("Potencia")
                    PerfilEtapa(
                        PerfilBarras(tramos: tramos, barras: 90),
                        coloreado: .zonasPotencia(limites: perfil?.limitesZonasPotencia ?? Ejemplos.limitesZonas)
                    )
                    .frame(height: 96)
                }
                if grabada.muestras.contains(where: { ($0.pulso ?? 0) > 0 }) {
                    let fcMax = Double(perfil?.fcMax ?? 0)
                    VStack(alignment: .leading, spacing: Espacio.e2) {
                        EncabezadoSeccion("Pulso")
                        PerfilEtapa(
                            PerfilBarras(
                                tramos: grabada.muestras.map {
                                    Tramo(
                                        longitud: 1,
                                        valor: fcMax > 0 ? Double($0.pulso ?? 0) / fcMax : Double($0.pulso ?? 0))
                                }, barras: 90),
                            coloreado: fcMax > 0
                                ? .zonasPulso(limites: perfil?.limitesZonasPulso ?? [0.6, 0.7, 0.8, 0.9]) : .neutro
                        )
                        .frame(height: 64)
                    }
                }
                if grabada.muestras.contains(where: { ($0.cadencia ?? 0) > 0 }) {
                    VStack(alignment: .leading, spacing: Espacio.e2) {
                        EncabezadoSeccion("Cadencia")
                        PerfilEtapa(
                            PerfilBarras(
                                tramos: grabada.muestras.map { Tramo(longitud: 1, valor: Double($0.cadencia ?? 0)) },
                                barras: 90)
                        )
                        .frame(height: 64)
                    }
                }
            }

            if let anterior = Progreso.anterior(a: sesion.datos, entre: todas.map(\.datos)) {
                ComparacionView(
                    anterior: anterior, filas: Progreso.comparar(sesion.datos, con: anterior))
            }

            if let resumen {
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("Mejores potencias")
                    FilaFlexible {
                        ForEach(ResumenSesion.duracionesMejores, id: \.self) { d in
                            DatoMono(nombreDuracion(d), Formato.potencia(resumen.mejoresPotencias[d]))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("Tiempo en zonas de potencia")
                    FilaFlexible(espacio: Espacio.e6) {
                        ForEach(0..<7, id: \.self) { z in
                            DatoMono(
                                "Z\(z + 1)",
                                Medida(
                                    valor: Formato.duracion(Double(resumen.tiempoEnZonasPotencia[z])), unidad: ""))
                        }
                    }
                }
                if let pulso = resumen.tiempoEnZonasPulso {
                    VStack(alignment: .leading, spacing: Espacio.e2) {
                        EncabezadoSeccion("Tiempo en zonas de pulso")
                        FilaFlexible(espacio: Espacio.e6) {
                            ForEach(0..<5, id: \.self) { z in
                                DatoMono("Z\(z + 1)", Medida(valor: Formato.duracion(Double(pulso[z])), unidad: ""))
                            }
                        }
                    }
                }
            } else {
                Aviso("No se encuentra el archivo con las muestras de esta sesión.")
            }

            if ComoVienes(sesion.sensaciones) != nil || sesion.esfuerzo != nil {
                FilaFlexible {
                    if let c = ComoVienes(sesion.sensaciones) {
                        DatoMono("Venías", Medida(valor: c.nombre, unidad: ""))
                    }
                    if let e = sesion.esfuerzo { DatoMono("Esfuerzo", Medida(valor: "\(e)", unidad: "/ 10")) }
                }
            }

            EstadoSubidaView(sesion: sesion)
            if !sesion.notas.isEmpty {
                Text(sesion.notas).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }

            if let grabada, let resumen {
                let exportar = Button("Exportar .fit") {
                    exportando = ArchivoFIT(
                        datos: CodificadorFIT.codificar(
                            cabecera: grabada.cabecera, muestras: grabada.muestras, resumen: resumen))
                }
                .buttonStyle(.secundario)
                let explicacion = Text("Para importarlo a mano en intervals.icu, Garmin Connect o Strava.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Espacio.e3) {
                        exportar
                        explicacion.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: Espacio.e2) {
                        exportar
                        explicacion.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let avisoExportar { Aviso(avisoExportar) }
        }
        .padding(margen)

        Group {
            if desplazable { ScrollView { contenido } } else { contenido }
        }

        .background(Paleta.fondo)
        .fileExporter(
            isPresented: Binding(get: { exportando != nil }, set: { if !$0 { exportando = nil } }),
            document: exportando, contentType: ArchivoFIT.tipo, defaultFilename: nombreArchivo
        ) { resultado in
            if case .failure = resultado {
                avisoExportar = "No se pudo guardar el .fit. Prueba en otra carpeta."
            }
            exportando = nil
        }
    }

    private var nombreArchivo: String {
        let fecha = sesion.fecha.formatted(.iso8601.year().month().day())
        return "\(fecha) \(sesion.nombre)".replacingOccurrences(of: "/", with: "-")
    }

    private func nombreDuracion(_ s: Int) -> String {
        s < 60 ? "\(s) s" : "\(s / 60) min"
    }
}

/// «Frente a la anterior»: lo que cambia desde la última vez que se hizo el mismo entreno.
struct ComparacionView: View {
    let anterior: DatosSesion
    let filas: [FilaComparacion]

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            EncabezadoSeccion(
                "Frente a la anterior · \(anterior.fecha.formatted(.dateTime.day().month(.abbreviated).year()))")
            ViewThatFits(in: .horizontal) {
                tabla
                compacta
            }
            Text("Eficiencia: vatios (NP) por latido. Si sube con el mismo entreno, estás ganando forma aeróbica.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }

    /// En ancho: tabla con hoy, antes y cambio.
    private var tabla: some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            HStack {
                Text("").frame(width: 130, alignment: .leading)
                Text("Hoy").frame(width: 170, alignment: .trailing)
                Text("Antes").frame(width: 170, alignment: .trailing)
                Text("Cambio").frame(width: 170, alignment: .trailing)
                Spacer()
            }
            .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            ForEach(filas, id: \.etiqueta) { f in
                HStack {
                    Text(f.etiqueta).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        .frame(width: 130, alignment: .leading)
                    Group {
                        Text(f.ahora).foregroundStyle(Paleta.texto).frame(width: 170, alignment: .trailing)
                        Text(f.antes).foregroundStyle(Paleta.textoSecundario).frame(width: 170, alignment: .trailing)
                        Text(f.diferencia)
                            .foregroundStyle(f.mejora == nil ? Paleta.textoSecundario : Paleta.texto)
                            .frame(width: 170, alignment: .trailing)
                    }
                    .estilo(.dato).font(EstiloTexto.dato.font(tamano: 15)).lineLimit(1)
                    Text(marca(f.mejora)).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                        .padding(.leading, Espacio.e3)
                    Spacer()
                }
                .padding(.vertical, Espacio.e1)
                Filete()
            }
        }
    }

    /// En estrecho: cada dato con hoy en grande y antes y el cambio debajo.
    private var compacta: some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            ForEach(filas, id: \.etiqueta) { f in
                VStack(alignment: .leading, spacing: Espacio.e1) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(f.etiqueta).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        Spacer(minLength: Espacio.e2)
                        Text(marca(f.mejora)).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                    }
                    Text(f.ahora).estilo(.dato).foregroundStyle(Paleta.texto)
                    Text("Antes \(f.antes) · \(f.diferencia)")
                        .estilo(.dato).font(EstiloTexto.dato.font(tamano: 13)).foregroundStyle(Paleta.textoSecundario)
                }
                .padding(.vertical, Espacio.e1)
                Filete()
            }
        }
    }

    /// Mejor o peor, en palabras cortas (sin colores: la señal solo marca «ahora»).
    private func marca(_ mejora: Bool?) -> String {
        switch mejora {
        case true?: "Mejor"
        case false?: "Peor"
        case nil: ""
        }
    }
}

/// Un .fit listo para guardar con el panel del sistema.
struct ArchivoFIT: FileDocument {
    static let tipo = UTType(filenameExtension: "fit", conformingTo: .data) ?? .data
    static var readableContentTypes: [UTType] { [tipo] }

    let datos: Data

    init(datos: Data) {
        self.datos = datos
    }

    init(configuration: ReadConfiguration) throws {
        datos = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: datos)
    }
}

/// Estado de la subida a intervals.icu y botón para subirla.
struct EstadoSubidaView: View {
    @Environment(Entorno.self) private var entorno
    let sesion: Sesion

    var body: some View {
        let subida = sesion.subidas?.first { $0.conector == Conector.intervals.rawValue }
        let estado = sesion.estadoSubida(.intervals)
        VStack(alignment: .leading, spacing: Espacio.e2) {
            EncabezadoSeccion("intervals.icu")
            switch estado {
            case .subida:
                Text("Subida · \(subida?.idRemoto ?? "")").estilo(.etiqueta).foregroundStyle(Paleta.texto)
            case .pendiente, .subiendo:
                Text(
                    entorno.intervalsConectado
                        ? "En cola: se sube en cuanto se pueda."
                        : "En cola: falta la clave de intervals.icu en Ajustes."
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            case .error, .necesitaAccion:
                Aviso(subida?.ultimoError ?? "No se pudo subir.")
                Button("Volver a intentarlo") { entorno.subir(sesion) }.buttonStyle(.secundario)
            case nil:
                Button("Subir a intervals.icu") { entorno.subir(sesion) }.buttonStyle(.secundario)
            }
        }
    }
}
