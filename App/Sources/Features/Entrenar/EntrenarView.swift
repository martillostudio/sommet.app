import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// ¿Qué puedo hacer ahora? Biblioteca por tipo, entrenos importados, rodaje libre y tests.
struct EntrenarView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje
    @Environment(\.modelContext) private var context
    @Query(sort: \Entreno.creado, order: .reverse) private var guardados: [Entreno]
    @State private var importando = false
    @State private var avisoImportar: String?
    @State private var detalle: Workout?
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var clase
        private var porFila: Int { clase == .compact ? 1 : 3 }
    #else
        private let porFila = 3
    #endif

    private var categorias: [WorkoutCategory] {
        WorkoutCategory.allCases.filter { c in c != .imported && Workout.library.contains { $0.category == c } }
    }

    var body: some View {
        Pantalla("Entrenar") {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Rodaje libre")
                Text("Pendiente a mano o vatios fijos, sin plan.").estilo(.texto).foregroundStyle(
                    Paleta.textoSecundario)
                Button("Rodar") {
                    entorno.prepararRodaje(nil)
                    abrirRodaje()
                }
                .buttonStyle(.secundario)
            }

            ForEach(categorias, id: \.self) { categoria in
                VStack(alignment: .leading, spacing: Espacio.e3) {
                    EncabezadoSeccion(categoria.rawValue)
                    Rejilla(elementos: Workout.library.filter { $0.category == categoria }, porFila: porFila) { w in
                        TarjetaEntreno(workout: w) { detalle = w }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Importados")
                Text("Archivos .zwo de Zwift, MyWhoosh, TrainerRoad o intervals.icu.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                Button("Importar .zwo") { importando = true }.buttonStyle(.secundario)
                if let avisoImportar { Aviso(avisoImportar) }
                Rejilla(elementos: guardados, porFila: porFila) { e in
                    let w = e.workout
                    TarjetaEntreno(workout: w) { detalle = w }
                }
            }

            PuertosSeccion()
            RutasSeccion()
        }
        .fileImporter(isPresented: $importando, allowedContentTypes: Self.tiposZwo, allowsMultipleSelection: true) {
            importar($0)
        }
        .sheet(item: $detalle) { w in
            EntrenoDetalle(workout: w, cerrar: { detalle = nil }) {
                detalle = nil
                entorno.prepararRodaje(w)
                abrirRodaje()
            }
        }
    }

    private static let tiposZwo: [UTType] = [UTType(filenameExtension: "zwo") ?? .xml, .xml]

    private func importar(_ resultado: Result<[URL], any Error>) {
        guard case .success(let urls) = resultado else {
            avisoImportar = "No se pudo abrir el archivo. Prueba otra vez."
            return
        }
        let repo = RepositorioEntrenos(context: context)
        var fallidos: [String] = []
        for url in urls {
            let acceso = url.startAccessingSecurityScopedResource()
            defer { if acceso { url.stopAccessingSecurityScopedResource() } }
            do {
                try repo.importarZwo(try Data(contentsOf: url), nombreArchivo: url.lastPathComponent)
            } catch {
                fallidos.append(url.lastPathComponent)
            }
        }
        avisoImportar =
            fallidos.isEmpty
            ? nil
            : "No se pudo leer \(fallidos.joined(separator: ", ")): no parece un entreno .zwo. Expórtalo otra vez desde la app de origen."
    }
}

/// Puertos precargados: perfiles propios de OpenStreetMap y Copernicus (F5.2), para rodarlos en SIM.
private struct PuertosSeccion: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje

    var body: some View {
        if !entorno.puertos.isEmpty {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Puertos")
                Text("Perfiles hechos con OpenStreetMap y Copernicus. El rodillo sigue la pendiente según avanzas.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                ForEach(entorno.puertos) { p in
                    Tarjeta {
                        VStack(alignment: .leading, spacing: Espacio.e3) {
                            VStack(alignment: .leading, spacing: Espacio.e1) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(p.nombre).estilo(.titulo).foregroundStyle(Paleta.texto)
                                    Spacer()
                                    Button("Rodar") {
                                        entorno.prepararRodaje(nil, ruta: p.ruta, nombre: p.titulo)
                                        abrirRodaje()
                                    }
                                    .buttonStyle(.secundario)
                                }
                                if let vertiente = p.vertiente {
                                    Text(vertiente).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                                }
                            }
                            FilaFlexible() {
                                DatoMono("Distancia", Formato.distancia(p.ruta.distancia))
                                DatoMono(
                                    "Desnivel", Medida(valor: Formato.entero(p.ruta.desnivelPositivo), unidad: "m"))
                                DatoMono(
                                    "Media", Medida(valor: Formato.decimal(p.pendienteMedia, cifras: 1), unidad: "%"))
                                DatoMono(
                                    "Altitud",
                                    Medida(
                                        valor:
                                            "\(Formato.entero(p.ruta.altitudMinima))–\(Formato.entero(p.ruta.altitudMaxima))",
                                        unidad: "m"))
                            }
                            PerfilEtapa(
                                PerfilBarras(tramos: p.ruta.tramos(cada: 100), barras: 60), coloreado: .pendiente
                            )
                            .frame(height: 80)
                        }
                    }
                }
            }
        }
    }
}

/// Rutas GPX importadas: distancia, desnivel y perfil coloreado por pendiente.
private struct RutasSeccion: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje
    @State private var rutas: [CarpetaRutas.Guardada] = []
    @State private var importando = false
    @State private var aviso: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion("Rutas")
            Text("GPX de Garmin, Komoot, Strava o Wikiloc. El rodillo sigue la pendiente según avanzas.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            Button("Importar GPX") { importando = true }.buttonStyle(.secundario)
            if let aviso { Aviso(aviso) }
            ForEach(rutas) { g in
                Tarjeta {
                    VStack(alignment: .leading, spacing: Espacio.e3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(g.ruta.nombre).estilo(.titulo).foregroundStyle(Paleta.texto)
                            Spacer()
                            Button("Rodar") {
                                entorno.prepararRodaje(nil, ruta: g.ruta)
                                abrirRodaje()
                            }
                            .buttonStyle(.secundario)
                            Button("Borrar") { borrar(g) }.buttonStyle(.secundario)
                        }
                        HStack(spacing: Espacio.e8) {
                            DatoMono("Distancia", Formato.distancia(g.ruta.distancia))
                            DatoMono("Desnivel", Medida(valor: Formato.entero(g.ruta.desnivelPositivo), unidad: "m"))
                            DatoMono(
                                "Altitud",
                                Medida(
                                    valor:
                                        "\(Formato.entero(g.ruta.altitudMinima))–\(Formato.entero(g.ruta.altitudMaxima))",
                                    unidad: "m"))
                        }
                        PerfilEtapa(
                            PerfilBarras(tramos: g.ruta.tramos(cada: 100), barras: 60), coloreado: .pendiente
                        )
                        .frame(height: 80)
                    }
                }
            }
        }
        .onAppear { rutas = entorno.rutas.todas() }
        .fileImporter(isPresented: $importando, allowedContentTypes: Self.tipos, allowsMultipleSelection: true) {
            importar($0)
        }
    }

    private static let tipos: [UTType] = [UTType(filenameExtension: "gpx") ?? .xml, .xml]

    private func importar(_ resultado: Result<[URL], any Error>) {
        guard case .success(let urls) = resultado else {
            aviso = "No se pudo abrir el archivo. Prueba otra vez."
            return
        }
        var fallos: [String] = []
        for url in urls {
            let acceso = url.startAccessingSecurityScopedResource()
            defer { if acceso { url.stopAccessingSecurityScopedResource() } }
            do {
                try entorno.rutas.importar(try Data(contentsOf: url), nombreArchivo: url.lastPathComponent)
            } catch let error as Ruta.Error {
                fallos.append("\(url.lastPathComponent): \(error.mensaje)")
            } catch {
                fallos.append("\(url.lastPathComponent): \(Ruta.Error.ilegible.mensaje)")
            }
        }
        aviso = fallos.isEmpty ? nil : fallos.joined(separator: "\n")
        rutas = entorno.rutas.todas()
    }

    private func borrar(_ g: CarpetaRutas.Guardada) {
        try? entorno.rutas.borrar(g)
        rutas = entorno.rutas.todas()
    }
}

/// Tarjeta de un entreno: nombre, de qué va, duración, TSS y perfil.
struct TarjetaEntreno: View {
    let workout: Workout
    let abrir: () -> Void

    var body: some View {
        Button(action: abrir) {
            Tarjeta {
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    Text(workout.name).estilo(.texto).font(EstiloTexto.titulo.font(tamano: 17))
                        .foregroundStyle(Paleta.texto)
                        .lineLimit(2)
                    Text(workout.shortDescription).estilo(.texto).font(EstiloTexto.texto.font(tamano: 13))
                        .foregroundStyle(Paleta.textoSecundario)
                        .lineLimit(2, reservesSpace: true)
                    PerfilEtapa(
                        PerfilBarras(tramos: workout.tramos, barras: 36),
                        coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas), compacto: true
                    )
                    .frame(height: 28)
                    HStack(spacing: Espacio.e3) {
                        Text(Medida(valor: "\(workout.durationSeconds / 60)", unidad: "min").texto)
                        // En los tests el TSS previsto no vale: se para cuando no se puede más.
                        Text(workout.ftpTest == nil ? "TSS \(Int(workout.tss.rounded()))" : "Test")
                        if workout.hasCadenceTargets { Text("Cadencia") }
                    }
                    .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Detalle de un entreno: perfil, explicación y tramos.
struct EntrenoDetalle: View {
    let workout: Workout
    let cerrar: () -> Void
    let empezar: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Espacio.e6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(workout.category.rawValue).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    Spacer()
                    Button("Cerrar", action: cerrar).buttonStyle(.secundario)
                }
                Text(workout.name).estilo(.titulo).foregroundStyle(Paleta.texto)
                HStack(alignment: .lastTextBaseline, spacing: Espacio.e8) {
                    CifraProtagonista(Medida(valor: "\(workout.durationSeconds / 60)", unidad: "min"), tamano: 72)
                    if workout.ftpTest == nil {
                        DatoMono("TSS", Medida(valor: "\(Int(workout.tss.rounded()))", unidad: ""))
                        DatoMono("IF", Medida(valor: Formato.decimal(workout.intensityFactor, cifras: 2), unidad: ""))
                    }
                }
                PerfilEtapa(
                    PerfilBarras(tramos: workout.tramos, barras: 60),
                    coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas)
                )
                .frame(height: 96)
                Text(workout.summary).estilo(.texto).foregroundStyle(Paleta.texto)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("Tramos")
                    ForEach(workout.segments) { s in
                        HStack {
                            Text(Formato.duracion(Double(s.startSeconds))).estilo(.dato)
                                .font(EstiloTexto.dato.font(tamano: 13)).foregroundStyle(Paleta.textoTerciario)
                                .frame(width: 64, alignment: .leading)
                            Text(s.summary).estilo(.texto).foregroundStyle(Paleta.texto)
                            Spacer()
                            Text(CadenceGuide.text(s.cadenceRange)).estilo(.etiqueta).foregroundStyle(
                                Paleta.textoSecundario)
                        }
                    }
                }

                Button("Empezar", action: empezar).buttonStyle(.primario)
            }
            .padding(Espacio.e8)
        }
        .frame(minWidth: 560, minHeight: 640)
        .background(Paleta.fondo)
    }
}
