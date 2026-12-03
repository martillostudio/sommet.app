import Foundation
import SommetKit
import UserNotifications
import os

/// Programa los avisos de SOMMET como notificaciones locales. Qué avisos tocan lo decide
/// `AvisosPlan` (SommetKit); aquí solo se piden permisos y se programan.
@MainActor
enum Notificaciones {
    private static let log = Registro.logger(.app)

    /// Pide permiso para avisar. Devuelve si se concedió.
    static func pedirPermiso() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            log.error("Permiso de avisos: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// Borra los avisos pendientes de SOMMET y programa estos.
    static func programar(_ avisos: [AvisoProgramado]) async {
        let centro = UNUserNotificationCenter.current()
        let pendientes = await centro.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(AvisosPlan.prefijo) }
        centro.removePendingNotificationRequests(withIdentifiers: pendientes)
        let calendario = Calendar.current
        for aviso in avisos {
            let contenido = UNMutableNotificationContent()
            contenido.title = aviso.titulo
            contenido.body = aviso.cuerpo
            contenido.sound = .default
            let cuando = calendario.dateComponents([.year, .month, .day, .hour, .minute], from: aviso.fecha)
            let peticion = UNNotificationRequest(
                identifier: aviso.id, content: contenido,
                trigger: UNCalendarNotificationTrigger(dateMatching: cuando, repeats: false))
            do {
                try await centro.add(peticion)
            } catch {
                log.error(
                    "No se pudo programar «\(aviso.titulo, privacy: .public)»: \(String(describing: error), privacy: .public)"
                )
            }
        }
        log.notice("Avisos programados: \(avisos.count)")
    }
}
