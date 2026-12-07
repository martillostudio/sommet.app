import Foundation
import Testing

@testable import SommetKit

/// Traza para una sesión de entreno: el rodillo manda datos 4 veces por segundo.
struct TrazaEntreno {
    var sesion: SesionEntreno
    var t = 0.0
    var muestras: [Muestra] = []
    var objetivos: [ObjetivoRodillo] = []
    var sonidos: [(Double, Sonido)] = []

    init(_ workout: Workout?, ftp: Int = 200) {
        sesion = SesionEntreno(workout: workout, ftp: ftp)
    }

    init(_ workout: Workout?, ftp: Int = 200, marchas: MarchasVirtuales, fisica: FisicaRodaje) {
        sesion = SesionEntreno(workout: workout, ftp: ftp, marchas: marchas, fisica: fisica)
    }

    mutating func pedalear(_ segundos: Double, vatios: Int = 200, rpm: Double = 90, ppm: Int? = nil) {
        let fin = t + segundos
        while t < fin - 1e-9 {
            t += 0.25
            if let ppm { sesion.pulso(ppm, en: t) }
            var d = IndoorBikeData()
            d.powerWatts = vatios
            d.cadenceRpm = rpm
            d.speedKmh = 30
            sesion.datosRodillo(d, en: t)
            let paso = sesion.avanzar(hasta: t)
            muestras += paso.muestras
            if let o = paso.objetivo { objetivos.append(o) }
            sonidos += paso.sonidos.map { (t, $0) }
        }
    }
}

@Suite("Muestras con posición")
struct MuestraPosicionTests {
    @Test("La posición se guarda y se lee; un archivo viejo sin ella se lee igual")
    func codable() throws {
        var m = Muestra(segundo: 1, reloj: 1, potencia: 200, distancia: 10)
        m.latitud = 43.123456789
        m.longitud = -5.987654321
        m.altitud = 812.345
        let otra = try JSONDecoder().decode(Muestra.self, from: JSONEncoder().encode(m))
        #expect(abs((otra.latitud ?? 0) - 43.123456789) < 1e-7)
        #expect(abs((otra.longitud ?? 0) - -5.987654321) < 1e-7)
        #expect(abs((otra.altitud ?? 0) - 812.3) < 0.051)
        let vieja = try JSONDecoder().decode(Muestra.self, from: Data(#"{"s":1,"r":1,"d":10,"p":200}"#.utf8))
        #expect(vieja.latitud == nil)
        #expect(vieja.potencia == 200)
    }
}

@Suite("Sesión de entreno")
struct SesionEntrenoTests {
    /// 10 s al 50 %, 10 s al 100 % y 5 s libres.
    let workout = Workout(
        id: "s", name: "s", category: .threshold, summary: "",
        steps: [.steady(seconds: 10, power: 0.5), .steady(seconds: 10, power: 1.0), .freeRide(seconds: 5)])

    @Test("Al empezar manda el primer objetivo; luego solo cuando cambia")
    func objetivos() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(9)
        #expect(traza.objetivos == [.vatios(100)])
        traza.pedalear(5)  // pasa al bloque del 100 %, con rampa de 3 s
        #expect(traza.objetivos.last == .vatios(200))
        #expect(traza.objetivos.count > 2)
        traza.pedalear(8)  // tramo libre
        #expect(traza.objetivos.last == .llano)
    }

    @Test("Cada muestra lleva el objetivo de ese momento")
    func muestraConObjetivo() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(5)
        #expect(traza.muestras.last?.objetivo == 100)
    }

    @Test("Cuenta atrás 3-2-1 antes del cambio de tramo, cambio y fin")
    func sonidos() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(27)
        let s = traza.sonidos.map(\.1)
        #expect(Array(s.prefix(4)) == [.cuentaAtras(3), .cuentaAtras(2), .cuentaAtras(1), .cambioDeTramo])
        #expect(s.last == .finDelEntreno)
        #expect(s.filter { $0 == .finDelEntreno }.count == 1)
        // La cuenta atrás del primer cambio suena a los 7, 8 y 9 s.
        #expect(traza.sonidos.first?.0 == 7)
    }

    @Test("La pausa para el reloj del entreno")
    func pausa() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(5)
        traza.sesion.accion(.pausa, en: traza.t)
        traza.pedalear(30)
        #expect(traza.sesion.tiempoEntreno == 5)
        #expect(traza.sesion.motor.estado == .pausada(.manual))
        traza.sesion.accion(.pausa, en: traza.t)
        traza.pedalear(1)
        #expect(traza.sesion.tiempoEntreno == 6)
    }

    @Test("B salta al siguiente intervalo")
    func saltar() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(3)
        traza.sesion.accion(.saltarIntervalo, en: traza.t)
        #expect(traza.sesion.tiempoEntreno == 10)
        #expect(traza.sesion.progreso?.segment.startPower == 1.0)
        traza.pedalear(1)
        #expect(traza.objetivos.last == .vatios(Int((100 + 100 * (1.0 / 3)).rounded())))
    }

    @Test("± intensidad (y marchas en ERG) cambian el objetivo un 5 %")
    func intensidad() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(1)
        traza.sesion.accion(.intensidadMas, en: traza.t)
        traza.sesion.accion(.marchaMas, en: traza.t)
        traza.pedalear(1)
        #expect(traza.objetivos.last == .vatios(110))
        traza.sesion.accion(.marchaMenos, en: traza.t)
        traza.pedalear(1)
        #expect(traza.objetivos.last == .vatios(105))
        #expect(traza.sesion.erg?.intensidadTexto == "105\u{00A0}%")
    }

    @Test("Sin entreno (rodaje libre): rodillo en llano y sin cuenta atrás")
    func libre() {
        var traza = TrazaEntreno(nil)
        traza.sesion.empezar(en: 0)
        traza.pedalear(10)
        #expect(traza.objetivos == [.llano])
        #expect(traza.sonidos.isEmpty)
        #expect(traza.muestras.count == 10)
        #expect(traza.sesion.progreso == nil)
    }

    @Test("Al acabar el entreno se sigue grabando hasta pulsar Terminar")
    func despuesDelFin() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(40)
        #expect(traza.sesion.entrenoTerminado)
        #expect(traza.muestras.count == 40)
        traza.muestras += traza.sesion.terminar(en: traza.t)
        #expect(traza.sesion.motor.estado == .terminada)
    }

    @Test("Si se pierde el rodillo se pausa, y al volver se le manda otra vez el objetivo")
    func corteRodillo() {
        var traza = TrazaEntreno(workout)
        traza.sesion.empezar(en: 0)
        traza.pedalear(2)
        traza.sesion.rodilloPerdido(en: traza.t)
        traza.t += 5
        traza.sesion.rodilloRecuperado(en: traza.t)
        let antes = traza.objetivos.count
        traza.pedalear(1)
        #expect(traza.objetivos.count == antes + 1)
        #expect(traza.objetivos.last == .vatios(100))
        #expect(traza.sesion.tiempoEntreno == 3)
    }
}

@Suite("Sesión de entreno · avisos")
struct SesionEntrenoAvisosTests {
    @Test("Pedalear por debajo del objetivo en ERG avisa y suena")
    func noLlegar() {
        let w = Workout(
            id: "a", name: "a", category: .tempo, summary: "", steps: [.steady(seconds: 120, power: 0.8)])
        var traza = TrazaEntreno(w, ftp: 200)
        traza.sesion.empezar(en: 0)
        traza.pedalear(35, vatios: 120)
        #expect(traza.sesion.avisos.actual?.tipo == .potenciaBaja)
        #expect(traza.sonidos.contains { $0.1 == .aviso(.aviso) })
    }

    @Test("La cadencia de cada tramo: 100 rpm pedidas y vas a 90")
    func cadenciaDelTramo() {
        let w = Workout(
            id: "c", name: "c", category: .endurance, summary: "",
            steps: [.cadence(seconds: 120, power: 0.6, rpm: 100)])
        var traza = TrazaEntreno(w, ftp: 200)
        traza.sesion.empezar(en: 0)
        traza.pedalear(30, vatios: 120, rpm: 90)
        #expect(traza.sesion.avisos.actual?.tipo == .cadenciaBaja)
        #expect(traza.sesion.avisos.actual?.texto.contains("95–105 rpm") == true)
    }

    @Test("Silenciar avisos con el mando: 10 minutos; otra pulsación lo quita")
    func silenciarAvisos() {
        var traza = TrazaEntreno(
            Workout(
                id: "a", name: "a", category: .tempo, summary: "", steps: [.steady(seconds: 120, power: 0.8)]))
        traza.sesion.empezar(en: 0)
        traza.pedalear(2)
        traza.sesion.accion(.silenciarAvisos, en: 2)
        #expect(traza.sesion.silencioRestante(en: 3) == 599)
        traza.sesion.accion(.silenciarAvisos, en: 4)
        #expect(traza.sesion.silencioRestante(en: 5) == nil)
    }

    @Test("Silenciado, el aviso no suena ni se ve")
    func silenciadoNoSuena() {
        var traza = TrazaEntreno(
            Workout(
                id: "a", name: "a", category: .tempo, summary: "", steps: [.steady(seconds: 120, power: 0.8)]))
        traza.sesion.empezar(en: 0)
        traza.sesion.accion(.silenciarAvisos, en: 0)
        traza.pedalear(35, vatios: 120)  // muy por debajo de los 160 W
        #expect(traza.sesion.avisos.actual == nil)
        #expect(!traza.sonidos.contains { if case .aviso = $0.1 { true } else { false } })
        #expect(traza.sesion.avisos.fueraDeZona.potenciaBaja > 0)
    }

    // MARK: Marchas virtuales (F3.3)

    static let fisicaSIM = FisicaRodaje(
        modelo: .carretera(pesoCiclistaKg: 75), estrategia: .pendienteEquivalente, relacionRodillo: 50.0 / 17)

    static func pendiente(_ o: ObjetivoRodillo?) -> Double? {
        if case .simulacion(let p) = o { return p.gradePercent }
        return nil
    }

    @Test("Rodaje libre con marchas: +/− cambian de marcha y el rodillo lo nota")
    func marchasEnLibre() {
        var traza = TrazaEntreno(nil, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisicaSIM)
        traza.sesion.empezar(en: 0)
        traza.pedalear(2)
        let inicial = Self.pendiente(traza.objetivos.last)!
        #expect(traza.sesion.usaMarchas)
        #expect(traza.muestras.last?.marcha == 18)

        traza.sesion.accion(.marchaMas, en: traza.t)
        traza.pedalear(1)
        #expect(traza.sesion.marchas?.descripcion == "50×17")
        #expect(Self.pendiente(traza.objetivos.last)! > inicial)
        #expect(traza.muestras.last?.marcha == 19)
        #expect(traza.muestras.last?.pendiente == 0)

        traza.sesion.accion(.marchaMenos, en: traza.t)
        traza.sesion.accion(.marchaMenos, en: traza.t)
        traza.pedalear(1)
        #expect(Self.pendiente(traza.objetivos.last)! < inicial)
    }

    @Test("Cambiar de plato con marchas; sin ERG la intensidad no hace nada")
    func plato() {
        var traza = TrazaEntreno(nil, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisicaSIM)
        traza.sesion.empezar(en: 0)
        traza.pedalear(1)
        traza.sesion.accion(.cambiarPlato, en: traza.t)
        #expect(traza.sesion.marchas?.platoActual == 34)
        traza.sesion.accion(.intensidadMas, en: traza.t)
        #expect(traza.sesion.marchas?.descripcion == "34×19")
    }

    @Test("En un tramo con vatios, +/− siguen cambiando la intensidad y no la marcha")
    func marchasEnERG() {
        let workout = Workout(
            id: "m", name: "m", category: .threshold, summary: "", steps: [.steady(seconds: 10, power: 0.5)])
        var traza = TrazaEntreno(workout, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisicaSIM)
        traza.sesion.empezar(en: 0)
        traza.pedalear(1)
        #expect(traza.sesion.usaMarchas == false)
        traza.sesion.accion(.marchaMas, en: traza.t)
        traza.sesion.accion(.cambiarPlato, en: traza.t)
        traza.pedalear(1)
        #expect(traza.objetivos.last == .vatios(105))
        #expect(traza.sesion.marchas?.descripcion == "50×19")
        #expect(traza.muestras.last?.marcha == nil)
    }

    @Test("Vatios virtuales: ERG con la potencia de la marcha")
    func vatiosVirtuales() {
        var fisica = Self.fisicaSIM
        fisica.estrategia = .vatiosVirtuales
        var traza = TrazaEntreno(nil, marchas: MarchasVirtuales(.road2x12), fisica: fisica)
        traza.sesion.empezar(en: 0)
        traza.pedalear(2)
        guard case .vatios(let antes) = traza.objetivos.last else {
            Issue.record("esperaba ERG: \(String(describing: traza.objetivos.last))")
            return
        }
        traza.sesion.accion(.marchaMas, en: traza.t)
        traza.pedalear(1)
        guard case .vatios(let despues) = traza.objetivos.last else { return }
        #expect(despues > antes)
    }

    @Test("Pendiente equivalente: como mucho un SIM por segundo, salvo al cambiar de marcha")
    func ritmoSIM() {
        var traza = TrazaEntreno(nil, marchas: MarchasVirtuales(.road2x12), fisica: Self.fisicaSIM)
        traza.sesion.empezar(en: 0)
        var instantes: [Double] = []
        for i in 0..<40 {
            traza.t += 0.25
            var d = IndoorBikeData()
            d.powerWatts = 200
            d.cadenceRpm = 90
            d.speedKmh = 25 + Double(i)  // la velocidad cambia en cada dato
            traza.sesion.datosRodillo(d, en: traza.t)
            if traza.sesion.avanzar(hasta: traza.t).objetivo != nil { instantes.append(traza.t) }
        }
        #expect(zip(instantes, instantes.dropFirst()).allSatisfy { $1 - $0 >= 1 - 1e-9 })
        #expect(instantes.count >= 9)

        traza.sesion.accion(.marchaMas, en: traza.t)
        traza.t += 0.25
        #expect(traza.sesion.avanzar(hasta: traza.t).objetivo != nil)
    }

    @Test("Sin física no hay marchas (como antes: llano)")
    func sinFisica() {
        let sesion = SesionEntreno(workout: nil, ftp: 200, marchas: MarchasVirtuales(.road2x12))
        #expect(sesion.marchas == nil)
        #expect(sesion.objetivoActual == .llano)
    }
}
