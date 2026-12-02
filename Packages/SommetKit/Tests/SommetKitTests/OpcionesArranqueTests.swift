import Testing

@testable import SommetKit

@Suite("Opciones de arranque")
struct OpcionesArranqueTests {
    @Test("Sin argumentos arranca con hardware real")
    func porDefecto() {
        let opciones = OpcionesArranque(argumentos: ["/Applications/Sommet.app/Contents/MacOS/Sommet"])
        #expect(opciones.modoDemo == false)
    }

    @Test("-demo activa el modo demo")
    func demo() {
        let opciones = OpcionesArranque(argumentos: ["Sommet", "-demo"])
        #expect(opciones.modoDemo)
    }

    @Test("Ignora argumentos que solo se parecen")
    func parecidos() {
        let opciones = OpcionesArranque(argumentos: ["Sommet", "-demos", "demo", "--demo-no"])
        #expect(opciones.modoDemo == false)
    }
}

@Suite("Opciones de arranque: captura")
struct OpcionesCapturaTests {
    @Test("-captura activa el modo captura")
    func captura() {
        let opciones = OpcionesArranque(argumentos: ["Sommet", "-captura"])
        #expect(opciones.modoCaptura)
        #expect(opciones.modoDemo == false)
    }

    @Test("Por defecto no captura")
    func porDefecto() {
        #expect(OpcionesArranque(argumentos: ["Sommet"]).modoCaptura == false)
    }
}

@Suite("Opciones de arranque: galería")
struct OpcionesGaleriaTests {
    @Test("-galeria abre la galería")
    func galeria() {
        #expect(OpcionesArranque(argumentos: ["Sommet", "-galeria"]).modoGaleria)
        #expect(OpcionesArranque(argumentos: ["Sommet"]).modoGaleria == false)
    }
}

@Suite("Opciones de arranque: capturas de pantalla")
struct OpcionesCapturasTests {
    @Test("-capturarPantallas <carpeta>")
    func carpeta() {
        let o = OpcionesArranque(argumentos: ["Sommet", "-capturarPantallas", "/tmp/x"])
        #expect(o.carpetaCapturas == "/tmp/x")
        #expect(OpcionesArranque(argumentos: ["Sommet", "-capturarPantallas"]).carpetaCapturas == nil)
        #expect(OpcionesArranque(argumentos: ["Sommet"]).carpetaCapturas == nil)
    }

    @Test("-primeraConfiguracion fuerza el asistente")
    func primera() {
        #expect(OpcionesArranque(argumentos: ["Sommet", "-primeraConfiguracion"]).forzarPrimeraConfiguracion)
        #expect(!OpcionesArranque(argumentos: ["Sommet"]).forzarPrimeraConfiguracion)
    }
}

@Suite("Opciones de arranque: importar de taylor-zwift")
struct OpcionesImportarTaylorTests {
    @Test("-importarTaylor <carpeta>")
    func carpeta() {
        #expect(
            OpcionesArranque(argumentos: ["Sommet", "-importarTaylor", "taylor"]).carpetaImportarTaylor == "taylor")
        #expect(OpcionesArranque(argumentos: ["Sommet"]).carpetaImportarTaylor == nil)
    }
}

@Suite("Opciones de arranque: entreno de prueba")
struct OpcionesEntrenarDemoTests {
    @Test("-entrenarDemo <segundos>")
    func segundos() {
        #expect(OpcionesArranque(argumentos: ["Sommet", "-demo", "-entrenarDemo", "40"]).segundosEntrenarDemo == 40)
        #expect(OpcionesArranque(argumentos: ["Sommet"]).segundosEntrenarDemo == nil)
    }
}
