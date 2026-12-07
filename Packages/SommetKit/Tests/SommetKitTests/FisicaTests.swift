import Testing

@testable import SommetKit

@Suite("Modelo físico")
struct ModeloFisicoTests {
    let carretera = ModeloFisico.carretera(pesoCiclistaKg: 75)

    @Test("200 W en llano en carretera van a 32–34 km/h")
    func llanoCarretera() {
        let kmh = carretera.velocidad(potencia: 200, pendiente: 0) * 3.6
        #expect(kmh > 32 && kmh < 34, "\(kmh) km/h")
    }

    @Test("Subir al 7 % con 250 W va a 13–14,5 km/h")
    func subida() {
        let kmh = carretera.velocidad(potencia: 250, pendiente: 7) * 3.6
        #expect(kmh > 13 && kmh < 14.5, "\(kmh) km/h")
    }

    @Test("Bajar al 5 % sin pedalear va a 45–55 km/h")
    func bajadaSinPedalear() {
        let kmh = carretera.velocidad(potencia: 0, pendiente: -5) * 3.6
        #expect(kmh > 45 && kmh < 55, "\(kmh) km/h")
    }

    @Test("Potencia y velocidad son inversas", arguments: [-6.0, -2, 0, 3, 8, 12])
    func idaYVuelta(pendiente: Double) {
        for vatios in [50.0, 150, 300, 600] {
            let v = carretera.velocidad(potencia: vatios, pendiente: pendiente)
            #expect(abs(carretera.potencia(velocidad: v, pendiente: pendiente) - vatios) < 0.5)
        }
    }

    @Test("Más vatios, más velocidad")
    func monotona() {
        let velocidades = stride(from: 0.0, through: 800, by: 50).map {
            carretera.velocidad(potencia: $0, pendiente: 2)
        }
        #expect(zip(velocidades, velocidades.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test("La gravel va más lenta que la de carretera con los mismos vatios")
    func gravel() {
        let gravel = ModeloFisico.gravel(pesoCiclistaKg: 75)
        #expect(gravel.velocidad(potencia: 200, pendiente: 0) < carretera.velocidad(potencia: 200, pendiente: 0))
    }

    @Test("Resistencia del viento para el rodillo: CdA·ρ/2")
    func resistenciaViento() {
        #expect(abs(carretera.resistenciaViento - 0.5 * 1.225 * 0.32) < 1e-9)
    }
}

@Suite("Marchas virtuales")
struct MarchasVirtualesTests {
    /// `#expect` no deja llamar a métodos que mutan: se hace fuera y se devuelve el resultado.
    func cambiar(_ m: inout MarchasVirtuales, _ cambio: (inout MarchasVirtuales) -> Bool) -> Bool {
        cambio(&m)
    }

    @Test("Empieza en el plato grande con una marcha de llano")
    func inicio() {
        let m = MarchasVirtuales(DrivetrainPreset.road2x12)
        #expect(m.platoActual == 50)
        #expect(m.pinonActual == 19)
        #expect(m.total == 24)
        #expect(m.descripcion == "50×19")
    }

    @Test("Más dura baja de piñón hasta el último")
    func masDura() {
        var m = MarchasVirtuales(DrivetrainPreset.road2x12)
        var pinones = [m.pinonActual]
        while m.masDura() { pinones.append(m.pinonActual) }
        #expect(pinones == [19, 17, 15, 14, 13, 12, 11])
        #expect(cambiar(&m, { $0.masDura() }) == false)
    }

    @Test("Más blanda sube de piñón hasta el último")
    func masBlanda() {
        var m = MarchasVirtuales(DrivetrainPreset.road2x12)
        while m.masBlanda() {}
        #expect(m.pinonActual == 34)
        #expect(m.numero == 13)
    }

    @Test("Número de marcha: 1 es la más blanda (plato pequeño, piñón grande)")
    func numero() {
        var m = MarchasVirtuales(DrivetrainPreset.road2x12)
        #expect(cambiar(&m, { $0.cambiarPlato() }))
        while m.masBlanda() {}
        #expect(m.numero == 1)
        #expect(cambiar(&m, { $0.cambiarPlato() }))
        while m.masDura() {}
        #expect(m.numero == 24)
    }

    @Test("Cambiar de plato conserva el piñón; con un solo plato no hace nada")
    func plato() {
        var m = MarchasVirtuales(DrivetrainPreset.road2x12)
        #expect(cambiar(&m, { $0.cambiarPlato() }))
        #expect(m.platoActual == 34)
        #expect(m.pinonActual == 19)
        #expect(cambiar(&m, { $0.cambiarPlato() }))
        #expect(m.platoActual == 50)

        var grizl = MarchasVirtuales(DrivetrainPreset.grx1x12)
        #expect(cambiar(&grizl, { $0.cambiarPlato() }) == false)
        #expect(grizl.total == 12)
    }

    @Test("Velocidad de la rueda: cadencia × relación × circunferencia")
    func velocidad() {
        var m = MarchasVirtuales(DrivetrainPreset.road2x12)
        while m.masDura() {}
        let esperada = 90.0 / 60 * 50 / 11 * DrivetrainPreset.roadWheelCircumference
        #expect(abs(m.velocidad(cadencia: 90) - esperada) < 1e-9)
    }

    @Test("Un desarrollo vacío no rompe nada")
    func vacio() {
        let m = MarchasVirtuales(platos: [], pinones: [])
        #expect(m.total >= 1)
        #expect(m.relacion > 0)
    }
}

@Suite("Física del rodaje (las dos estrategias)")
struct FisicaRodajeTests {
    let modelo = ModeloFisico.carretera(pesoCiclistaKg: 75)

    func fisica(_ e: EstrategiaMarchas) -> FisicaRodaje {
        FisicaRodaje(modelo: modelo, estrategia: e, relacionRodillo: 50.0 / 17)
    }

    func pendiente(_ o: ObjetivoRodillo) -> Double? {
        if case .simulacion(let p) = o { return p.gradePercent }
        return nil
    }

    @Test("Pendiente equivalente: con la marcha del rodillo, la pendiente no cambia")
    func mismaMarcha() {
        let o = fisica(.pendienteEquivalente).objetivo(
            pendiente: 3, relacion: 50.0 / 17, cadencia: 90, velocidadRodillo: 8)
        #expect(pendiente(o) == 3)
    }

    @Test("Pendiente equivalente: marcha más dura, más pendiente; más blanda, menos")
    func masDuraMasPendiente() {
        let f = fisica(.pendienteEquivalente)
        let dura = pendiente(f.objetivo(pendiente: 0, relacion: 50.0 / 13, cadencia: 90, velocidadRodillo: 8))!
        let blanda = pendiente(f.objetivo(pendiente: 0, relacion: 34.0 / 24, cadencia: 90, velocidadRodillo: 8))!
        #expect(dura > 0)
        #expect(blanda < 0)
    }

    @Test("Pendiente equivalente: el rodillo pide la potencia de la velocidad virtual")
    func potenciaEquivalente() {
        let relacion = 50.0 / 14
        let r = relacion / (50.0 / 17)
        let v = 8.0
        let o = fisica(.pendienteEquivalente).objetivo(
            pendiente: 2, relacion: relacion, cadencia: 90, velocidadRodillo: v)
        guard case .simulacion(let p) = o else {
            Issue.record("esperaba SIM")
            return
        }
        #expect(p.crr == modelo.crr)
        #expect(abs(p.windResistanceKgPerM - modelo.resistenciaViento) < 1e-9)
        let enRodillo = modelo.potencia(velocidad: v, pendiente: p.gradePercent)
        let virtual = modelo.potencia(velocidad: v * r, pendiente: 2)
        #expect(abs(enRodillo - virtual) / virtual < 0.02, "\(enRodillo) W frente a \(virtual) W")
    }

    @Test("Pendiente equivalente: se limita a lo que puede el rodillo")
    func limites() {
        let f = fisica(.pendienteEquivalente)
        let muyDura = pendiente(f.objetivo(pendiente: 15, relacion: 6, cadencia: 110, velocidadRodillo: 12))!
        let muyBlanda = pendiente(f.objetivo(pendiente: -30, relacion: 50.0 / 17, cadencia: 90, velocidadRodillo: 8))!
        #expect(muyDura == FisicaRodaje.pendienteMaxima)
        #expect(muyBlanda == FisicaRodaje.pendienteMinima)
    }

    @Test("Vatios virtuales: la potencia que pide la velocidad de la marcha, en pasos de 5 W")
    func vatiosVirtuales() {
        var m = MarchasVirtuales(DrivetrainPreset.road2x12)
        let f = fisica(.vatiosVirtuales)
        guard case .vatios(let w) = f.objetivo(pendiente: 0, relacion: m.relacion, cadencia: 90, velocidadRodillo: nil)
        else {
            Issue.record("esperaba ERG")
            return
        }
        let esperado = modelo.potencia(velocidad: m.velocidad(cadencia: 90), pendiente: 0)
        #expect(abs(Double(w) - esperado) <= 2.5)
        #expect(w % 5 == 0)

        _ = m.masDura()
        guard case .vatios(let w2) = f.objetivo(pendiente: 0, relacion: m.relacion, cadencia: 90, velocidadRodillo: nil)
        else { return }
        #expect(w2 > w)
    }

    @Test("Vatios virtuales: sin pedalear, rueda libre (SIM en llano); en bajada, un mínimo")
    func vatiosSinPedalear() {
        let f = fisica(.vatiosVirtuales)
        #expect(f.objetivo(pendiente: 0, relacion: 3, cadencia: nil, velocidadRodillo: nil) == .llano)
        #expect(f.objetivo(pendiente: 0, relacion: 3, cadencia: 10, velocidadRodillo: nil) == .llano)
        #expect(
            f.objetivo(pendiente: -8, relacion: 34.0 / 34, cadencia: 80, velocidadRodillo: nil)
                == .vatios(FisicaRodaje.vatiosMinimos))
    }
}
