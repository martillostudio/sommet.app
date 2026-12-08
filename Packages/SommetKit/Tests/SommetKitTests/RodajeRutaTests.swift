import Foundation
import Testing

@testable import SommetKit

@Suite("Rodar una ruta en SIM")
struct RodajeRutaTests {
    static let fisica = FisicaRodaje(
        modelo: .carretera(pesoCiclistaKg: 75), estrategia: .pendienteEquivalente, relacionRodillo: 50.0 / 17)
    /// 1 km al 6 % y 0,5 km llano (la de `RutaTests`).
    static var ruta: Ruta {
        guard let r = try? Ruta(gpx: Data(RutaTests.gpx().utf8)) else { fatalError("el GPX de prueba no se lee") }
        return r
    }

    static func traza(fisica: Bool = true) -> TrazaEntreno {
        var t = TrazaEntreno(nil)
        t.sesion =
            fisica
            ? SesionEntreno(
                workout: nil, ftp: 200, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisica, ruta: Self.ruta)
            : SesionEntreno(workout: nil, ftp: 200, ruta: Self.ruta)
        return t
    }

    @Test("La pendiente sale de la ruta según la distancia recorrida")
    func pendiente() {
        var t = Self.traza()
        t.sesion.empezar(en: 0)
        t.pedalear(30)
        #expect(abs(t.sesion.pendiente - 6) < 0.5)
        #expect(abs((t.muestras.last?.pendiente ?? 0) - 6) < 0.5)
        #expect(t.sesion.libre == nil)
        #expect(t.sesion.usaMarchas)
        #expect(t.sesion.distanciaRestante! < Self.ruta.distancia)
    }

    @Test("Con física, la distancia es la de la bici virtual: 200 W al 6 %, y no la del rodillo")
    func velocidadVirtual() {
        var t = Self.traza()
        t.sesion.empezar(en: 0)
        t.pedalear(60)
        let v = Self.fisica.modelo.velocidad(potencia: 200, pendiente: t.sesion.pendiente) * 3.6
        #expect(abs((t.muestras.last?.velocidad ?? 0) - v) < 0.5)
        // El rodillo dice 30 km/h todo el rato; en 60 s eso serían 500 m.
        #expect(t.sesion.motor.distancia < 260)
        #expect(t.sesion.motor.distancia > 150)
    }

    @Test("La velocidad virtual no salta: tarda unos segundos en llegar (inercia)")
    func inercia() {
        var t = Self.traza()
        t.sesion.empezar(en: 0)
        t.pedalear(1)
        let final = Self.fisica.modelo.velocidad(potencia: 200, pendiente: 6) * 3.6
        #expect((t.muestras.last?.velocidad ?? 0) < final * 0.6)
    }

    @Test("Sin física (sin bici), la distancia es la del rodillo")
    func sinFisica() {
        var t = Self.traza(fisica: false)
        t.sesion.empezar(en: 0)
        t.pedalear(20)
        #expect(abs(t.sesion.motor.distancia - 20 * 30 / 3.6) < 5)
        if case .simulacion(let p) = t.objetivos.last {
            #expect(abs(p.gradePercent - 6) < 0.6)
        } else {
            Issue.record("se esperaba SIM")
        }
    }

    @Test("Al llegar al final: terminado, aviso de fin una vez y llano")
    func final() {
        var t = Self.traza(fisica: false)
        t.sesion.empezar(en: 0)
        t.pedalear(240)  // 30 km/h · 240 s = 2 km > 1,5 km
        #expect(t.sesion.entrenoTerminado)
        #expect(t.sonidos.filter { $0.1 == .finDelEntreno }.count == 1)
        #expect(t.sesion.pendiente == 0)
        #expect(t.sesion.distanciaRestante == 0)
    }

    @Test("Cada muestra lleva la posición y la altitud de la ruta donde vas (para el mapa del .fit)")
    func posicion() throws {
        var t = Self.traza(fisica: false)
        t.sesion.empezar(en: 0)
        t.pedalear(60)  // 30 km/h · 60 s = 500 m, hacia el norte desde 42,0
        let m = try #require(t.muestras.last)
        let p = Self.ruta.posicion(en: m.distancia)
        #expect(m.latitud == p.latitud)
        #expect(m.longitud == -2.0)
        #expect(abs((m.latitud ?? 0) - (42.0 + m.distancia / 1000 * 0.009)) < 0.0002)
        #expect(abs((m.altitud ?? 0) - Self.ruta.altitud(en: m.distancia)) < 0.01)
        // Sin ruta, sin posición.
        var libre = TrazaEntreno(nil)
        libre.sesion.empezar(en: 0)
        libre.pedalear(5)
        #expect(libre.muestras.last?.latitud == nil)
    }

    @Test("Una ruta aproximada (perfil inventado) no da posición: el mapa del .fit sería falso; la altitud sí")
    func aproximadaSinMapa() throws {
        let gpx = RutaTests.gpx().replacingOccurrences(
            of: "<name>Subida de prueba</name>",
            with: "<name>Subida de prueba</name><desc>Aproximada</desc><type>\(Ruta.tipoAproximada)</type>")
        let ruta = try Ruta(gpx: Data(gpx.utf8))
        #expect(ruta.aproximada)
        #expect(try !Ruta(gpx: Data(RutaTests.gpx().utf8)).aproximada)
        var t = TrazaEntreno(nil)
        t.sesion = SesionEntreno(workout: nil, ftp: 200, ruta: ruta)
        t.sesion.empezar(en: 0)
        t.pedalear(20)
        let m = try #require(t.muestras.last)
        #expect(m.latitud == nil && m.longitud == nil)
        #expect(m.altitud != nil)
        // En el catálogo, el subtítulo dice que es aproximada.
        #expect(RutaCatalogo(id: "x", ruta: ruta, origen: .personal).subtitulo == "Aproximada")
    }

    @Test("Posición en la ruta: interpolada entre puntos; fuera de ella, la del extremo")
    func posicionRuta() {
        let r = Self.ruta
        #expect(r.posicion(en: 0).latitud == 42.0)
        #expect(r.posicion(en: -5).latitud == 42.0)
        let medio = r.posicion(en: r.distancias[1] / 2)
        #expect(abs(medio.latitud - (42.0 + 0.000225)) < 1e-9)
        #expect(r.posicion(en: r.distancia + 100) == r.posicion(en: r.distancia))
    }

    @Test("Y/Z no cambian la pendiente de la ruta; +/− cambian de marcha")
    func mandos() {
        var t = Self.traza()
        t.sesion.empezar(en: 0)
        t.pedalear(30)
        let antes = t.sesion.pendiente
        let marcha = t.sesion.marchas?.numero
        t.sesion.accion(.intensidadMas, en: t.t)
        t.sesion.accion(.marchaMas, en: t.t)
        #expect(t.sesion.pendiente == antes)
        #expect(t.sesion.marchas?.numero == (marcha ?? 0) + 1)
    }
}
