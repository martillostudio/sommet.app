import Foundation
import Testing

@testable import SommetKit

/// Trazas sintéticas: el rodillo manda datos 4 veces por segundo y la banda 1 vez.
struct Traza {
    var motor = MotorSesion()
    var t = 0.0
    var muestras: [Muestra] = []

    mutating func empezar() {
        motor.empezar(en: t)
    }

    /// Pedalea `segundos` a `vatios` y `rpm` (con pulso si se da).
    mutating func pedalear(_ segundos: Double, vatios: Int = 200, rpm: Double = 90, kmh: Double = 36, pulso: Int? = nil)
    {
        let fin = t + segundos
        while t < fin - 1e-9 {
            t += 0.25
            var d = IndoorBikeData()
            d.powerWatts = vatios
            d.cadenceRpm = rpm
            d.speedKmh = kmh
            motor.datosRodillo(d, en: t)
            if let pulso, Int(t * 4) % 4 == 0 { motor.pulso(pulso, en: t) }
            muestras += motor.avanzar(hasta: t)
        }
    }

    /// Deja de pedalear (el rodillo sigue mandando ceros).
    mutating func parar(_ segundos: Double) {
        pedalear(segundos, vatios: 0, rpm: 0, kmh: 0)
    }

    /// Pasa el tiempo sin que llegue nada (rodillo cortado).
    mutating func silencio(_ segundos: Double) {
        let fin = t + segundos
        while t < fin - 1e-9 {
            t += 0.25
            muestras += motor.avanzar(hasta: t)
        }
    }
}

@Suite("Motor de sesión")
struct MotorSesionTests {
    @Test("Preparada hasta empezar; luego rodando")
    func estados() {
        var traza = Traza()
        #expect(traza.motor.estado == .preparada)
        traza.pedalear(5)
        #expect(traza.muestras.isEmpty)  // sin empezar no se graba nada
        traza.empezar()
        #expect(traza.motor.estado == .rodando)
    }

    @Test("Una muestra por segundo con el último valor de cada dato")
    func muestras() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(10, vatios: 200, rpm: 90, kmh: 36, pulso: 140)
        #expect(traza.muestras.map(\.segundo) == Array(0..<10))
        #expect(traza.muestras.allSatisfy { $0.potencia == 200 && $0.cadencia == 90 })
        #expect(traza.muestras.last?.pulso == 140)
        // 36 km/h = 10 m/s. Cada dato vale para lo que viene después: el primer cuarto de
        // segundo aún no había velocidad, así que son 9,75 s × 10 m/s = 97,5 m.
        #expect(abs(traza.motor.distancia - 97.5) < 0.01)
        #expect(abs((traza.muestras.last?.distancia ?? 0) - 97.5) < 0.01)
        #expect(traza.motor.tiempoActivo == 10)
    }

    @Test("Objetivo, pendiente y marcha van en cada muestra")
    func extras() {
        var traza = Traza()
        traza.empezar()
        traza.motor.objetivo = 180
        traza.motor.pendiente = 3.5
        traza.motor.marcha = 12
        traza.pedalear(2)
        #expect(traza.muestras.last?.objetivo == 180)
        #expect(traza.muestras.last?.pendiente == 3.5)
        #expect(traza.muestras.last?.marcha == 12)
    }

    @Test("Un dato que deja de llegar caduca: el pulso a los 5 s, el rodillo a los 3 s")
    func caducidad() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(3, pulso: 130)
        traza.pedalear(6)  // la banda deja de mandar
        #expect(traza.muestras[3].pulso == 130)
        #expect(traza.muestras.last?.pulso == nil)
    }

    @Test("Autopausa: 3 s con potencia y cadencia a 0 pausa; al pedalear vuelve solo")
    func autopausa() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(10)
        traza.parar(10)
        #expect(traza.motor.estado == .pausada(.automatica))
        let activo = traza.motor.tiempoActivo
        #expect(activo >= 13 && activo <= 13.5)  // los 3 s de ceros sí cuentan
        traza.pedalear(5)
        #expect(traza.motor.estado == .rodando)
        // Las muestras siguen numeradas sin hueco; el reloj sí refleja la pausa.
        let n = traza.muestras.count
        #expect(traza.muestras.map(\.segundo) == Array(0..<n))
        let ultima = traza.muestras[n - 1]
        #expect(ultima.reloj - Double(ultima.segundo) > 6)
    }

    @Test("Sin autopausa, parar no pausa")
    func sinAutopausa() {
        var traza = Traza()
        traza.motor = MotorSesion(ajustes: .init(autopausa: false))
        traza.empezar()
        traza.parar(10)
        #expect(traza.motor.estado == .rodando)
        #expect(traza.muestras.count == 10)
    }

    @Test("Pausa manual (A): pedalear no la quita; A otra vez sí")
    func pausaManual() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(5)
        traza.motor.alternarPausa(en: traza.t)
        #expect(traza.motor.estado == .pausada(.manual))
        traza.pedalear(5)
        #expect(traza.motor.estado == .pausada(.manual))
        #expect(traza.muestras.count == 5)
        traza.motor.alternarPausa(en: traza.t)
        traza.pedalear(2)
        #expect(traza.motor.estado == .rodando)
        #expect(traza.muestras.count == 7)
    }

    @Test("A también reanuda una autopausa")
    func aEnAutopausa() {
        var traza = Traza()
        traza.empezar()
        traza.parar(4)
        #expect(traza.motor.estado == .pausada(.automatica))
        traza.motor.alternarPausa(en: traza.t)
        #expect(traza.motor.estado == .rodando)
    }

    @Test("Corte del rodillo: pausa sin rodillo, borra sus datos y al volver reanuda")
    func corteRodillo() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(5)
        traza.motor.rodilloPerdido(en: traza.t)
        #expect(traza.motor.estado == .pausada(.sinRodillo))
        traza.silencio(8)
        #expect(traza.muestras.count == 5)
        traza.motor.rodilloRecuperado(en: traza.t)
        #expect(traza.motor.estado == .rodando)
        traza.pedalear(3)
        #expect(traza.muestras.count == 8)
        #expect(traza.muestras.last?.potencia == 200)
    }

    @Test("Un corte durante una pausa manual no la cambia")
    func corteEnPausaManual() {
        var traza = Traza()
        traza.empezar()
        traza.motor.alternarPausa(en: traza.t)
        traza.motor.rodilloPerdido(en: traza.t)
        #expect(traza.motor.estado == .pausada(.manual))
        traza.motor.rodilloRecuperado(en: traza.t)
        #expect(traza.motor.estado == .pausada(.manual))
    }

    @Test("Terminar cierra la sesión y no graba más; descartar la anula")
    func terminar() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(3.5)
        traza.muestras += traza.motor.terminar(en: traza.t)
        #expect(traza.motor.estado == .terminada)
        traza.pedalear(5)
        #expect(traza.muestras.count == 3)
        traza.motor.descartar()
        #expect(traza.motor.estado == .descartada)
    }

    @Test("Se puede reanudar una sesión recuperada a partir de sus muestras")
    func restaurar() {
        var traza = Traza()
        traza.empezar()
        traza.pedalear(20)
        let guardadas = traza.muestras

        var otra = Traza()
        otra.motor = MotorSesion(restaurando: guardadas)
        otra.t = 1000
        #expect(otra.motor.estado == .pausada(.manual))
        #expect(otra.motor.tiempoActivo == 20)
        let antes = guardadas.last?.distancia ?? 0
        #expect(abs(otra.motor.distancia - antes) < 0.01)
        otra.motor.alternarPausa(en: otra.t)
        otra.pedalear(2)
        #expect(otra.muestras.map(\.segundo) == [20, 21])
        // 1,75 s con velocidad (el primer cuarto de segundo aún no había llegado ningún dato).
        #expect(abs((otra.muestras.last?.distancia ?? 0) - (antes + 17.5)) < 0.01)
    }
}
