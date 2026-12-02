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
        #expect(m.actual?.texto == "No llegas: 130 de 154 W. Si te cuesta mantenerlo, baja un 5 % con −.")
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
        #expect(m.actual?.texto.hasPrefix("Cadencia baja (72 rpm): sube a 85–95 rpm. En ERG") == true)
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

    @Test("Pulso por encima de la zona del tramo durante 60 s: aflojar")
    func pulsoAlto() {
        var m = MotorAvisos(fcMax: 185)
        var fondo = erg
        fondo.pulso = 138
        fondo.zonaPulso = "Z2"
        fondo.rangoPulso = 111...130
        #expect(durante(&m, 60, desde: 0, fondo).isEmpty)
        #expect(durante(&m, 1, desde: 60, fondo).map(\.tipo) == [.pulsoAlto])
        #expect(m.actual?.texto == "Pulso alto: 138 ppm, por encima de Z2 (hasta 130). Afloja: baja un 5 % con −.")
    }

    @Test("El pulso no se mira en los 2 primeros minutos del tramo")
    func retrasoPulso() {
        var m = MotorAvisos(fcMax: 185)
        var l = erg
        l.pulso = 150
        l.zonaPulso = "Z2"
        l.rangoPulso = 111...130
        for i in 0..<119 {
            l.segundosEnTramo = Double(i)
            m.evaluar(l, en: Double(i))
        }
        #expect(m.actual == nil)
    }

    @Test("Pulso por debajo de la zona 2' en un tramo estable: subir si vas cómodo")
    func pulsoBajo() {
        var m = MotorAvisos(fcMax: 185)
        var l = erg
        l.pulso = 118
        l.zonaPulso = "Z3"
        l.rangoPulso = 130...148
        #expect(durante(&m, 200, desde: 0, l).isEmpty)  // tramo no estable (rampa, corto)
        l.tramoEstable = true
        let nuevos = durante(&m, 121, desde: 200, l)
        #expect(nuevos.map(\.tipo) == [.pulsoBajo])
        #expect(m.actual?.texto.hasSuffix("Si vas cómodo, sube un 5 % con +.") == true)
    }

    @Test("En fuerza, cadencia alta: bajarla para hacer fuerza")
    func fuerza() {
        var m = MotorAvisos(fcMax: 185)
        var l = erg
        l.rangoCadencia = 50...60
        l.cadencia = 75
        durante(&m, 16, desde: 0, l)
        #expect(m.actual?.tipo == .cadenciaAlta)
        #expect(m.actual?.texto.contains("esa es la fuerza que buscamos") == true)
    }

    @Test("No llegar con la cadencia baja: el aviso dice que subas la cadencia")
    func noLlegarPorCadencia() {
        var m = MotorAvisos(fcMax: 185)
        var l = erg
        l.potencia = 120
        l.cadencia = 65
        durante(&m, 21, desde: 0, l)
        #expect(m.actual?.tipo == .potenciaBaja)
        #expect(m.actual?.texto.contains("con la cadencia baja (65 rpm). Sube a 85–95 rpm") == true)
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

    // MARK: Sensor de pulso perdido

    @Test("La banda deja de mandar pulso 10 s: aviso; vuelve el pulso: se va")
    func sinPulso() {
        var m = MotorAvisos(fcMax: 185)
        durante(&m, 30, desde: 0, erg)
        var sin = erg
        sin.pulso = nil
        #expect(durante(&m, 10, desde: 30, sin).isEmpty)
        let nuevos = durante(&m, 2, desde: 40, sin)
        #expect(nuevos.map(\.tipo) == [.sinPulso])
        #expect(m.actual?.nivel == .aviso)
        m.evaluar(erg, en: 42)
        #expect(m.actual == nil)
    }

    @Test("Sin banda desde el principio no hay aviso de pulso perdido")
    func sinBandaNuncaAvisa() {
        var m = MotorAvisos(fcMax: 185)
        var sin = erg
        sin.pulso = nil
        #expect(durante(&m, 300, desde: 0, sin).isEmpty)
    }

    // MARK: Deriva de pulso

    /// Un bloque estable de Z2 de `segundos`: el pulso es `pulso(s)` con los vatios fijos.
    func bloqueZ2(
        _ m: inout MotorAvisos, _ segundos: Int, potencia: Int = 150, pulso: (Int) -> Int
    ) -> [AvisoRodaje] {
        var nuevos: [AvisoRodaje] = []
        for s in 0..<segundos {
            var l = LecturaAvisos(
                potencia: potencia, cadencia: 90, pulso: pulso(s), objetivo: potencia, rangoCadencia: 85...95,
                segundosEnTramo: Double(s), zonaPulso: "Z2", rangoPulso: 111...150, tramoEstable: true)
            l.segundosEnBloquePulso = Double(s)
            if let a = m.evaluar(l, en: Double(s)) { nuevos.append(a) }
        }
        return nuevos
    }

    @Test("Pulso estable a los mismos vatios: sin deriva")
    func sinDeriva() {
        var m = MotorAvisos(fcMax: 185)
        #expect(bloqueZ2(&m, 1800) { _ in 130 }.isEmpty)
    }

    @Test("El pulso sube más de un 5 % a los mismos vatios: aviso de deriva (sin sonido)")
    func deriva() {
        var m = MotorAvisos(fcMax: 185)
        let nuevos = bloqueZ2(&m, 1200) { $0 < 600 ? 130 : 140 }
        #expect(nuevos.map(\.tipo) == [.derivaPulso])
        #expect(m.actual?.nivel == .informacion)
        #expect(m.actual?.texto.hasPrefix("Deriva de pulso: +8 % a los mismos vatios (130 → 140 ppm).") == true)
    }

    @Test("La deriva compara pulso entre vatios: si suben los vatios, no es deriva")
    func derivaConMasVatios() {
        var m = MotorAvisos(fcMax: 185)
        var nuevos: [AvisoRodaje] = []
        for s in 0..<1200 {
            let w = s < 600 ? 150 : 162
            var l = LecturaAvisos(
                potencia: w, cadencia: 90, pulso: s < 600 ? 130 : 140, objetivo: w, rangoCadencia: 85...95,
                segundosEnTramo: Double(s), zonaPulso: "Z2", rangoPulso: 111...150, tramoEstable: true)
            l.segundosEnBloquePulso = Double(s)
            if let a = m.evaluar(l, en: Double(s)) { nuevos.append(a) }
        }
        #expect(nuevos.isEmpty)
    }

    @Test("Un bloque nuevo vuelve a tomar la referencia de pulso")
    func derivaPorBloque() {
        var m = MotorAvisos(fcMax: 185)
        _ = bloqueZ2(&m, 700) { _ in 130 }
        // Otro bloque que empieza ya con el pulso más alto: su referencia es la suya.
        var nuevos: [AvisoRodaje] = []
        for s in 0..<1200 {
            var l = LecturaAvisos(
                potencia: 150, cadencia: 90, pulso: 140, objetivo: 150, rangoCadencia: 85...95,
                segundosEnTramo: Double(s), zonaPulso: "Z2", rangoPulso: 111...150, tramoEstable: true)
            l.segundosEnBloquePulso = Double(s)
            if let a = m.evaluar(l, en: 700 + Double(s)) { nuevos.append(a) }
        }
        #expect(nuevos.isEmpty)
    }

    // MARK: Silenciar

    @Test("Silenciar quita el aviso y no deja salir otros, salvo la alerta")
    func silenciar() {
        var m = MotorAvisos(fcMax: 185)
        var baja = erg
        baja.potencia = 120
        durante(&m, 21, desde: 0, baja)
        #expect(m.actual?.tipo == .potenciaBaja)
        m.silenciar(hasta: 21 + 600)
        #expect(m.silenciado(en: 30))
        #expect(durante(&m, 300, desde: 21, baja).isEmpty)
        #expect(m.actual == nil)
        baja.pulso = 178
        #expect(durante(&m, 6, desde: 321, baja).map(\.tipo) == [.pulsoMuyAlto])
    }

    @Test("Pasado el silencio, los avisos vuelven")
    func finDelSilencio() {
        var m = MotorAvisos(fcMax: 185)
        m.silenciar(hasta: 600)
        var baja = erg
        baja.potencia = 120
        #expect(durante(&m, 600, desde: 0, baja).isEmpty)
        #expect(!m.silenciado(en: 600))
        #expect(durante(&m, 2, desde: 600, baja).map(\.tipo) == [.potenciaBaja])
    }

    @Test("Quitar el silencio antes de tiempo")
    func quitarSilencio() {
        var m = MotorAvisos(fcMax: 185)
        m.silenciar(hasta: 600)
        m.quitarSilencio()
        #expect(!m.silenciado(en: 10))
    }

    // MARK: Tiempo fuera de zona

    @Test("Cuenta el tiempo fuera de zona aunque el aviso no se vea (silenciado o antes de aparecer)")
    func tiempoFueraDeZona() {
        var m = MotorAvisos(fcMax: 185)
        var lenta = erg
        lenta.cadencia = 70
        durante(&m, 31, desde: 0, lenta)  // 30 s con la cadencia baja (la primera lectura no suma)
        m.silenciar(hasta: 10_000)
        var baja = erg
        baja.potencia = 120
        durante(&m, 61, desde: 31, baja)  // 61 s por debajo, silenciado
        durante(&m, 10, desde: 92, erg)
        let f = m.fueraDeZona
        #expect(f.cadencia == 30)
        #expect(f.potenciaBaja == 61)
        #expect(f.potenciaAlta == 0)
        #expect(f.filas.map(\.etiqueta) == ["Por debajo del objetivo", "Cadencia fuera"])
    }

    @Test("En pausa no se cuenta tiempo fuera de zona")
    func fueraDeZonaEnPausa() {
        var m = MotorAvisos(fcMax: 185)
        var lenta = erg
        lenta.cadencia = 70
        durante(&m, 11, desde: 0, lenta)
        m.reiniciar(en: 11)
        durante(&m, 11, desde: 500, lenta)
        #expect(m.fueraDeZona.cadencia == 20)
    }
}
