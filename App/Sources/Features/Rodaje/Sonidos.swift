import SommetKit

#if os(macOS)
    import AppKit
#else
    import AudioToolbox
#endif

/// Sonidos del rodaje con los del sistema (cuenta atrás, cambio de tramo y fin).
enum Sonidos {
    @MainActor
    static func reproducir(_ s: Sonido) {
        #if os(macOS)
            let nombre =
                switch s {
                case .cuentaAtras: "Tink"
                case .cambioDeTramo: "Glass"
                case .finDelEntreno: "Hero"
                case .aviso(let nivel): nivel == .alerta ? "Sosumi" : "Funk"
                }
            NSSound(named: NSSound.Name(nombre))?.play()
        #else
            let id: SystemSoundID =
                switch s {
                case .cuentaAtras: 1103
                case .cambioDeTramo: 1104
                case .finDelEntreno: 1025
                case .aviso(let nivel): nivel == .alerta ? 1005 : 1057
                }
            AudioServicesPlaySystemSound(id)
        #endif
    }
}
