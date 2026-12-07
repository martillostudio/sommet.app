import Foundation
import Testing

@testable import SommetKit

@Suite("Registro de los mandos")
struct RegistroMandosTests {
    let utc = TimeZone(identifier: "UTC") ?? .current
    let origen = Date(timeIntervalSince1970: 1_800_000_000)  // 2027-01-15 08:00:00 UTC

    func fecha(_ s: Double) -> Date { origen.addingTimeInterval(s) }

    @Test("Cada suceso queda con su hora en el texto exportado")
    func texto() {
        var r = RegistroMandos()
        r.apuntar(.conectado, mando: "Click 1A2B", fecha: fecha(0), instante: 0)
        r.apuntar(.pulsacion(.a, contada: true), mando: "Click 1A2B", fecha: fecha(1.25), instante: 1.25)
        r.apuntar(.pulsacion(.a, contada: false), mando: "Click 9F00", fecha: fecha(1.4), instante: 1.4)
        r.apuntar(.bateria(80), mando: "Click 1A2B", fecha: fecha(5), instante: 5)
        r.apuntar(.reconexionSilenciosa(silencio: 21.3), mando: "Click 1A2B", fecha: fecha(30), instante: 30)
        r.apuntar(.desconectado(error: nil), mando: "Click 1A2B", fecha: fecha(30.1), instante: 30.1)
        r.apuntar(.recuperado(tras: 1.62), mando: "Click 1A2B", fecha: fecha(31.7), instante: 31.7)

        let lineas = r.texto(zonaHoraria: utc).split(separator: "\n").map(String.init)
        #expect(lineas.contains("08:00:00.000  Click 1A2B  conectado"))
        #expect(lineas.contains("08:00:01.250  Click 1A2B  pulsación A"))
        #expect(lineas.contains("08:00:01.400  Click 9F00  eco de A (ignorado)"))
        #expect(lineas.contains("08:00:05.000  Click 1A2B  batería 80 %"))
        #expect(lineas.contains("08:00:30.000  Click 1A2B  21,3 s sin noticias: reconexión silenciosa"))
        #expect(lineas.contains("08:00:30.100  Click 1A2B  desconectado"))
        #expect(lineas.contains("08:00:31.700  Click 1A2B  recuperado en 1,6 s"))
    }

    @Test("Resumen por mando: pulsaciones, ecos, desconexiones y lo que tarda en volver")
    func resumen() throws {
        var r = RegistroMandos()
        let m = "Click 1A2B"
        r.apuntar(.pulsacion(.a, contada: true), mando: m, fecha: fecha(0), instante: 0)
        r.apuntar(.pulsacion(.b, contada: true), mando: m, fecha: fecha(1), instante: 1)
        r.apuntar(.pulsacion(.b, contada: false), mando: m, fecha: fecha(2), instante: 2)
        r.apuntar(.desconectado(error: "lejos"), mando: m, fecha: fecha(3), instante: 3)
        r.apuntar(.reconexionSilenciosa(silencio: 20), mando: m, fecha: fecha(4), instante: 4)
        r.apuntar(.recuperado(tras: 1), mando: m, fecha: fecha(5), instante: 5)
        r.apuntar(.reconexionSilenciosa(silencio: 22), mando: m, fecha: fecha(40), instante: 40)
        r.apuntar(.recuperado(tras: 3), mando: m, fecha: fecha(43), instante: 43)

        let resumen = try #require(r.resumen.first)
        #expect(resumen.mando == m)
        #expect(resumen.pulsaciones == 2)
        #expect(resumen.ecos == 1)
        #expect(resumen.desconexiones == 1)
        #expect(resumen.reconexionesSilenciosas == 2)
        #expect(resumen.recuperacionMedia == 2)
        #expect(resumen.recuperacionMaxima == 3)
    }

    @Test("Deduce el izquierdo por sus botones propios (flechas, marcha −)")
    func lado() {
        var r = RegistroMandos()
        r.apuntar(.pulsacion(.a, contada: true), mando: "Click 1A2B", fecha: fecha(0), instante: 0)
        r.apuntar(.pulsacion(.left, contada: true), mando: "Click 9F00", fecha: fecha(1), instante: 1)
        r.apuntar(.pulsacion(.a, contada: false), mando: "Click 9F00", fecha: fecha(2), instante: 2)
        #expect(r.resumen.first { $0.mando == "Click 9F00" }?.esIzquierdo == true)
        #expect(r.resumen.first { $0.mando == "Click 1A2B" }?.esIzquierdo == false)
    }

    @Test("Guarda como mucho `capacidad` entradas (las más recientes)")
    func capacidad() {
        var r = RegistroMandos(capacidad: 3)
        for i in 0..<5 {
            r.apuntar(.bateria(i), mando: "C", fecha: fecha(Double(i)), instante: Double(i))
        }
        #expect(r.entradas.map(\.instante) == [2, 3, 4])
    }

    @Test("El texto empieza con el resumen")
    func cabecera() {
        var r = RegistroMandos()
        r.apuntar(.pulsacion(.a, contada: true), mando: "Click 1A2B", fecha: fecha(0), instante: 0)
        let texto = r.texto(zonaHoraria: utc)
        #expect(texto.hasPrefix("SOMMET · Registro de los mandos"))
        #expect(texto.contains("Click 1A2B: 1 pulsaciones, 0 ecos, 0 desconexiones, 0 reconexiones silenciosas"))
    }
}

@Suite("Vigilante de los mandos")
struct VigilanteMandosTests {
    let izq = UUID()
    let dcha = UUID()

    @Test("Solo vigila a los que mandan la batería periódicamente; avisa tras N s de silencio")
    func silencio() {
        var v = VigilanteMandos(silencioMaximo: 20)
        v.bateria(izq, en: -5)
        v.bateria(izq, en: 0)
        v.bateria(dcha, en: 0)  // el derecho la manda una vez al conectar y luego calla: no se vigila
        #expect(v.silenciosos(en: 19.9, conectados: [izq, dcha]).isEmpty)
        let s = v.silenciosos(en: 20.5, conectados: [izq, dcha])
        #expect(s.map(\.id) == [izq])
        #expect(s.first?.silencio == 20.5)
    }

    @Test("Una sola batería al conectar no basta para vigilarlo")
    func unaSolaBateria() {
        var v = VigilanteMandos(silencioMaximo: 20)
        v.bateria(dcha, en: 0)
        #expect(v.silenciosos(en: 300, conectados: [dcha]).isEmpty)
    }

    @Test("Al desconectarse se vuelve a contar: dos baterías en conexiones distintas no bastan")
    func porConexion() {
        var v = VigilanteMandos(silencioMaximo: 20)
        v.bateria(dcha, en: 0)
        v.desconectado(dcha)
        v.bateria(dcha, en: 30)
        #expect(v.silenciosos(en: 300, conectados: [dcha]).isEmpty)
    }

    @Test("Cualquier noticia (botones o batería) reinicia la cuenta")
    func actividad() {
        var v = VigilanteMandos(silencioMaximo: 20)
        v.bateria(izq, en: -5)
        v.bateria(izq, en: 0)
        v.actividad(izq, en: 15)
        #expect(v.silenciosos(en: 30, conectados: [izq]).isEmpty)
        #expect(!v.silenciosos(en: 36, conectados: [izq]).isEmpty)
    }

    @Test("No vigila a los que no están conectados ni a los olvidados")
    func noConectados() {
        var v = VigilanteMandos(silencioMaximo: 20)
        v.bateria(izq, en: -5)
        v.bateria(izq, en: 0)
        #expect(v.silenciosos(en: 60, conectados: []).isEmpty)
        v.olvidar(izq)
        #expect(v.silenciosos(en: 60, conectados: [izq]).isEmpty)
    }

    /// El izquierdo tal como se vio el 6-dic: batería cada 5 s desde que se conecta hasta que calla.
    private func hablando(_ v: inout VigilanteMandos, _ id: UUID, desde: Double, hasta: Double) {
        v.conectado(id, en: desde)
        var t = desde
        while t <= hasta {
            v.bateria(id, en: t)
            t += 5
        }
    }

    @Test("Sin saber cuánto aguanta, solo reconecta tras el silencio")
    func sinVidaAprendida() {
        var v = VigilanteMandos(silencioMaximo: 12)
        hablando(&v, izq, desde: 0, hasta: 570)
        #expect(v.revisar(en: 575, conectados: [izq]).isEmpty)
        #expect(v.revisar(en: 582.5, conectados: [izq]) == [.init(id: izq, motivo: .silencio(12.5))])
    }

    @Test("Aprende cuánto habla antes de callarse y reconecta 30 s antes, sin esperar al silencio")
    func preventiva() {
        var v = VigilanteMandos(silencioMaximo: 12)
        hablando(&v, izq, desde: 0, hasta: 570)
        _ = v.revisar(en: 583, conectados: [izq])  // calla a los 570 s: lo aprende
        #expect(v.vida(de: izq) == 570)
        v.desconectado(izq)
        hablando(&v, izq, desde: 1_000, hasta: 1_535)
        #expect(v.revisar(en: 1_535, conectados: [izq]).isEmpty)
        #expect(v.revisar(en: 1_540, conectados: [izq]) == [.init(id: izq, motivo: .preventiva(tras: 540))])
    }

    @Test("La preventiva espera a que lleves unos segundos sin pulsar")
    func preventivaEnReposo() {
        var v = VigilanteMandos(silencioMaximo: 12, reposo: 4)
        hablando(&v, izq, desde: 0, hasta: 570)
        _ = v.revisar(en: 583, conectados: [izq])
        v.desconectado(izq)
        hablando(&v, izq, desde: 1_000, hasta: 1_545)
        v.pulsacion(izq, en: 1_539)
        #expect(v.revisar(en: 1_541, conectados: [izq]).isEmpty)
        #expect(v.revisar(en: 1_543.5, conectados: [izq]) == [.init(id: izq, motivo: .preventiva(tras: 543.5))])
    }

    @Test("Una vida demasiado corta (un corte suelto al poco de conectar) no se aprende")
    func vidaCorta() {
        var v = VigilanteMandos(silencioMaximo: 12)
        hablando(&v, izq, desde: 0, hasta: 40)
        _ = v.revisar(en: 53, conectados: [izq])
        #expect(v.vida(de: izq) == nil)
    }

    @Test("El derecho (sin batería periódica) nunca se reconecta de forma preventiva")
    func derechoNo() {
        var v = VigilanteMandos(silencioMaximo: 12)
        v.conectado(dcha, en: 0)
        v.bateria(dcha, en: 0)
        #expect(v.revisar(en: 10_000, conectados: [dcha]).isEmpty)
    }
}
