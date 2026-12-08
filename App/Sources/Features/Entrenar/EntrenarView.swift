import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Las pestañas de Entrenar.
enum PestanaEntrenar: String, CaseIterable {
    case entrenos, rutas, tests, libre

    var nombre: String {
        switch self {
        case .entrenos: "Entrenos"
        case .rutas: "Rutas"
        case .tests: "Tests"
        case .libre: "Libre"
        }
    }
}

/// ¿Qué puedo hacer ahora? Pestañas arriba: entrenos (biblioteca por tipo e importados), rutas
/// (clásicas y mías, con filtro y orden), tests de FTP y rodaje libre.
struct EntrenarView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje
    @Environment(\.modelContext) private var context
    @Query(sort: \Entreno.creado, order: .reverse) private var guardados: [Entreno]
    /// La pestaña elegida se recuerda; `fija` la impone (capturas).
    @SceneStorage("entrenar.pestana") private var guardada = PestanaEntrenar.entrenos.rawValue
    private let fija: PestanaEntrenar?
    @State private var importando = false
    @State private var avisoImportar: String?
    @State private var detalle: Workout?
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var clase
        private var porFila: Int { clase == .compact ? 1 : 3 }
    #else
        private let porFila = 3
    #endif

    init(pestana: PestanaEntrenar? = nil) {
        fija = pestana
    }

    private var pestana: PestanaEntrenar { fija ?? PestanaEntrenar(rawValue: guardada) ?? .entrenos }

    private var categorias: [WorkoutCategory] {
        WorkoutCategory.allCases.filter { c in
            c != .imported && c != .test && Workout.library.contains { $0.category == c }
        }
    }

    var body: some View {
        Pantalla("Entrenar") {
            SelectorOpciones(
                PestanaEntrenar.allCases.map { ($0, $0.nombre) },
                seleccion: Binding(get: { pestana }, set: { guardada = $0.rawValue })
            )
            .frame(maxWidth: 560)

            switch pestana {
            case .entrenos: entrenos
            case .rutas: RutasPestana()
            case .tests: tests
            case .libre: libre
            }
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

    @ViewBuilder private var entrenos: some View {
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
    }

    private var tests: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion(WorkoutCategory.test.rawValue)
            Text(
                "Al terminar, SOMMET calcula tu FTP y te pregunta si lo usas. Hazlo descansado y a tope: el plan propone uno cada 4–6 semanas."
            )
            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            .fixedSize(horizontal: false, vertical: true)
            Rejilla(elementos: Workout.library.filter { $0.category == .test }, porFila: porFila) { w in
                TarjetaEntreno(workout: w) { detalle = w }
            }
        }
    }

    private var libre: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion("Rodaje libre")
            Text(
                "Sin entreno ni ruta: pendiente a mano, vatios fijos o mantener una zona de potencia o de pulso. Se elige al empezar y se puede cambiar rodando."
            )
            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            .fixedSize(horizontal: false, vertical: true)
            Button("Rodar") {
                entorno.prepararRodaje(nil)
                abrirRodaje()
            }
            .buttonStyle(.primario)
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

/// Rutas: las clásicas (puertos que trae la app) y las mías (GPX importados), en una lista que se
/// filtra y se ordena (lógica en `CatalogoRutas`).
private struct RutasPestana: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.abrirRodaje) private var abrirRodaje
    @SceneStorage("rutas.filtro") private var filtro = FiltroRutas.todas.rawValue
    @SceneStorage("rutas.orden") private var orden = OrdenRutas.dureza.rawValue
    @SceneStorage("rutas.mayorPrimero") private var mayorPrimero = true
    @State private var mias: [CarpetaRutas.Guardada] = []
    @State private var importando = false
    @State private var aviso: String?
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var clase
        private var porFila: Int { clase == .compact ? 1 : 2 }
    #else
        private let porFila = 2
    #endif

    private var filtroElegido: FiltroRutas { FiltroRutas(rawValue: filtro) ?? .todas }
    private var ordenElegido: OrdenRutas { OrdenRutas(rawValue: orden) ?? .dureza }

    /// Cada ruta del catálogo con la `Ruta` que se rueda y, si es mía, su archivo (para borrarla).
    private var todas: [(RutaCatalogo, Ruta, CarpetaRutas.Guardada?)] {
        entorno.puertos.map { (RutaCatalogo(puerto: $0), $0.ruta, nil) }
            + mias.map { (RutaCatalogo(id: $0.url.lastPathComponent, ruta: $0.ruta, origen: .personal), $0.ruta, $0) }
    }

    var body: some View {
        let todas = self.todas
        let porID = Dictionary(todas.map { ($0.0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let lista = CatalogoRutas.lista(
            todas.map(\.0), filtro: filtroElegido, orden: ordenElegido, mayorPrimero: mayorPrimero)
        VStack(alignment: .leading, spacing: Espacio.e4) {
            Text(
                "El rodillo sigue la pendiente según avanzas. Clásicas: puertos hechos con OpenStreetMap y Copernicus. Mías: GPX de Garmin, Komoot, Strava o Wikiloc."
            )
            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            .fixedSize(horizontal: false, vertical: true)
            FilaFlexible(espacio: Espacio.e4, entreLineas: Espacio.e3) {
                SelectorOpciones(
                    FiltroRutas.allCases.map { ($0, $0.nombre) },
                    seleccion: Binding(get: { filtroElegido }, set: { filtro = $0.rawValue })
                )
                .frame(width: 280)
                SelectorOpciones(
                    OrdenRutas.allCases.map { ($0, $0.nombre) },
                    seleccion: Binding(
                        get: { ordenElegido },
                        set: {
                            orden = $0.rawValue
                            mayorPrimero = $0.mayorPrimeroPorDefecto
                        })
                )
                .frame(width: 360)
                Button(ordenElegido.sentido(mayorPrimero: mayorPrimero)) { mayorPrimero.toggle() }
                    .buttonStyle(.secundario)
            }
            HStack(spacing: Espacio.e3) {
                Button("Importar GPX") { importando = true }.buttonStyle(.secundario)
                Text(
                    "Dureza: índice Fiets (desnivel, distancia y altitud). 10 km al 8 % dan 6,4; Angliru, 13."
                )
                .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            }
            if let aviso { Aviso(aviso) }
            if lista.isEmpty {
                Text(
                    filtroElegido == .mias
                        ? "Aún no has importado ninguna ruta." : "No hay rutas."
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
            Rejilla(elementos: lista, porFila: porFila) { r in
                if let (_, ruta, guardada) = porID[r.id] {
                    TarjetaRuta(
                        ruta: r, perfil: ruta,
                        rodar: {
                            entorno.prepararRodaje(
                                nil, ruta: ruta,
                                nombre: [r.nombre, r.subtitulo].compactMap { $0 }.joined(separator: " "))
                            abrirRodaje()
                        },
                        borrar: guardada.map { g in { borrar(g) } })
                }
            }
        }
        .onAppear { mias = entorno.rutas.todas() }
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
        mias = entorno.rutas.todas()
        if fallos.isEmpty, filtroElegido == .clasicas { filtro = FiltroRutas.todas.rawValue }
    }

    private func borrar(_ g: CarpetaRutas.Guardada) {
        try? entorno.rutas.borrar(g)
        mias = entorno.rutas.todas()
    }
}

/// Una ruta: nombre, vertiente, si es clásica o mía, datos (con la dureza) y perfil por pendiente.
private struct TarjetaRuta: View {
    let ruta: RutaCatalogo
    let perfil: Ruta
    let rodar: () -> Void
    let borrar: (() -> Void)?

    var body: some View {
        Tarjeta {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                HStack(alignment: .firstTextBaseline, spacing: Espacio.e3) {
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        Text(ruta.nombre).estilo(.titulo).foregroundStyle(Paleta.texto)
                        Text(
                            [ruta.origen == .clasica ? "Clásica" : "Mía", ruta.subtitulo].compactMap { $0 }
                                .joined(separator: " · ")
                        )
                        .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                    }
                    Spacer()
                    Button("Rodar", action: rodar).buttonStyle(.secundario)
                    if let borrar { Button("Borrar", action: borrar).buttonStyle(.secundario) }
                }
                FilaFlexible {
                    DatoMono("Distancia", Formato.distancia(ruta.distancia))
                    DatoMono("Desnivel", Medida(valor: Formato.entero(ruta.desnivel), unidad: "m"))
                    DatoMono("Dureza", Medida(valor: Formato.decimal(ruta.dureza, cifras: 1), unidad: ""))
                    DatoMono(
                        "Altitud",
                        Medida(
                            valor: "\(Formato.entero(perfil.altitudMinima))–\(Formato.entero(perfil.altitudMaxima))",
                            unidad: "m"))
                }
                PerfilEtapa(PerfilBarras(tramos: perfil.tramos(cada: 100), barras: 60), coloreado: .pendiente)
                    .frame(height: 80)
            }
        }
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
