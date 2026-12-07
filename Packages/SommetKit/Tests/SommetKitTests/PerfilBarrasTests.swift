import Testing

@testable import SommetKit

@Suite("Perfil de etapa en barras")
struct PerfilBarrasTests {
    @Test("Reparte los tramos en barras iguales con la media ponderada")
    func media() {
        // 10 min a 0,5 y 10 min a 1,0 en 4 barras de 5 min.
        let p = PerfilBarras(tramos: [Tramo(longitud: 600, valor: 0.5), Tramo(longitud: 600, valor: 1.0)], barras: 4)
        #expect(p.valores == [0.5, 0.5, 1.0, 1.0])
    }

    @Test("Una barra que cae entre dos tramos mezcla los dos")
    func mezcla() {
        let p = PerfilBarras(tramos: [Tramo(longitud: 1, valor: 0), Tramo(longitud: 1, valor: 1)], barras: 1)
        #expect(p.valores == [0.5])
    }

    @Test("Muchos tramos cortos dentro de cada barra")
    func tramosCortos() {
        let tramos = [0.0, 1, 0, 1, 1, 1].map { Tramo(longitud: 1, valor: $0) }
        #expect(PerfilBarras(tramos: tramos, barras: 3).valores == [0.5, 0.5, 1])
        #expect(PerfilBarras(tramos: tramos, barras: 2).valores == [1.0 / 3, 1])
    }

    @Test("«ESTÁS AQUÍ»: la barra de la posición actual")
    func aqui() {
        let tramos = [Tramo(longitud: 1000, valor: 1)]
        #expect(PerfilBarras(tramos: tramos, barras: 10, posicion: 0).indiceActual == 0)
        #expect(PerfilBarras(tramos: tramos, barras: 10, posicion: 349).indiceActual == 3)
        #expect(PerfilBarras(tramos: tramos, barras: 10, posicion: 1000).indiceActual == 9)
        #expect(PerfilBarras(tramos: tramos, barras: 10, posicion: 2000).indiceActual == 9)
        #expect(PerfilBarras(tramos: tramos, barras: 10).indiceActual == nil)
    }

    @Test("Sin tramos o sin barras, vacío")
    func vacio() {
        #expect(PerfilBarras(tramos: [], barras: 10).valores.isEmpty)
        #expect(PerfilBarras(tramos: [Tramo(longitud: 1, valor: 1)], barras: 0).valores.isEmpty)
    }

    @Test("Rango para dibujar: mínimo y máximo de las barras")
    func rango() {
        let p = PerfilBarras(tramos: [Tramo(longitud: 1, valor: -2), Tramo(longitud: 1, valor: 8)], barras: 2)
        #expect(p.minimo == -2)
        #expect(p.maximo == 8)
    }
}

@Suite("Zonas")
struct ZonasTests {
    let limites = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]

    @Test("Zona de potencia (1–7) según los límites del perfil")
    func potencia() {
        #expect(Zonas.potencia(fraccionFTP: 0.40, limites: limites) == 1)
        #expect(Zonas.potencia(fraccionFTP: 0.55, limites: limites) == 2)
        #expect(Zonas.potencia(fraccionFTP: 0.88, limites: limites) == 3)
        #expect(Zonas.potencia(fraccionFTP: 1.00, limites: limites) == 4)
        #expect(Zonas.potencia(fraccionFTP: 1.10, limites: limites) == 5)
        #expect(Zonas.potencia(fraccionFTP: 1.30, limites: limites) == 6)
        #expect(Zonas.potencia(fraccionFTP: 2.00, limites: limites) == 7)
    }

    @Test("Tramo de pendiente (0 bajada o llano … 5 muy dura)")
    func pendiente() {
        #expect(Zonas.pendiente(-4) == 0)
        #expect(Zonas.pendiente(1) == 1)
        #expect(Zonas.pendiente(3) == 2)
        #expect(Zonas.pendiente(6.5) == 3)
        #expect(Zonas.pendiente(9) == 4)
        #expect(Zonas.pendiente(14) == 5)
    }

    @Test("Zona de pulso por fracción de la FC máxima")
    func zonaPulso() {
        let l = [0.60, 0.70, 0.80, 0.90]
        #expect(Zonas.pulso(fraccionFCMax: 0.50, limites: l) == 1)
        #expect(Zonas.pulso(fraccionFCMax: 0.60, limites: l) == 2)
        #expect(Zonas.pulso(fraccionFCMax: 0.75, limites: l) == 3)
        #expect(Zonas.pulso(fraccionFCMax: 0.85, limites: l) == 4)
        #expect(Zonas.pulso(fraccionFCMax: 0.99, limites: l) == 5)
    }
}
