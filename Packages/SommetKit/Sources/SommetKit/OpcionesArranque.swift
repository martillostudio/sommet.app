/// Opciones que se leen de la línea de órdenes al abrir la app.
///
/// - `make demo` abre la app con `-demo`: dispositivos simulados en vez de hardware (llegan en F2.3).
/// - `make captura` la abre con `-captura`: conecta rodillo y mandos y apunta en el log
///   cada mensaje en bruto, para tener bytes reales con los que escribir tests.
/// - `make galeria` la abre con `-galeria`: catálogo de componentes de marca en día y noche.
public struct OpcionesArranque: Equatable, Sendable {
    public var modoDemo: Bool
    public var modoCaptura: Bool
    public var modoGaleria: Bool
    /// `-capturarPantallas <carpeta>`: guarda cada pantalla en PNG (día y noche) y cierra la app.
    public var carpetaCapturas: String?
    /// `-primeraConfiguracion`: enseña el asistente aunque ya se haya hecho (útil en modo demo).
    public var forzarPrimeraConfiguracion: Bool
    /// `-importarTaylor <carpeta>`: importa al abrir una exportación de taylor-zwift (para capturas y pruebas).
    public var carpetaImportarTaylor: String? = nil
    /// `-entrenarDemo <segundos>`: en modo demo, hace un entreno de punta a punta solo (empezar,
    /// rodar `segundos`, terminar y guardar) para probar el rodaje sin tocar la pantalla.
    public var segundosEntrenarDemo: Double? = nil

    public init(
        modoDemo: Bool = false, modoCaptura: Bool = false, modoGaleria: Bool = false, carpetaCapturas: String? = nil,
        forzarPrimeraConfiguracion: Bool = false
    ) {
        self.modoDemo = modoDemo
        self.modoCaptura = modoCaptura
        self.modoGaleria = modoGaleria
        self.carpetaCapturas = carpetaCapturas
        self.forzarPrimeraConfiguracion = forzarPrimeraConfiguracion
    }

    public init(argumentos: [String]) {
        let opciones = argumentos.dropFirst()
        self.modoDemo = opciones.contains("-demo")
        self.modoCaptura = opciones.contains("-captura")
        self.modoGaleria = opciones.contains("-galeria")
        self.forzarPrimeraConfiguracion = opciones.contains("-primeraConfiguracion")
        if let i = opciones.firstIndex(of: "-entrenarDemo"), opciones.index(after: i) < opciones.endIndex {
            self.segundosEntrenarDemo = Double(opciones[opciones.index(after: i)])
        }
        if let i = opciones.firstIndex(of: "-importarTaylor"), opciones.index(after: i) < opciones.endIndex {
            self.carpetaImportarTaylor = opciones[opciones.index(after: i)]
        }
        if let i = opciones.firstIndex(of: "-capturarPantallas"), opciones.index(after: i) < opciones.endIndex {
            self.carpetaCapturas = opciones[opciones.index(after: i)]
        } else {
            self.carpetaCapturas = nil
        }
    }
}
