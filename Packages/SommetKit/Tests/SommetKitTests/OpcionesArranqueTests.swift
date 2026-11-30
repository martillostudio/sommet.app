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
