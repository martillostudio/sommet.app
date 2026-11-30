import Testing

@testable import SommetKit

@Suite("Registro")
struct RegistroTests {
    @Test("El subsistema es app.sommet")
    func subsistema() {
        #expect(Registro.subsistema == "app.sommet")
    }

    @Test("Cada módulo tiene su propia categoría")
    func categoriasDistintas() {
        let valores = Registro.Categoria.allCases.map(\.rawValue)
        #expect(Set(valores).count == valores.count)
        #expect(Modulo.categoria == .kit)
    }
}
