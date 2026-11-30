import Foundation
import Testing

@testable import SommetKit

@Suite("Métricas de una sesión")
struct ResumenSesionTests {
    let limitesPotencia = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
    let limitesPulso = [0.60, 0.70, 0.80, 0.90]

    /// `segundos` muestras iguales a partir del segundo `desde`.
    func tramo(
        _ segundos: Int, vatios: Int?, rpm: Int? = 90, pulso: Int? = nil, kmh: Double = 36, desde: Int = 0,
        distanciaInicial: Double = 0
    ) -> [Muestra] {
        (0..<segundos).map { i in
            Muestra(
                segundo: desde + i, reloj: Double(desde + i), potencia: vatios, cadencia: rpm, velocidad: kmh,
                distancia: distanciaInicial + Double(i + 1) * kmh / 3.6, pulso: pulso)
        }
    }

    func resumen(_ m: [Muestra], ftp: Int = 200, fcMax: Int? = 190) -> ResumenSesion {
        ResumenSesion(
            muestras: m, ftp: ftp, fcMax: fcMax, limitesZonasPotencia: limitesPotencia,
            limitesZonasPulso: limitesPulso)
    }

    @Test("Una hora clavada al FTP: NP = FTP, IF 1, TSS 100, 720 kJ")
    func horaAlFTP() {
        let r = resumen(tramo(3600, vatios: 200))
        #expect(r.segundos == 3600)
        #expect(r.potenciaMedia == 200)
        #expect(abs((r.potenciaNormalizada ?? 0) - 200) < 1e-9)
        #expect(abs((r.factorIntensidad ?? 0) - 1) < 1e-9)
        #expect(abs((r.tss ?? 0) - 100) < 1e-9)
        #expect(abs(r.kilojulios - 720) < 1e-9)
    }

    @Test("Media hora al 50 %: IF 0,5 y TSS 12,5")
    func mediaHoraSuave() {
        let r = resumen(tramo(1800, vatios: 100))
        #expect(abs((r.factorIntensidad ?? 0) - 0.5) < 1e-9)
        #expect(abs((r.tss ?? 0) - 12.5) < 1e-9)
    }

    @Test("Potencia normalizada a mano: 10' a 100 W y 10' a 300 W")
    func normalizadaAMano() {
        // Medias de 30 s: 571 ventanas a 100 W, 29 que mezclan y 571 a 300 W.
        let m = tramo(600, vatios: 100) + tramo(600, vatios: 300, desde: 600)
        var cuartas = 0.0
        for k in 0..<(1200 - 29) {
            let ventana = (k..<(k + 30)).map { $0 < 600 ? 100.0 : 300.0 }
            cuartas += pow(ventana.reduce(0, +) / 30, 4)
        }
        let esperada = pow(cuartas / Double(1200 - 29), 0.25)
        let r = resumen(m)
        #expect(abs((r.potenciaNormalizada ?? 0) - esperada) < 1e-6)
        #expect(r.potenciaMedia == 200)
        // La NP siempre es ≥ que la media cuando la potencia varía.
        #expect((r.potenciaNormalizada ?? 0) > 250)
    }

    @Test("Los ceros cuentan en la media y en la NP; la cadencia media no cuenta los ceros")
    func ceros() {
        let m = tramo(60, vatios: 200, rpm: 90) + tramo(60, vatios: 0, rpm: 0, desde: 60)
        let r = resumen(m)
        #expect(r.potenciaMedia == 100)
        #expect(r.cadenciaMedia == 90)
        #expect(r.potenciaMaxima == 200)
    }

    @Test("Muestras sin potencia (sin dato) cuentan como 0")
    func sinDato() {
        let r = resumen(tramo(10, vatios: nil) + tramo(10, vatios: 100, desde: 10))
        #expect(r.potenciaMedia == 50)
        #expect(abs(r.kilojulios - 1) < 1e-9)
    }

    @Test("Pulso medio y máximo sin contar los huecos")
    func pulso() {
        var m = tramo(60, vatios: 150, pulso: 120)
        m += tramo(60, vatios: 150, pulso: nil, desde: 60)
        m += tramo(60, vatios: 150, pulso: 150, desde: 120)
        let r = resumen(m)
        #expect(r.pulsoMedio == 135)
        #expect(r.pulsoMaximo == 150)
    }

    @Test("Tiempo en zonas de potencia (1–7) y de pulso (1–5)")
    func zonas() {
        var m = tramo(100, vatios: 100, pulso: 100)
        m += tramo(50, vatios: 170, pulso: 140, desde: 100)
        m += tramo(30, vatios: 260, pulso: 175, desde: 150)
        let r = resumen(m)
        // 100 W = 50 % → Z1; 170 W = 85 % → Z3; 260 W = 130 % → Z6.
        #expect(r.tiempoEnZonasPotencia == [100, 0, 50, 0, 0, 30, 0])
        // FC máx 190: 100 → Z1 (<60 %); 140 = 73,7 % → Z3; 175 = 92 % → Z5.
        #expect(r.tiempoEnZonasPulso == [100, 0, 50, 0, 30])
    }

    @Test("Sin FC máxima no hay zonas de pulso")
    func sinFCMax() {
        let r = resumen(tramo(60, vatios: 150, pulso: 130), fcMax: nil)
        #expect(r.tiempoEnZonasPulso == nil)
    }

    @Test("Mejores potencias: 5 s, 1, 5 y 20 min")
    func mejores() {
        var m = tramo(1200, vatios: 180)
        m += tramo(300, vatios: 300, desde: 1200)
        m += tramo(60, vatios: 450, desde: 1500)
        m += tramo(5, vatios: 900, desde: 1560)
        let r = resumen(m)
        #expect(r.mejoresPotencias[5] == 900)
        // El mejor minuto: los 5 s a 900 W y los 55 s anteriores a 450 W.
        let mejorMinuto: Double = (5.0 * 900 + 55.0 * 450) / 60
        #expect(r.mejoresPotencias[60] == Int(mejorMinuto.rounded()))
        #expect(r.mejoresPotencias[1200] != nil)
        #expect(r.mejoresPotencias[3600] == nil)  // no hay una hora
    }

    @Test("Distancia y velocidad media")
    func distancia() {
        let r = resumen(tramo(3600, vatios: 200, kmh: 30))
        #expect(abs(r.distancia - 30_000) < 0.01)
        #expect(abs((r.velocidadMedia ?? 0) - 30) < 1e-9)
    }

    @Test("Sin muestras: todo vacío")
    func vacio() {
        let r = resumen([])
        #expect(r.segundos == 0)
        #expect(r.potenciaMedia == nil)
        #expect(r.tss == nil)
        #expect(r.mejoresPotencias.isEmpty)
    }

    @Test("Menos de 30 s: la NP es la media")
    func corta() {
        let r = resumen(tramo(10, vatios: 150))
        #expect(r.potenciaNormalizada == 150)
    }
}
