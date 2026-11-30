/// Opciones que se leen de la línea de órdenes al abrir la app.
///
/// - `make demo` abre la app con `-demo`: dispositivos simulados en vez de hardware (llegan en F2.3).
/// - `make captura` la abre con `-captura`: conecta rodillo y mandos y apunta en el log
///   cada mensaje en bruto, para tener bytes reales con los que escribir tests.
public struct OpcionesArranque: Equatable, Sendable {
    public var modoDemo: Bool
    public var modoCaptura: Bool

    public init(modoDemo: Bool = false, modoCaptura: Bool = false) {
        self.modoDemo = modoDemo
        self.modoCaptura = modoCaptura
    }

    public init(argumentos: [String]) {
        let opciones = argumentos.dropFirst()
        self.modoDemo = opciones.contains("-demo")
        self.modoCaptura = opciones.contains("-captura")
    }
}
