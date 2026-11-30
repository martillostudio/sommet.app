import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

/// Ajustes → Importar de taylor-zwift: actividades a Historial y, si se quiere, el perfil.
struct ImportarTaylorView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.modelContext) private var context
    @State private var eligiendo = false
    @State private var resultado: ImportadorTaylor.Resultado?
    @State private var perfil: PerfilTaylor?
    @State private var perfilAplicado = false
    @State private var aviso: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            Text("Trae tus actividades a Historial, con sus métricas calculadas por SOMMET, y si quieres tu perfil.")
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            Text(
                "1. En la terminal, en la carpeta del proyecto: make exportar-taylor\n2. Elige la carpeta «SOMMET-desde-taylor» del Escritorio."
            )
            .estilo(.texto).foregroundStyle(Paleta.texto)
            .fixedSize(horizontal: false, vertical: true)
            Button("Elegir carpeta…") { eligiendo = true }.buttonStyle(.secundario)
            if let aviso { Aviso(aviso) }

            if let resultado {
                Text(resumen(resultado)).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                if !resultado.importadas.isEmpty {
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        HStack {
                            Text("Actividad").frame(maxWidth: .infinity, alignment: .leading)
                            Text("TSS SOMMET").frame(width: 110, alignment: .trailing)
                            Text("taylor-zwift").frame(width: 110, alignment: .trailing)
                        }
                        .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                        ForEach(resultado.importadas, id: \.fecha) { fila in
                            HStack {
                                Text(fila.nombre).estilo(.texto).foregroundStyle(Paleta.texto)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(fila.tssSommet.map { Formato.decimal($0, cifras: 1) } ?? Formato.sinDato)
                                    .frame(width: 110, alignment: .trailing)
                                Text(fila.tssTaylor.map { Formato.entero($0) } ?? Formato.sinDato)
                                    .frame(width: 110, alignment: .trailing)
                            }
                            .estilo(.dato).font(EstiloTexto.dato.font(tamano: 15)).foregroundStyle(Paleta.texto)
                        }
                    }
                }
            }

            if let perfil, !perfilAplicado {
                Tarjeta {
                    VStack(alignment: .leading, spacing: Espacio.e3) {
                        Text("Perfil de taylor-zwift").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                        Text(descripcion(perfil)).estilo(.texto).foregroundStyle(Paleta.texto)
                        Button("Usar este perfil") { aplicar(perfil) }.buttonStyle(.primario)
                    }
                }
            }
            if perfilAplicado {
                Text("Perfil actualizado.").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
            }
        }
        .fileImporter(isPresented: $eligiendo, allowedContentTypes: [.folder]) { importar($0) }
    }

    private func importar(_ eleccion: Result<URL, any Error>) {
        guard case .success(let carpeta) = eleccion else { return }
        let acceso = carpeta.startAccessingSecurityScopedResource()
        defer { if acceso { carpeta.stopAccessingSecurityScopedResource() } }
        do {
            let exportacion = try ExportacionTaylor(carpeta: carpeta)
            resultado = try ImportadorTaylor(context: context, carpetaSesiones: entorno.carpetaSesiones)
                .importar(exportacion)
            perfil = exportacion.perfil
            perfilAplicado = false
            aviso = nil
        } catch ExportacionTaylor.Error.sinActividades {
            aviso =
                "En esa carpeta no hay actividades de taylor-zwift. Ejecuta make exportar-taylor y elige «SOMMET-desde-taylor»."
        } catch {
            aviso = "No se pudo importar: \(error.localizedDescription). Vuelve a exportar y prueba otra vez."
        }
    }

    private func aplicar(_ perfil: PerfilTaylor) {
        do {
            try ImportadorTaylor(context: context, carpetaSesiones: entorno.carpetaSesiones).aplicarPerfil(perfil)
            perfilAplicado = true
        } catch {
            aviso = "No se pudo actualizar el perfil. Prueba otra vez."
        }
    }

    private func resumen(_ r: ImportadorTaylor.Resultado) -> String {
        var partes = ["\(r.importadas.count) importadas"]
        if r.yaEstaban > 0 { partes.append("\(r.yaEstaban) ya estaban") }
        if !r.fallidas.isEmpty { partes.append("no se pudieron leer: \(r.fallidas.joined(separator: ", "))") }
        return partes.joined(separator: " · ")
    }

    private func descripcion(_ p: PerfilTaylor) -> String {
        var partes: [String] = []
        if let ftp = p.ftp { partes.append("FTP \(Formato.potencia(ftp).texto)") }
        if let peso = p.pesoKg { partes.append("\(Formato.decimal(peso, cifras: 1))\(Formato.espacio)kg") }
        if let fc = p.fcMax { partes.append("FC máx. \(Formato.pulso(fc).texto)") }
        if let d = p.desarrollo, let preset = DrivetrainPreset.all.first(where: { $0.id == d }) {
            partes.append(preset.name)
        }
        return partes.joined(separator: " · ")
    }
}
