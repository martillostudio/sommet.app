#if os(macOS)
    import AppKit
    import SwiftUI

    enum VentanaMini {
        static let flotante = "rodaje-flotante"
        static let barra = "rodaje-barra"
    }

    /// Pone la ventana que contiene esta vista siempre encima, también sobre apps a pantalla completa
    /// y en todos los escritorios. (`.windowLevel(.floating)` necesita macOS 15; aquí vale para 14.)
    struct SiempreEncima: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView { Accesor() }
        func updateNSView(_ nsView: NSView, context: Context) {}

        private final class Accesor: NSView {
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                guard let window else { return }
                window.level = .floating
                window.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
                window.isMovableByWindowBackground = true
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.standardWindowButton(.miniaturizeButton)?.isHidden = true
                window.standardWindowButton(.zoomButton)?.isHidden = true
            }
        }
    }
#endif
