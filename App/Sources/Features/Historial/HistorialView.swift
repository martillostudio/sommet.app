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
    @Query private var perfiles: [Perfil]
    @Query(sort: \Sesion.fecha, order: .reverse) private var sesiones: [Sesion]
    @State private var detalle: Sesion?

    var body: some View {
        Pantalla("Historial") {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("FTP actual").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Formato.potencia(perfiles.first?.ftp))
            }

            VStack(alignment: .leading, spacing: Espacio.e2) {
                EncabezadoSeccion("Sesiones")
                if sesiones.isEmpty {
                    Text(
                        "Aún no hay sesiones. Cuando ruedes, aparecerán aquí; las de taylor-zwift se importan en Ajustes."
                    )
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
                HStack {
                    Text("Fecha").frame(width: 150, alignment: .leading)
                    Text("Sesión").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Tiempo").frame(width: 110, alignment: .trailing)
                    Text("NP").frame(width: 70, alignment: .trailing)
                    Text("TSS").frame(width: 60, alignment: .trailing)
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
        }
    }
}

struct FilaSesion: View {
    let sesion: Sesion

    var body: some View {
        HStack {
            Text(sesion.fecha.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .frame(width: 150, alignment: .leading)
            Text(sesion.nombre.isEmpty ? "Sesión" : sesion.nombre).estilo(.texto).foregroundStyle(Paleta.texto)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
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
            HStack(alignment: .lastTextBaseline, spacing: Espacio.e8) {
                CifraProtagonista(
                    Medida(valor: sesion.tss.map { Formato.entero($0) } ?? "—", unidad: "TSS"), tamano: 72)
                DatoMono("Tiempo", Medida(valor: Formato.duracion(sesion.duracionSegundos), unidad: ""))
                DatoMono("Distancia", Formato.distancia(sesion.distanciaMetros))
                DatoMono("FTP", Formato.potencia(ftp))
            }
            HStack(spacing: Espacio.e8) {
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
            }

            if let resumen {
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("Mejores potencias")
                    HStack(spacing: Espacio.e8) {
                        ForEach(ResumenSesion.duracionesMejores, id: \.self) { d in
                            DatoMono(nombreDuracion(d), Formato.potencia(resumen.mejoresPotencias[d]))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("Tiempo en zonas de potencia")
                    HStack(spacing: Espacio.e6) {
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
                        HStack(spacing: Espacio.e6) {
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
                HStack(spacing: Espacio.e8) {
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
                HStack(spacing: Espacio.e3) {
                    Button("Exportar .fit") {
                        exportando = ArchivoFIT(
                            datos: CodificadorFIT.codificar(
                                cabecera: grabada.cabecera, muestras: grabada.muestras, resumen: resumen))
                    }
                    .buttonStyle(.secundario)
                    Text("Para importarlo a mano en intervals.icu, Garmin Connect o Strava.")
                        .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
            }
            if let avisoExportar { Aviso(avisoExportar) }
        }
        .padding(Espacio.e8)

        Group {
            if desplazable { ScrollView { contenido } } else { contenido }
        }
        .frame(minWidth: 720, minHeight: 640)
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
