import Testing

@testable import SommetKit

@Suite("Motor de avisos")
struct MotorAvisosTests {
    /// Evalúa la misma lectura una vez por segundo durante `segundos`. Devuelve los avisos nuevos.
    @discardableResult
    func durante(
        _ motor: inout MotorAvisos, _ segundos: Int, desde t0: Double, _ l: LecturaAvisos
    ) -> [AvisoRodaje] {
        var nuevos: [AvisoRodaje] = []
        for i in 0..<segundos {
            if let a = motor.evaluar(l, en: t0 + Double(i)) { nuevos.append(a) }
        }
        return nuevos
    }

    let erg = LecturaAvisos(potencia: 150, cadencia: 90, pulso: 140, objetivo: 154, rangoCadencia: 85...95)

    @Test("En zona no hay avisos")
    func enZona() {
        var m = MotorAvisos(fcMax: 185)
        #expect(durante(&m, 300, desde: 0, erg).isEmpty)
        #expect(m.actual == nil)
    }

    @Test("No llegar al 90 % del objetivo durante 20 s avisa; se va al volver a zona")
    func noLlegar() {
        var m = MotorAvisos(fcMax: 185)
        var baja = erg
        baja.potencia = 130
        #expect(durante(&m, 20, desde: 0, baja).isEmpty)
        let nuevos = durante(&m, 2, desde: 20, baja)
        #expect(nuevos.map(\.tipo) == [.potenciaBaja])
        #expect(m.actual?.texto.contains("130 W de 154 W") == true)
        m.evaluar(erg, en: 22)
        #expect(m.actual == nil)
    }

    @Test("Pasarse más de un 10 % durante 10 s avisa")
    func pasarse() {
        var m = MotorAvisos(fcMax: 185)
        var alta = erg
        alta.potencia = 180
        let nuevos = durante(&m, 12, desde: 0, alta)
        #expect(nuevos.map(\.tipo) == [.potenciaAlta])
    }

    @Test("Un aviso que se fue no vuelve hasta pasados 2 minutos")
    func sinRepetir() {
        var m = MotorAvisos(fcMax: 185)
        var alta = erg
        alta.potencia = 180
        durante(&m, 12, desde: 0, alta)
        m.evaluar(erg, en: 12)
        #expect(durante(&m, 60, desde: 13, alta).isEmpty)
        #expect(durante(&m, 80, desde: 73, alta).map(\.tipo) == [.potenciaAlta])
    }

    @Test("Cadencia fuera del rango del tramo durante 15 s")
    func cadencia() {
        var m = MotorAvisos(fcMax: 185)
        var lenta = erg
        lenta.cadencia = 72
        let nuevos = durante(&m, 16, desde: 0, lenta)
        #expect(nuevos.map(\.tipo) == [.cadenciaBaja])
        #expect(m.actual?.texto == "Cadencia baja: 72 rpm. Este tramo pide 85–95 rpm.")
        var rapida = erg
        rapida.cadencia = 104
        m.evaluar(rapida, en: 16)
        #expect(m.actual == nil)
        #expect(durante(&m, 16, desde: 17, rapida).map(\.tipo) == [.cadenciaAlta])
    }

    @Test("Cadencia a 0 (parado) no avisa de cadencia baja")
    func cadenciaCero() {
        var m = MotorAvisos(fcMax: 185)
        var parado = erg
        parado.cadencia = 0
        parado.objetivo = nil
        #expect(durante(&m, 60, desde: 0, parado).isEmpty)
    }

    @Test("Margen de 10 s al cambiar de tramo")
    func gracia() {
        var m = MotorAvisos(fcMax: 185)
        var cambio = erg
        cambio.potencia = 100
        for i in 0..<30 {
            cambio.segundosEnTramo = Double(i) / 4  // nunca sale de la gracia
            m.evaluar(cambio, en: Double(i))
        }
        #expect(m.actual == nil)
    }

    @Test("Pulso por encima del tope de Z2 en fondo durante 60 s")
    func pulsoZona() {
        var m = MotorAvisos(fcMax: 185)
        var fondo = erg
        fondo.pulso = 138
        fondo.topePulso = 130
        #expect(durante(&m, 60, desde: 0, fondo).isEmpty)
        #expect(durante(&m, 1, desde: 60, fondo).map(\.tipo) == [.pulsoFueraDeZona])
    }

    @Test("Pulso muy alto: alerta que gana a los demás avisos")
    func pulsoMuyAlto() {
        var m = MotorAvisos(fcMax: 185)
        var baja = erg
        baja.potencia = 120
        durante(&m, 21, desde: 0, baja)
        #expect(m.actual?.tipo == .potenciaBaja)
        baja.pulso = 178
        let nuevos = durante(&m, 6, desde: 21, baja)
        #expect(nuevos.map(\.tipo) == [.pulsoMuyAlto])
        #expect(m.actual?.nivel == .alerta)
    }

    @Test("Reiniciar (pausa) quita el aviso y vuelve a contar")
    func reiniciar() {
        var m = MotorAvisos(fcMax: 185)
        var lenta = erg
        lenta.cadencia = 70
        durante(&m, 16, desde: 0, lenta)
        #expect(m.actual != nil)
        m.reiniciar(en: 16)
        #expect(m.actual == nil)
        #expect(m.segundosPorTipo[.cadenciaBaja] == 1)
    }
}
