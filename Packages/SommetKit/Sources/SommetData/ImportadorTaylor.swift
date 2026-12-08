import Foundation
import SommetKit
import SwiftData

extension Sesion {
    /// Copia en la sesión las métricas calculadas por SOMMET.
    public func aplicar(_ r: ResumenSesion, ftp: Int) {
        duracionSegundos = Double(r.segundos)
        distanciaMetros = r.distancia
        kilojulios = r.kilojulios
        potenciaMedia = r.potenciaMedia.map(Double.init)
        potenciaNormalizada = r.potenciaNormalizada
        factorIntensidad = r.factorIntensidad
        tss = r.tss
        fcMedia = r.pulsoMedio.map(Double.init)
        fcMaxima = r.pulsoMaximo.map(Double.init)
        cadenciaMedia = r.cadenciaMedia.map(Double.init)
        ftpUsado = ftp
    }
}

/// Trae a SOMMET las actividades y el perfil de `taylor-zwift` (exportados con `make exportar-taylor`).
///
/// Cada actividad pasa a una `Sesion` con las métricas **calculadas por SOMMET** y sus muestras a un
/// archivo `.sesion` con el mismo id; importar otra vez no duplica nada.
@MainActor
public struct ImportadorTaylor {
    public struct Fila: Equatable, Sendable {
        public let nombre: String
        public let fecha: Date
        public let tssSommet: Double?
        /// El que enseñaba `taylor-zwift`, para comparar.
        public let tssTaylor: Double?
    }

    public struct Resultado: Equatable, Sendable {
        public var importadas: [Fila] = []
        public var yaEstaban = 0
        public var fallidas: [String] = []
    }

    let context: ModelContext
    let carpetaSesiones: URL

    public init(context: ModelContext, carpetaSesiones: URL) {
        self.context = context
        self.carpetaSesiones = carpetaSesiones
    }

    public func importar(_ exportacion: ExportacionTaylor) throws -> Resultado {
        var resultado = Resultado(fallidas: exportacion.fallidos)
        let perfil = try RepositorioPerfil(context: context).perfil()
        let repo = RepositorioSesiones(context: context)
        for actividad in exportacion.actividades {
            let archivo = "\(actividad.id.uuidString).\(GrabadorSesion.extensionArchivo)"
            if try yaImportada(archivo) {
                resultado.yaEstaban += 1
                continue
            }
            do {
                let muestras = actividad.muestras
                let grabador = try GrabadorSesion(carpeta: carpetaSesiones, cabecera: actividad.cabecera)
                try grabador.anadir(muestras, en: 0)
                try grabador.terminar(en: actividad.start.addingTimeInterval(muestras.last?.reloj ?? 0))

                let resumen = ResumenSesion(
                    muestras: muestras, ftp: actividad.ftp, fcMax: perfil.fcMax,
                    limitesZonasPotencia: perfil.limitesZonasPotencia, limitesZonasPulso: perfil.limitesZonasPulso)
                let sesion = Sesion(fecha: actividad.start)
                sesion.nombre = actividad.name
                sesion.entrenoID = Workout.idDeSesion(grabado: actividad.workoutID, nombre: actividad.name)
                sesion.aplicar(resumen, ftp: actividad.ftp)
                sesion.archivoMuestras = archivo
                sesion.notas = "Importada de taylor-zwift."
                try repo.guardar(sesion: sesion)
                if let idRemoto = actividad.intervalsActivityID {
                    try repo.marcarSubida(sesion, conector: .intervals, estado: .subida, idRemoto: idRemoto)
                }
                resultado.importadas.append(
                    Fila(
                        nombre: actividad.name, fecha: actividad.start, tssSommet: resumen.tss,
                        tssTaylor: exportacion.resumenTaylor[actividad.id]?.tss))
            } catch {
                resultado.fallidas.append(actividad.name)
            }
        }
        return resultado
    }

    /// FTP, peso, FC máxima y desarrollo de la bici activa.
    public func aplicarPerfil(_ p: PerfilTaylor) throws {
        let repo = RepositorioPerfil(context: context)
        let perfil = try repo.perfil()
        if let ftp = p.ftp { perfil.ftp = ftp }
        if let peso = p.pesoKg { perfil.pesoKg = peso }
        if let fcMax = p.fcMax { perfil.fcMax = fcMax }
        try repo.guardar()
        let bicis = RepositorioBicis(context: context)
        if let id = p.desarrollo, let preset = DrivetrainPreset.all.first(where: { $0.id == id }),
            let bici = try bicis.activa(), bici.desarrollo?.predefinido != id
        {
            try bicis.cambiarDesarrollo(bici, a: preset)
        }
    }

    private func yaImportada(_ archivo: String) throws -> Bool {
        let nombre: String? = archivo
        let descriptor = FetchDescriptor<Sesion>(predicate: #Predicate { $0.archivoMuestras == nombre })
        return try context.fetchCount(descriptor) > 0
    }
}
