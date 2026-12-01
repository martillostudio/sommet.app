import Foundation
import SommetData
import SommetFIT
import SommetKit
import SwiftData

/// Cola de subidas: cada sesión se sube a intervals.icu (siempre) y a Strava o Garmin si están
/// disponibles. El estado de cada subida se guarda en SwiftData (`SubidaSesion`), así que sobrevive
/// a cerrar la app; lo que falla por falta de red o por el servidor se reintenta solo con espera
/// creciente, y lo que necesita al usuario (clave incorrecta, archivo rechazado) espera a que actúe.
@MainActor
public final class ColaSubidas {
    let context: ModelContext
    let carpetaSesiones: URL
    let conectores: [any ConectorSubida]
    let reloj: any AppClock
    let politica: PoliticaReintentos
    private let log = Registro.logger(.conectores)
    private var procesando = false

    public init(
        context: ModelContext, carpetaSesiones: URL, conectores: [any ConectorSubida], reloj: any AppClock,
        politica: PoliticaReintentos = PoliticaReintentos()
    ) {
        self.context = context
        self.carpetaSesiones = carpetaSesiones
        self.conectores = conectores
        self.reloj = reloj
        self.politica = politica
    }

    /// Pone una sesión en cola: intervals.icu siempre; Strava si está disponible y, si no, Garmin.
    public func encolar(_ sesion: Sesion) throws {
        let repo = RepositorioSesiones(context: context)
        var destinos: [Conector] = [.intervals]
        let listos = Set(conectores.filter { $0.disponibilidad == .listo }.map(\.conector))
        if listos.contains(.strava) {
            destinos.append(.strava)
        } else if listos.contains(.garmin) {
            destinos.append(.garmin)
        }
        for destino in destinos where sesion.estadoSubida(destino) != .subida {
            try repo.marcarSubida(sesion, conector: destino, estado: .pendiente, fecha: reloj.date)
        }
    }

    /// Vuelve a poner en cola lo que falló (p. ej. tras corregir la clave).
    public func reintentarTodo() throws {
        let fallidas = [EstadoSubida.error.rawValue, EstadoSubida.necesitaAccion.rawValue]
        for subida in try context.fetch(FetchDescriptor<SubidaSesion>()) where fallidas.contains(subida.estado) {
            subida.estado = EstadoSubida.pendiente.rawValue
            subida.actualizado = reloj.date
        }
        try context.save()
    }

    /// Sube lo que toque ahora. Se puede llamar a menudo: lo que aún no toca reintentar, se salta.
    public func procesar() async {
        guard !procesando else { return }
        procesando = true
        defer { procesando = false }
        let repo = RepositorioSesiones(context: context)
        for conector in conectores where conector.disponibilidad == .listo {
            let pendientes = (try? repo.pendientesDeSubir(a: conector.conector)) ?? []
            for sesion in pendientes where toca(sesion, conector.conector) {
                await subir(sesion, con: conector, repo: repo)
            }
        }
    }

    private func toca(_ sesion: Sesion, _ conector: Conector) -> Bool {
        guard let subida = sesion.subidas?.first(where: { $0.conector == conector.rawValue }) else { return false }
        guard subida.estado == EstadoSubida.error.rawValue else { return true }
        return reloj.date.timeIntervalSince(subida.actualizado) >= politica.espera(intentos: subida.intentos)
    }

    private func subir(_ sesion: Sesion, con conector: any ConectorSubida, repo: RepositorioSesiones) async {
        let destino = conector.conector
        do {
            try repo.marcarSubida(sesion, conector: destino, estado: .subiendo, fecha: reloj.date)
            guard let archivo = sesion.archivoMuestras,
                let grabada = try? GrabadorSesion.leer(carpetaSesiones.appendingPathComponent(archivo))
            else {
                try repo.marcarSubida(
                    sesion, conector: destino, estado: .necesitaAccion,
                    error: "No se encuentra el archivo de muestras de esta sesión: no se puede subir.",
                    fecha: reloj.date)
                return
            }
            let ftp = sesion.ftpUsado ?? grabada.cabecera.ftp
            let resumen = ResumenSesion(
                muestras: grabada.muestras, ftp: ftp, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: [])
            let fit = CodificadorFIT.codificar(cabecera: grabada.cabecera, muestras: grabada.muestras, resumen: resumen)
            let datos = DatosSubida(id: grabada.cabecera.id, nombre: sesion.nombre, descripcion: "Rodillo con SOMMET.")
            let id = try await conector.subir(fit: fit, datos: datos)
            try repo.marcarSubida(sesion, conector: destino, estado: .subida, idRemoto: id, fecha: reloj.date)
            log.notice(
                "«\(sesion.nombre, privacy: .public)» subida a \(destino.nombre, privacy: .public): \(id, privacy: .public)"
            )
        } catch let error as ErrorSubida {
            let intentos = sesion.subidas?.first { $0.conector == destino.rawValue }?.intentos ?? 0
            let estado: EstadoSubida =
                error.reintentable && intentos < politica.maxIntentos ? .error : .necesitaAccion
            try? repo.marcarSubida(
                sesion, conector: destino, estado: estado, error: error.mensaje(destino), fecha: reloj.date)
            log.notice(
                "No se pudo subir «\(sesion.nombre, privacy: .public)»: \(error.mensaje(destino), privacy: .public)")
        } catch {
            try? repo.marcarSubida(
                sesion, conector: destino, estado: .error, error: error.localizedDescription, fecha: reloj.date)
        }
    }
}
