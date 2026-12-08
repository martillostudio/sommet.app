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
        #expect(p.inicioPlan == nil)
        #expect(p.sesionesMovidas.isEmpty)
    }

    @Test("Marchas: pendiente equivalente y piñón de 14 por defecto; se guardan")
    func marchas() {
        let d = defaults()
        let p = Preferencias(defaults: d)
        #expect(p.estrategiaMarchas == .pendienteEquivalente)
        #expect(p.pinonRodillo == 14)
        p.estrategiaMarchas = .vatiosVirtuales
        p.pinonRodillo = 12
        let otra = Preferencias(defaults: d)
        #expect(otra.estrategiaMarchas == .vatiosVirtuales)
        #expect(otra.pinonRodillo == 12)
    }

    @Test("Modo de rodaje libre: pendiente 0 por defecto; se guarda")
    func modoLibre() {
        let d = defaults()
        let p = Preferencias(defaults: d)
        #expect(p.modoLibre == .pendiente(0))
        p.modoLibre = .zonaPulso(3)
        #expect(Preferencias(defaults: d).modoLibre == .zonaPulso(3))
    }

    @Test("Plan al calendario de intervals.icu: apagado por defecto; se guarda con su firma")
    func planAlCalendario() {
        let d = defaults()
        let p = Preferencias(defaults: d)
        #expect(p.planAlCalendario == false)
        #expect(p.firmaPlanCalendario == nil)
        p.planAlCalendario = true
        p.firmaPlanCalendario = "a@1"
        let otra = Preferencias(defaults: d)
        #expect(otra.planAlCalendario)
        #expect(otra.firmaPlanCalendario == "a@1")
    }

    @Test("El inicio del plan y las sesiones movidas se guardan")
    func plan() {
        let d = defaults()
        let p = Preferencias(defaults: d)
        let lunes = Date(timeIntervalSince1970: 1_794_783_600)
        p.inicioPlan = lunes
        p.sesionesMovidas = ["s1-Sáb-z2-90": "Dom"]
        #expect(p.inicioMotor == nil)
        p.inicioMotor = lunes
        let otra = Preferencias(defaults: d)
        #expect(otra.inicioMotor == lunes)
        #expect(otra.inicioPlan == lunes)
        #expect(otra.sesionesMovidas == ["s1-Sáb-z2-90": "Dom"])
    }

    @Test("Avisos: apagados por defecto, a las 8:00; se guardan")
    func avisos() {
        let d = defaults()
        let p = Preferencias(defaults: d)
        #expect(!p.avisoDiario)
        #expect(!p.resumenSemanal)
        #expect(p.minutoAviso == 480)
        p.avisoDiario = true
        p.resumenSemanal = true
        p.minutoAviso = 7 * 60 + 30
        let otra = Preferencias(defaults: d)
        #expect(otra.avisoDiario && otra.resumenSemanal)
        #expect(otra.minutoAviso == 450)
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
