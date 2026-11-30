/// Opciones que se leen de la línea de órdenes al abrir la app.
///
/// `make demo` abre la app con `-demo`: dispositivos simulados en vez de hardware (llegan en F2.3).
public struct OpcionesArranque: Equatable, Sendable {
    public var modoDemo: Bool

    public init(modoDemo: Bool = false) {
        self.modoDemo = modoDemo
    }

    public init(argumentos: [String]) {
        self.modoDemo = argumentos.dropFirst().contains("-demo")
    }
}
