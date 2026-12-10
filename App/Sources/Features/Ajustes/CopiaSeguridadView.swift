import SommetData
import SommetDesign
import SommetFIT
import SommetKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Exportar todo (perfil, plan, sesiones con sus muestras y .fit) a una carpeta, e importarla.
struct CopiaSeguridadView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.modelContext) private var context
    @State private var exportando: CarpetaCopia?
    @State private var importando = false
    @State private var mensaje: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            Text(
                "Una carpeta con todo: perfil, bicis, entrenos importados, sesiones con sus muestras y su .fit, salidas y la semana del plan. Importarla suma lo que falte, sin duplicar."
            )
            .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            HStack(spacing: Espacio.e3) {
                Button("Exportar todo") { exportar() }.buttonStyle(.secundario)
                Button("Importar copia") { importando = true }.buttonStyle(.secundario)
            }
            if let mensaje { Aviso(mensaje) }
        }
        .fileExporter(
            isPresented: Binding(get: { exportando != nil }, set: { if !$0 { exportando = nil } }),
            document: exportando, contentType: .folder, defaultFilename: nombre
        ) { resultado in
            mensaje =
                if case .failure = resultado { "No se pudo guardar la copia. Prueba en otra carpeta." } else { nil }
            exportando = nil
        }
        .fileImporter(isPresented: $importando, allowedContentTypes: [.folder]) { importar($0) }
    }

    private var nombre: String {
        "SOMMET-copia-\(Date.now.formatted(.iso8601.year().month().day()))"
    }

    private func exportar() {
        do {
            let wrapper = try Copias.crear(
                context: context, carpetaSesiones: entorno.carpetaSesiones,
                plan: .init(inicio: entorno.preferencias.inicioPlan, movidas: entorno.preferencias.sesionesMovidas)
            ) { url in
                guard let grabada = try? GrabadorSesion.leer(url) else { return nil }
                let resumen = ResumenSesion(
                    muestras: grabada.muestras, ftp: grabada.cabecera.ftp, fcMax: nil, limitesZonasPotencia: [],
                    limitesZonasPulso: [])
                return CodificadorFIT.codificar(
                    cabecera: grabada.cabecera, muestras: grabada.muestras, resumen: resumen)
            }
            exportando = CarpetaCopia(wrapper: wrapper)
        } catch {
            mensaje = "No se pudo preparar la copia: \(error.localizedDescription)"
        }
    }

    private func importar(_ resultado: Result<URL, any Error>) {
        guard case .success(let url) = resultado else {
            mensaje = "No se pudo abrir la carpeta. Prueba otra vez."
            return
        }
        let acceso = url.startAccessingSecurityScopedResource()
        defer { if acceso { url.stopAccessingSecurityScopedResource() } }
        do {
            let r = try Copias.restaurar(desde: url, context: context, carpetaSesiones: entorno.carpetaSesiones)
            if entorno.preferencias.inicioPlan == nil, let inicio = r.plan.inicio {
                entorno.preferencias.inicioPlan = inicio
                entorno.preferencias.sesionesMovidas = r.plan.movidas
            }
            entorno.actualizarForma()
            entorno.publicarPlanSiCambia()
            mensaje =
                "Copia importada: \(r.sesionesNuevas) sesiones nuevas"
                + (r.sesionesRepetidas > 0 ? " (\(r.sesionesRepetidas) ya estaban)." : ".")
        } catch let error as Copias.Error {
            mensaje = error.mensaje
        } catch {
            mensaje = "No se pudo importar: \(error.localizedDescription)"
        }
    }
}

/// La carpeta de la copia, lista para guardar con el panel del sistema.
struct CarpetaCopia: FileDocument {
    static var readableContentTypes: [UTType] { [.folder] }
    /// `FileWrapper` no es `Sendable`, pero este no se modifica después de crearlo: solo se entrega
    /// tal cual al panel de guardar, así que compartirlo entre hilos es seguro.
    nonisolated(unsafe) let wrapper: FileWrapper

    init(wrapper: FileWrapper) {
        self.wrapper = wrapper
    }

    init(configuration: ReadConfiguration) throws {
        wrapper = configuration.file
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { wrapper }
}
