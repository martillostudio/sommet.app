import Testing

@testable import SommetKit

@Suite("Modo ERG")
struct ControladorERGTests {
    /// 60 s al 50 %, 60 s al 100 %, rampa de 60 s del 100 % al 50 % y 30 s libres.
    let workout = Workout(
        id: "e", name: "e", category: .threshold, summary: "",
        steps: [
            .steady(seconds: 60, power: 0.5), .steady(seconds: 60, power: 1.0),
            .ramp(seconds: 60, from: 1.0, to: 0.5), .freeRide(seconds: 30),
        ])

    @Test("Objetivo = fracción del FTP × FTP")
    func objetivo() {
        let erg = ControladorERG(workout: workout, ftp: 200)
        #expect(erg.objetivo(en: 30) == 100)
        #expect(erg.objetivo(en: 90) == 200)
        #expect(erg.objetivo(en: 150) == 150)  // mitad de la rampa
    }

    @Test("Al cambiar de bloque sube en 3 s, sin tirón")
    func rampaDeTransicion() {
        let erg = ControladorERG(workout: workout, ftp: 200)
        #expect(erg.objetivo(en: 60) == 100)
        #expect(erg.objetivo(en: 61.5) == 150)
        #expect(erg.objetivo(en: 63) == 200)
        // Una rampa que empieza donde acababa el bloque anterior no necesita suavizado.
        #expect(erg.objetivo(en: 121) == Int((200 * (1.0 - 0.5 / 60)).rounded()))
    }

    @Test("Tramos libres y fin del entreno: sin objetivo (el rodillo va en SIM llano)")
    func libre() {
        let erg = ControladorERG(workout: workout, ftp: 200)
        #expect(erg.objetivo(en: 190) == nil)
        #expect(erg.objetivo(en: 500) == nil)
    }

    @Test("Del libre a un bloque no hay rampa: va directo al objetivo")
    func despuesDeLibre() {
        let w = Workout(
            id: "l", name: "l", category: .test, summary: "",
            steps: [.freeRide(seconds: 10), .steady(seconds: 10, power: 1)])
        #expect(ControladorERG(workout: w, ftp: 200).objetivo(en: 10.5) == 200)
    }

    @Test("Intensidad ±5 %, entre 50 % y 130 %, y se enseña como «105 %»")
    func intensidad() {
        var erg = ControladorERG(workout: workout, ftp: 200)
        erg.subirIntensidad()
        #expect(erg.objetivo(en: 90) == 210)
        #expect(erg.intensidadTexto == "105\u{00A0}%")
        for _ in 0..<20 { erg.subirIntensidad() }
        #expect(abs(erg.intensidad - 1.3) < 1e-9)
        for _ in 0..<40 { erg.bajarIntensidad() }
        #expect(abs(erg.intensidad - 0.5) < 1e-9)
        #expect(erg.objetivo(en: 90) == 100)
    }

    @Test("Cadencia baja 3 s: baja el objetivo un 20 % hasta volver a 70 rpm")
    func cadenciaBaja() {
        var erg = ControladorERG(workout: workout, ftp: 200)
        erg.cadencia(55, en: 0)
        erg.cadencia(55, en: 2.9)
        #expect(!erg.protegiendo)
        erg.cadencia(52, en: 3)
        #expect(erg.protegiendo)
        #expect(erg.objetivo(en: 90) == 160)
        erg.cadencia(65, en: 5)
        #expect(erg.protegiendo)  // aún no ha vuelto a 70
        erg.cadencia(72, en: 6)
        #expect(!erg.protegiendo)
        #expect(erg.objetivo(en: 90) == 200)
    }

    @Test("Un momento de cadencia baja no basta")
    func cadenciaBajaCorta() {
        var erg = ControladorERG(workout: workout, ftp: 200)
        erg.cadencia(50, en: 0)
        erg.cadencia(85, en: 1)
        erg.cadencia(50, en: 2)
        erg.cadencia(50, en: 4)
        #expect(!erg.protegiendo)
    }

    @Test("Sin dato de cadencia no se toca nada")
    func sinCadencia() {
        var erg = ControladorERG(workout: workout, ftp: 200)
        erg.cadencia(nil, en: 0)
        erg.cadencia(nil, en: 10)
        #expect(!erg.protegiendo)
    }
}
