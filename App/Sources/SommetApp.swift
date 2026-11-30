import SommetBluetooth
import SommetDesign
import SommetKit
import SwiftUI
import os

private let log = Registro.logger(.app)

@main
struct SommetApp: App {
    private let opciones = OpcionesArranque(argumentos: ProcessInfo.processInfo.arguments)
    /// Solo con `make captura`: conecta rodillo y mandos y apunta cada mensaje en bruto.
    private let captura: BluetoothCapture?

    init() {
        if opciones.modoCaptura {
            log.notice("Arranque en modo captura")
            let captura = BluetoothCapture()
            captura.start()
            self.captura = captura
        } else {
            captura = nil
            if opciones.modoDemo {
                log.notice("Arranque en modo demo: se usarán dispositivos simulados")
            } else {
                log.notice("Arranque con dispositivos reales")
            }
        }
    }

    var body: some Scene {
        WindowGroup("SOMMET") {
            RaizView()
        }
        #if os(macOS)
            .defaultSize(width: 1100, height: 720)
        #endif
    }
}
