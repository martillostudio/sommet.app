import SommetBluetooth
import SommetKit
import os

/// Composición de la app: qué dispositivos se usan según cómo se haya abierto.
@MainActor
final class Entorno {
    let hub: DeviceHub?
    /// Solo en modo demo: para mandar pulsaciones desde el teclado.
    let simulados: SimDeviceProvider?
    /// Solo con `make captura`.
    let captura: BluetoothCapture?

    private let log = Registro.logger(.app)

    init(opciones: OpcionesArranque) {
        let clock = SystemClock()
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
        let hub: DeviceHub
        if opciones.modoDemo {
            log.notice("Arranque en modo demo: dispositivos simulados (teclado: + − A B Y Z y flechas)")
            // TODO(F2.6): FTP y FC máxima del perfil.
            let simulados = SimDeviceProvider(clock: clock, ftp: 185, maxHeartRate: 185)
            hub = DeviceHub(
                provider: simulados, memory: InMemoryDeviceMemory(simulados.allRemembered), clock: clock)
            self.simulados = simulados
        } else {
            log.notice("Arranque con dispositivos reales")
            hub = DeviceHub(provider: BluetoothDeviceProvider(), memory: UserDefaultsDeviceMemory(), clock: clock)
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
}
