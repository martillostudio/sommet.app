import Foundation
import Testing

@testable import SommetKit

@MainActor
@Suite("Preferencias")
struct PreferenciasTests {
    func defaults() -> UserDefaults {
        let nombre = "sommet.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: nombre) ?? .standard
        d.removePersistentDomain(forName: nombre)
        return d
    }

    @Test("Valores por defecto")
    func porDefecto() {
        let p = Preferencias(defaults: defaults())
        #expect(p.tema == .auto)
        #expect(p.estacionFijada == nil)
        #expect(p.mapaBotones == .porDefecto)
        #expect(!p.modoDemo)
        #expect(!p.primeraConfiguracionHecha)
        #expect(p.sonidos)
    }

    @Test("Lo que se cambia se guarda y se recupera al volver a abrir")
    func persistencia() {
        let d = defaults()
        let p = Preferencias(defaults: d)
        p.tema = .noche
        p.estacionFijada = .verano
        p.modoDemo = true
        p.primeraConfiguracionHecha = true
        p.sonidos = false
        var mapa = MapaBotones.porDefecto
        mapa.asignar(.up, a: .marchaMas)
        p.mapaBotones = mapa

        let otra = Preferencias(defaults: d)
        #expect(otra.tema == .noche)
        #expect(otra.estacionFijada == .verano)
        #expect(otra.modoDemo)
        #expect(otra.primeraConfiguracionHecha)
        #expect(!otra.sonidos)
        #expect(otra.mapaBotones == mapa)

        otra.estacionFijada = nil
        #expect(Preferencias(defaults: d).estacionFijada == nil)
    }
}
