import Testing

@testable import SommetKit

@Suite("Panel de rodaje (lo que llevas frente a lo ideal)")
struct PanelRodajeTests {
    /// FC máx. 185 con los límites por defecto: Z2 111–130, Z3 130–148, Z4 148–167.
    let limites = [0.60, 0.70, 0.80, 0.90]
    let z2 = GuiaTramo(
        tramo: Workout(
            id: "z", name: "z", category: .endurance, summary: "", steps: [.steady(seconds: 1200, power: 0.65)]
        ).segments[0], ftp: 200, fcMax: 185, limitesPulso: [0.60, 0.70, 0.80, 0.90])

    @Test("Vatios: dentro del ±10 % del objetivo está en zona; fuera dice por dónde")
    func vatios() {
        let enZona = PanelRodaje.potencia(150, objetivo: 154)
        #expect(enZona.valor == "150")
        #expect(enZona.ideal == "154 W")
        #expect(enZona.estado == .enZona)
        #expect(PanelRodaje.potencia(130, objetivo: 154).estado == .bajo)
        #expect(PanelRodaje.potencia(180, objetivo: 154).estado == .alto)
        #expect(PanelRodaje.potencia(nil, objetivo: 154).valor == "—")
        #expect(PanelRodaje.potencia(150, objetivo: nil).estado == .sinIdeal)
    }

    @Test("Pulso: la zona en la que vas y la que toca")
    func pulso() {
        let p = PanelRodaje.pulso(125, fcMax: 185, limites: limites, guia: z2)
        #expect(p.valor == "125")
        #expect(p.detalle == "Z2")
        #expect(p.ideal == "Z2 · 111–130 ppm")
        #expect(p.estado == .enZona)
        let alto = PanelRodaje.pulso(140, fcMax: 185, limites: limites, guia: z2)
        #expect(alto.detalle == "Z3")
        #expect(alto.estado == .alto)
        #expect(PanelRodaje.pulso(100, fcMax: 185, limites: limites, guia: z2).detalle == "Z1")
        #expect(PanelRodaje.pulso(170, fcMax: 185, limites: limites, guia: z2).detalle == "Z5")
    }

    @Test("Pulso sin FC máxima: sin zona ni ideal")
    func pulsoSinFcMax() {
        let p = PanelRodaje.pulso(125, fcMax: nil, limites: limites, guia: nil)
        #expect(p.detalle == nil)
        #expect(p.ideal == nil)
        #expect(p.estado == .sinIdeal)
    }

    @Test("Cadencia: la ideal y su rango")
    func cadencia() {
        let c = PanelRodaje.cadencia(78, guia: z2)
        #expect(c.valor == "78")
        #expect(c.ideal == "90 rpm · 85–95")
        #expect(c.estado == .bajo)
        #expect(PanelRodaje.cadencia(90, guia: z2).estado == .enZona)
        #expect(PanelRodaje.cadencia(0, guia: z2).estado == .sinDato)
        #expect(PanelRodaje.cadencia(90, guia: nil).estado == .sinIdeal)
    }

    @Test("Texto del estado")
    func textoEstado() {
        #expect(PanelRodaje.Lectura.Estado.alto.texto == "Por encima")
        #expect(PanelRodaje.Lectura.Estado.bajo.texto == "Por debajo")
        #expect(PanelRodaje.Lectura.Estado.enZona.texto == "En zona")
        #expect(PanelRodaje.Lectura.Estado.sinIdeal.texto == nil)
    }

    @Test("Barra fina: lo ideal en una sola cifra tras lo que llevas")
    func barraFina() {
        let b = PanelRodaje.Barra(objetivo: 154, guia: z2)
        #expect(b.potencia == "/ 154 W")
        #expect(b.cadencia == "/ 90 rpm")
        #expect(b.pulso == "ppm · Z2")
        // Rodaje libre o tramo sin guía: solo la unidad.
        let libre = PanelRodaje.Barra(objetivo: nil, guia: nil)
        #expect(libre.potencia == "W")
        #expect(libre.cadencia == "rpm")
        #expect(libre.pulso == "ppm")
        // Sin FC máxima no hay zona, pero sí cadencia.
        let sinFc = GuiaTramo(tramo: Workout(
            id: "z", name: "z", category: .endurance, summary: "", steps: [.steady(seconds: 1200, power: 0.65)]
        ).segments[0], ftp: 200, fcMax: nil, limitesPulso: limites)
        #expect(PanelRodaje.Barra(objetivo: 130, guia: sinFc).pulso == "ppm")
        #expect(PanelRodaje.Barra(objetivo: 130, guia: sinFc).cadencia == "/ 90 rpm")
    }
}
