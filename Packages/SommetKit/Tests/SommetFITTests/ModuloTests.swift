import Testing

@testable import SommetFIT

@Suite("SommetFIT")
struct ModuloTests {
    @Test("Registra con su propia categoría")
    func categoria() {
        #expect(Modulo.categoria == .fit)
    }
}
