import Foundation
import Testing

@testable import SommetKit

@Suite("Modo de rodaje libre")
struct ModoLibreTests {
    @Test("Subir y bajar: pendiente de 0,5 en 0,5 %, vatios de 5 en 5, zonas de una en una, con límites")
    func ajustes() {
        #expect(ModoLibre.pendiente(2).subir() == .pendiente(2.5))
        #expect(ModoLibre.pendiente(-10).bajar() == .pendiente(-10))
        #expect(ModoLibre.pendiente(20).subir() == .pendiente(20))
        #expect(ModoLibre.vatios(150).subir() == .vatios(155))
        #expect(ModoLibre.vatios(150).subir(10) == .vatios(160))
        #expect(ModoLibre.vatios(50).bajar() == .vatios(50))
        #expect(ModoLibre.zonaPotencia(2).subir() == .zonaPotencia(3))
        #expect(ModoLibre.zonaPotencia(7).subir() == .zonaPotencia(7))
        #expect(ModoLibre.zonaPulso(1).bajar() == .zonaPulso(1))
        #expect(ModoLibre.zonaPulso(5).subir() == .zonaPulso(5))
    }

    @Test("Cambiar de tipo da un valor de partida razonable")
    func tipos() {
        #expect(ModoLibre.pendiente(3).con(tipo: .vatios, ftp: 200) == .vatios(130))
        #expect(ModoLibre.vatios(130).con(tipo: .pendiente, ftp: 200) == .pendiente(0))
        #expect(ModoLibre.vatios(130).con(tipo: .zonaPotencia, ftp: 200) == .zonaPotencia(2))
        #expect(ModoLibre.vatios(130).con(tipo: .zonaPulso, ftp: 200) == .zonaPulso(2))
        #expect(ModoLibre.zonaPulso(3).con(tipo: .zonaPulso, ftp: 200) == .zonaPulso(3))
        #expect(ModoLibre.zonaPulso(3).tipo == .zonaPulso)
    }

    @Test("Se guarda y se recupera como JSON")
    func codable() throws {
        for m in [ModoLibre.pendiente(-1.5), .vatios(180), .zonaPotencia(3), .zonaPulso(2)] {
            let datos = try JSONEncoder().encode(m)
            #expect(try JSONDecoder().decode(ModoLibre.self, from: datos) == m)
        }
    }

    @Test("Rangos de zona iguales a la tabla de Ajustes")
    func rangos() {
        let limites = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
        #expect(TablaZonas.rangoPotencia(zona: 1, ftp: 200, limites: limites) == 0...109)
        #expect(TablaZonas.rangoPotencia(zona: 2, ftp: 200, limites: limites) == 110...149)
        #expect(TablaZonas.rangoPotencia(zona: 7, ftp: 200, limites: limites).lowerBound == 300)
        #expect(TablaZonas.potencia(ftp: 200, limites: limites)[1].rango == "110–149 W")
        let pulso = [0.60, 0.70, 0.80, 0.90]
        #expect(TablaZonas.rangoPulso(zona: 2, fcMax: 190, limites: pulso) == 114...132)
        #expect(TablaZonas.rangoPulso(zona: 5, fcMax: 190, limites: pulso) == 171...190)
        #expect(TablaZonas.rangoPulso(zona: 2, fcMax: nil, limites: pulso) == nil)
    }
}

@Suite("Rodaje libre en la sesión")
struct RodajeLibreSesionTests {
    static let fisica = FisicaRodaje(
        modelo: .carretera(pesoCiclistaKg: 75), estrategia: .pendienteEquivalente, relacionRodillo: 50.0 / 17)

    func traza(_ modo: ModoLibre, fcMax: Int? = 190) -> TrazaEntreno {
        var t = TrazaEntreno(nil, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisica)
        t.sesion = SesionEntreno(
            workout: nil, ftp: 200, fcMax: fcMax, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisica,
            modoLibre: modo)
        return t
    }

    static func pendiente(_ o: ObjetivoRodillo?) -> Double? {
        if case .simulacion(let p) = o { return p.gradePercent }
        return nil
    }

    @Test("Pendiente fija: SIM con la pendiente elegida; Y/Z la cambian y +/− cambian de marcha")
    func pendienteFija() {
        var t = traza(.pendiente(4))
        t.sesion.empezar(en: 0)
        t.pedalear(2)
        let inicial = Self.pendiente(t.objetivos.last)!
        #expect(t.sesion.pendiente == 4)
        #expect(t.muestras.last?.pendiente == 4)
        #expect(t.sesion.usaMarchas)

        t.sesion.accion(.intensidadMas, en: t.t)
        #expect(t.sesion.pendiente == 4.5)
        t.sesion.accion(.intensidadMenos, en: t.t)
        t.sesion.accion(.intensidadMenos, en: t.t)
        #expect(t.sesion.pendiente == 3.5)
        t.pedalear(2)
        #expect(Self.pendiente(t.objetivos.last)! < inicial)

        t.sesion.accion(.marchaMas, en: t.t)
        #expect(t.sesion.marchas?.descripcion == "50×17")
        #expect(t.sesion.textoLibre == "Pendiente 3,5\u{00A0}%")
    }

    @Test("Sin física (sin bici), la pendiente fija va igualmente en SIM")
    func pendienteSinFisica() {
        var t = TrazaEntreno(nil)
        t.sesion = SesionEntreno(workout: nil, ftp: 200, modoLibre: .pendiente(2))
        t.sesion.empezar(en: 0)
        t.pedalear(1)
        #expect(Self.pendiente(t.objetivos.last) == 2)
    }

    @Test("Vatios fijos: ERG; +/− de 10 W, Y/Z de 5 W; sin marchas")
    func vatiosFijos() {
        var t = traza(.vatios(150))
        t.sesion.empezar(en: 0)
        t.pedalear(1)
        #expect(t.objetivos.last == .vatios(150))
        #expect(t.sesion.usaMarchas == false)
        t.sesion.accion(.marchaMas, en: t.t)
        t.sesion.accion(.intensidadMas, en: t.t)
        t.pedalear(1)
        #expect(t.objetivos.last == .vatios(165))
        #expect(t.muestras.last?.objetivo == 165)
        #expect(t.muestras.last?.marcha == nil)
        t.sesion.accion(.marchaMenos, en: t.t)
        t.pedalear(1)
        #expect(t.objetivos.last == .vatios(155))
        #expect(t.sesion.textoLibre == "155\u{00A0}W")
    }

    @Test("Vatios fijos: avisa si no llegas")
    func vatiosAvisa() {
        var t = traza(.vatios(200))
        t.sesion.empezar(en: 0)
        t.pedalear(40, vatios: 150)
        #expect(t.sesion.avisos.actual?.tipo == .potenciaBaja)
    }

    @Test("Mantener zona de potencia: avisa por debajo y por encima con la media de 10 s")
    func zonaPotencia() {
        var t = traza(.zonaPotencia(2))  // 110–149 W con FTP 200
        t.sesion.empezar(en: 0)
        t.pedalear(60, vatios: 130)
        #expect(t.sesion.avisos.actual == nil)
        #expect(t.sesion.usaMarchas)
        #expect(t.sesion.textoLibre == "Mantener Z2 · 110–149\u{00A0}W")

        t.pedalear(40, vatios: 90)
        #expect(t.sesion.avisos.actual?.tipo == .potenciaBaja)
        #expect(t.sesion.avisos.actual?.texto.contains("+") == true)

        t.pedalear(20, vatios: 130)
        #expect(t.sesion.avisos.actual == nil)
        t.pedalear(30, vatios: 200)
        #expect(t.sesion.avisos.actual?.tipo == .potenciaAlta)
    }

    @Test("Mantener zona de potencia: un pico corto no cuenta (media de 10 s)")
    func picoCorto() {
        var t = traza(.zonaPotencia(2))
        t.sesion.empezar(en: 0)
        t.pedalear(30, vatios: 130)
        t.pedalear(3, vatios: 300)
        t.pedalear(30, vatios: 130)
        #expect(t.sesion.avisos.actual == nil)
        #expect(t.sesion.avisos.fueraDeZona.potenciaAlta <= 10)
    }

    @Test("Mantener zona de pulso: avisa por encima y por debajo")
    func zonaPulso() {
        var t = traza(.zonaPulso(2))  // 114–132 ppm con FC máx. 190
        t.sesion.empezar(en: 0)
        t.pedalear(120, ppm: 125)
        #expect(t.sesion.avisos.actual == nil)
        #expect(t.sesion.textoLibre == "Mantener Z2 · 114–132\u{00A0}ppm")

        t.pedalear(70, ppm: 145)
        #expect(t.sesion.avisos.actual?.tipo == .pulsoAlto)
        #expect(t.sesion.avisos.actual?.texto.contains("−") == true)

        t.pedalear(5, ppm: 125)
        t.pedalear(130, ppm: 100)
        #expect(t.sesion.avisos.actual?.tipo == .pulsoBajo)
    }

    @Test("Cambiar de modo a mitad de rodaje")
    func cambiar() {
        var t = traza(.pendiente(0))
        t.sesion.empezar(en: 0)
        t.pedalear(2)
        t.sesion.cambiarModoLibre(.vatios(180), en: t.t)
        t.pedalear(1)
        #expect(t.objetivos.last == .vatios(180))
        t.sesion.cambiarModoLibre(.pendiente(3), en: t.t)
        t.pedalear(1)
        #expect(t.sesion.pendiente == 3)
        #expect(Self.pendiente(t.objetivos.last) != nil)
    }

    @Test("Cambiar de tipo rodando: a pendiente se sigue con la que llevabas; a vatios, el 65 % del FTP")
    func cambiarTipo() {
        var t = traza(.zonaPotencia(2))
        t.sesion.empezar(en: 0)
        t.pedalear(2)
        t.sesion.accion(.intensidadMas, en: t.t)
        t.sesion.accion(.intensidadMas, en: t.t)
        let llevaba = t.sesion.pendiente
        #expect(llevaba > 0)
        t.sesion.cambiarTipoLibre(.pendiente, en: t.t)
        #expect(t.sesion.modoLibre == .pendiente(llevaba))
        t.sesion.cambiarTipoLibre(.vatios, en: t.t)
        #expect(t.sesion.modoLibre == .vatios(130))
        // El mismo tipo no cambia nada.
        t.sesion.cambiarTipoLibre(.vatios, en: t.t)
        #expect(t.sesion.modoLibre == .vatios(130))
    }

    @Test("Con entreno, el modo libre no cuenta")
    func conEntreno() {
        let workout = Workout(
            id: "e", name: "e", category: .threshold, summary: "", steps: [.steady(seconds: 30, power: 0.5)])
        let sesion = SesionEntreno(workout: workout, ftp: 200, modoLibre: .vatios(300))
        #expect(sesion.objetivoActual == .vatios(100))
        #expect(sesion.textoLibre == nil)
    }
}
