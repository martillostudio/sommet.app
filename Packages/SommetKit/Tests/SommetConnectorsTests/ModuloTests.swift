import Testing

@testable import SommetConnectors

@Suite("SommetConnectors")
struct ModuloTests {
    @Test("Registra con su propia categoría")
    func categoria() {
        #expect(Modulo.categoria == .conectores)
    }
}
