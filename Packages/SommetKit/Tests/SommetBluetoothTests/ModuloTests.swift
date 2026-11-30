import Testing

@testable import SommetBluetooth

@Suite("SommetBluetooth")
struct ModuloTests {
    @Test("Registra con su propia categoría")
    func categoria() {
        #expect(Modulo.categoria == .bluetooth)
    }
}
