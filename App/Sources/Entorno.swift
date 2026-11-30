import SommetBluetooth
import SommetData
import SommetDesign
import SommetKit
import SwiftData
import os

/// Composición de la app: datos y dispositivos según cómo se haya abierto.
@MainActor
final class Entorno {
    let contenedor: ModelContainer
    let opciones: OpcionesArranque
    let hub: DeviceHub?
    /// Solo en modo demo: para mandar pulsaciones desde el teclado.
    let simulados: SimDeviceProvider?
    /// Solo con `make captura`.
    let captura: BluetoothCapture?

    private let log = Registro.logger(.app)

    init(opciones: OpcionesArranque) {
        self.opciones = opciones
        Fuentes.registrar()
        // El modo demo no toca los datos de verdad: todo en memoria.
        contenedor = Self.abrirAlmacen(enMemoria: opciones.modoDemo || opciones.modoCaptura || opciones.modoGaleria)
        let context = contenedor.mainContext
        do {
            try ConfiguracionInicial.crearSiFalta(en: context)
        } catch {
            log.error("No se pudo crear la configuración inicial: \(String(describing: error), privacy: .public)")
        }

        if opciones.modoCaptura {
            log.notice("Arranque en modo captura")
            let captura = BluetoothCapture()
            captura.start()
            self.captura = captura
            hub = nil
            simulados = nil
            return
        }
        captura = nil

        let clock = SystemClock()
        let hub: DeviceHub
        if opciones.modoDemo {
            log.notice("Arranque en modo demo: dispositivos simulados (teclado: + − A B Y Z y flechas)")
            let perfil = try? RepositorioPerfil(context: context).perfil()
            let simulados = SimDeviceProvider(
                clock: clock, ftp: Double(perfil?.ftp ?? 185), maxHeartRate: Double(perfil?.fcMax ?? 185))
            hub = DeviceHub(
                provider: simulados, memory: InMemoryDeviceMemory(simulados.allRemembered), clock: clock)
            self.simulados = simulados
        } else {
            log.notice("Arranque con dispositivos reales")
            hub = DeviceHub(
                provider: BluetoothDeviceProvider(), memory: SwiftDataDeviceMemory(context: context), clock: clock)
            simulados = nil
        }
        let log = self.log
        hub.onButtonPress = { log.notice("Botón: \($0.names.joined(separator: " + "), privacy: .public)") }
        hub.onTrainerAvailabilityChanged = { log.notice("Rodillo \($0 ? "disponible" : "perdido", privacy: .public)") }
        hub.start()
        self.hub = hub
    }

    /// Tecla pulsada en modo demo. Devuelve `true` si era un botón de los mandos.
    func teclaDemo(_ tecla: String) -> Bool {
        guard let simulados, let boton = SimKeyMap.button(for: tecla) else { return false }
        simulados.press(boton)
        return true
    }

    private static func abrirAlmacen(enMemoria: Bool) -> ModelContainer {
        let log = Registro.logger(.app)
        do {
            return try Almacen.contenedor(enMemoria: enMemoria)
        } catch {
            // No debería pasar; si pasa, la app sigue funcionando sin guardar y lo deja en el log.
            log.fault("No se pudo abrir el almacén: \(String(describing: error), privacy: .public). Sigo en memoria.")
            do {
                return try Almacen.contenedor(enMemoria: true)
            } catch {
                fatalError("No se pudo crear ni un almacén en memoria: \(error)")
            }
        }
    }
}
