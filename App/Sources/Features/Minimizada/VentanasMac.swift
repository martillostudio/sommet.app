#if os(macOS)
    import AppKit
    import SommetDesign
    import SwiftUI

    /// El rodaje minimizado dentro de la única ventana de la app. Doble clic (o «Abrir») vuelve al rodaje.
    struct MiniVentana: View {
        @Environment(Entorno.self) private var entorno
        let formato: FormatoMini
        @State private var encima = false

        var body: some View {
            MiniRodaje(formato: formato)
                .overlay(alignment: formato == .flotante ? .bottomTrailing : .trailing) {
                    if encima {
                        Button {
                            entorno.ventana = .rodaje
                        } label: {
                            Text("Abrir").estilo(.etiqueta).foregroundStyle(Paleta.texto)
                                .padding(.horizontal, Espacio.e2)
                                .padding(.vertical, Espacio.e1)
                                .background(Paleta.superficie)
                                .overlay(Rectangle().stroke(Paleta.filete, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .padding(Espacio.e2)
                    }
                }
                .onTapGesture(count: 2) { entorno.ventana = .rodaje }
                .onHover { encima = $0 }
                .help("Doble clic para volver al rodaje")
                .ignoresSafeArea()
        }
    }

    /// Adapta la única ventana de la app a lo que enseña: normal para la app y el rodaje; pequeña,
    /// sin barra de título y siempre encima (también sobre apps a pantalla completa y en todos los
    /// escritorios) para el rodaje minimizado. Al volver recupera el tamaño y el sitio de antes.
    /// (`.windowLevel(.floating)` necesita macOS 15; aquí vale para 14.)
    struct ControlVentana: NSViewRepresentable {
        let modo: ModoVentana

        func makeNSView(context: Context) -> Vista { Vista() }
        func updateNSView(_ vista: Vista, context: Context) { vista.cambiar(a: modo) }

        @MainActor
        final class Vista: NSView {
            private var modo: ModoVentana = .app
            private var normal: EstadoNormal?

            /// Lo que se cambia al minimizar, para dejarlo igual al volver.
            private struct EstadoNormal {
                var marco: NSRect
                var estilo: NSWindow.StyleMask
                var nivel: NSWindow.Level
                var comportamiento: NSWindow.CollectionBehavior
                var tituloTransparente: Bool
                var titulo: NSWindow.TitleVisibility
                var movible: Bool
                var tamanoMinimo: NSSize
            }

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                NotificationCenter.default.removeObserver(self)
                guard let window else { return }
                NotificationCenter.default.addObserver(
                    self, selector: #selector(salioDePantallaCompleta),
                    name: NSWindow.didExitFullScreenNotification, object: window)
                ajustar()
            }

            func cambiar(a nuevo: ModoVentana) {
                guard nuevo != modo else { return }
                modo = nuevo
                // Después de que SwiftUI ponga el contenido nuevo (y su tamaño mínimo).
                DispatchQueue.main.async { [weak self] in self?.ajustar() }
            }

            @objc private func salioDePantallaCompleta() { ajustar() }

            private func ajustar() {
                guard let window else { return }
                if case .mini(let formato) = modo {
                    minimizar(window, formato: formato)
                } else {
                    restaurar(window)
                }
            }

            private func minimizar(_ window: NSWindow, formato: FormatoMini) {
                // Desde pantalla completa, primero se sale; se sigue al recibir el aviso.
                if window.styleMask.contains(.fullScreen) {
                    window.toggleFullScreen(nil)
                    return
                }
                if normal == nil {
                    normal = EstadoNormal(
                        marco: window.frame, estilo: window.styleMask, nivel: window.level,
                        comportamiento: window.collectionBehavior,
                        tituloTransparente: window.titlebarAppearsTransparent, titulo: window.titleVisibility,
                        movible: window.isMovableByWindowBackground, tamanoMinimo: window.contentMinSize)
                }
                window.styleMask.insert(.fullSizeContentView)
                window.styleMask.remove(.resizable)
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                botones(window, visibles: false)
                window.level = .floating
                window.collectionBehavior.formUnion([.canJoinAllSpaces, .fullScreenAuxiliary])
                window.isMovableByWindowBackground = true

                let tamano: NSSize
                switch formato {
                case .flotante: tamano = NSSize(width: 320, height: 180)
                case .barra:
                    let ancho = window.contentView?.fittingSize.width ?? 0
                    tamano = NSSize(width: max(560, ancho), height: 44)
                }
                window.contentMinSize = tamano
                // Arriba a la derecha (flotante) o arriba en el centro (barra) de la pantalla.
                let pantalla = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
                let margen: CGFloat = 16
                let x =
                    formato == .flotante
                    ? pantalla.maxX - tamano.width - margen
                    : pantalla.midX - tamano.width / 2
                let origen = NSPoint(x: x, y: pantalla.maxY - tamano.height - margen)
                window.setFrame(NSRect(origin: origen, size: tamano), display: true, animate: true)
            }

            private func restaurar(_ window: NSWindow) {
                guard let estado = normal else { return }
                normal = nil
                window.styleMask = estado.estilo
                window.titlebarAppearsTransparent = estado.tituloTransparente
                window.titleVisibility = estado.titulo
                botones(window, visibles: true)
                window.level = estado.nivel
                window.collectionBehavior = estado.comportamiento
                window.isMovableByWindowBackground = estado.movible
                window.contentMinSize = estado.tamanoMinimo
                window.setFrame(estado.marco, display: true, animate: true)
            }

            private func botones(_ window: NSWindow, visibles: Bool) {
                for boton in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                    window.standardWindowButton(boton)?.isHidden = !visibles
                }
            }
        }
    }
#endif
