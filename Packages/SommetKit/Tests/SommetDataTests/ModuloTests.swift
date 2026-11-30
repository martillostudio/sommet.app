import Testing

@testable import SommetData

@Suite("SommetData")
struct ModuloTests {
    @Test("Registra con su propia categoría")
    func categoria() {
        #expect(Modulo.categoria == .datos)
    }
}
