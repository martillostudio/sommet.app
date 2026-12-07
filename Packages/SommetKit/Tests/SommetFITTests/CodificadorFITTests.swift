import Foundation
import SommetKit
import Testing

@testable import SommetFIT

@Suite("Codificador FIT")
struct CodificadorFITTests {
    let inicio = Date(timeIntervalSince1970: 1_800_000_000)
    let cabecera = CabeceraSesion(
        id: UUID(uuidString: "12345678-0000-0000-0000-000000000001") ?? UUID(),
        inicio: Date(timeIntervalSince1970: 1_800_000_000),
        nombre: "Prueba", workoutID: "ss-2x20", ftp: 200)

    /// 60 s a 200 W, pausa de 30 s y 60 s a 100 W.
    var muestras: [Muestra] {
        var m: [Muestra] = []
        for s in 0..<120 {
            let reloj = Double(s < 60 ? s : s + 30)
            m.append(
                Muestra(
                    segundo: s, reloj: reloj, potencia: s < 60 ? 200 : 100, cadencia: 90, velocidad: 36,
                    distancia: Double(s + 1) * 10, pulso: s == 5 ? nil : 140))
        }
        return m
    }

    func archivo(vueltas: [Range<Int>]? = nil) throws -> LectorFIT {
        let resumen = ResumenSesion(
            muestras: muestras, ftp: 200, fcMax: 190, limitesZonasPotencia: [], limitesZonasPulso: [])
        let data = CodificadorFIT.codificar(
            cabecera: cabecera, muestras: muestras, resumen: resumen, vueltas: vueltas,
            zonaHoraria: TimeZone(identifier: "Europe/Madrid") ?? .current)
        return try LectorFIT(data)
    }

    @Test("CRC-16 del formato FIT (CRC-16/ARC): valor de control de «123456789»")
    func crc() {
        #expect(CodificadorFIT.crc(Array("123456789".utf8)) == 0xBB3D)
        #expect(CodificadorFIT.crc([]) == 0)
    }

    @Test("Cabecera y CRC correctos; perfil 21.40")
    func estructura() throws {
        let f = try archivo()
        #expect(f.versionPerfil == 2140)
    }

    @Test("file_id: actividad, fabricante development, serie estable sacada del id")
    func fileId() throws {
        let f = try archivo()
        let id = try #require(f.de(0).first)
        #expect(id.campos[0] == 4)
        #expect(id.campos[1] == 255)
        #expect(id.campos[4] == UInt64(CodificadorFIT.timestamp(inicio)))
        let otra = try archivo()
        #expect(otra.de(0).first?.campos[3] == id.campos[3])
        #expect((id.campos[3] ?? 0) != 0)
    }

    @Test("Un registro por muestra, con la hora real (las pausas dejan hueco)")
    func registros() throws {
        let r = try archivo().de(20)
        #expect(r.count == 120)
        let t0 = UInt64(CodificadorFIT.timestamp(inicio))
        #expect(r[0].campos[253] == t0)
        #expect(r[59].campos[253] == t0 + 59)
        #expect(r[60].campos[253] == t0 + 90)
        #expect(r[0].campos[7] == 200)  // potencia
        #expect(r[60].campos[7] == 100)
        #expect(r[0].campos[4] == 90)  // cadencia
        #expect(r[0].campos[3] == 140)  // pulso
        #expect(r[5].campos[3] == 0xFF)  // sin pulso = valor inválido
        #expect(r[0].campos[5] == 1000)  // distancia en cm
        #expect(r[0].campos[6] == 10_000)  // velocidad en mm/s
    }

    @Test("Con posición (rutas en SIM): latitud y longitud en semicírculos y altitud, para el mapa")
    func posicion() throws {
        var m = Array(muestras.prefix(3))
        m[1].latitud = 43.2307
        m[1].longitud = -5.882
        m[1].altitud = 317.4
        let resumen = ResumenSesion(muestras: m, ftp: 200, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: [])
        let lector = try LectorFIT(CodificadorFIT.codificar(cabecera: cabecera, muestras: m, resumen: resumen))
        #expect(lector.de(18).first?.campos[6] == 58)  // actividad virtual
        #expect(lector.de(19).first?.campos[39] == 58)
        let r = lector.de(20)
        #expect(r.count == 3)
        #expect(r[0].campos[0] == nil)  // sin posición, sin campos de posición
        let semicirculos = 2_147_483_648.0 / 180
        let lat = Double(Int32(truncatingIfNeeded: try #require(r[1].campos[0]))) / semicirculos
        let lon = Double(Int32(truncatingIfNeeded: try #require(r[1].campos[1]))) / semicirculos
        #expect(abs(lat - 43.2307) < 1e-6)
        #expect(abs(lon - -5.882) < 1e-6)
        #expect(r[1].campos[2] == UInt64(((317.4 + 500) * 5).rounded()))  // altitud: escala 5, desfase 500
        #expect(r[2].campos[0] == nil)
    }

    @Test("La pausa sale como parada y vuelta del cronómetro")
    func pausa() throws {
        let e = try archivo().de(21)
        let t0 = UInt64(CodificadorFIT.timestamp(inicio))
        // inicio, parada al empezar la pausa, vuelta al seguir y parada final
        #expect(e.map { $0.campos[1] } == [0, 4, 0, 4])
        #expect(e[1].campos[253] == t0 + 59)
        #expect(e[2].campos[253] == t0 + 90)
    }

    @Test("session: ciclismo en interior con las métricas de SOMMET")
    func session() throws {
        let s = try #require(try archivo().de(18).first)
        #expect(s.campos[5] == 2)  // ciclismo
        #expect(s.campos[6] == 6)  // en interior
        #expect(s.campos[8] == 120_000)  // tiempo de cronómetro (ms)
        #expect(s.campos[7] == 150_000)  // tiempo total con la pausa (ms)
        #expect(s.campos[9] == 120_000)  // distancia (cm)
        #expect(s.campos[20] == 150)  // potencia media
        #expect(s.campos[21] == 200)  // máxima
        #expect(s.campos[45] == 200)  // FTP
        #expect(s.campos[26] == 1)  // vueltas
        #expect((s.campos[34] ?? 0) > 150)  // NP
    }

    @Test("Una vuelta por intervalo, cada una con sus medias")
    func vueltas() throws {
        let f = try archivo(vueltas: [0..<60, 60..<120])
        let v = f.de(19)
        #expect(v.count == 2)
        #expect(v[0].campos[19] == 200)
        #expect(v[1].campos[19] == 100)
        #expect(v[0].campos[8] == 60_000)
        #expect(f.de(18).first?.campos[26] == 2)
    }

    @Test("activity al final, con la hora local")
    func activity() throws {
        let f = try archivo()
        let a = try #require(f.de(34).first)
        #expect(a.campos[1] == 1)  // una sesión
        #expect(f.mensajes.last?.global == 34)
        let fin = UInt64(CodificadorFIT.timestamp(inicio)) + 150
        // Madrid en enero: UTC+1
        #expect(a.campos[5] == fin + 3600)
    }

    @Test("Sin muestras sale un archivo válido igualmente")
    func vacio() throws {
        let data = CodificadorFIT.codificar(
            cabecera: cabecera, muestras: [],
            resumen: ResumenSesion(muestras: [], ftp: 200, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: []))
        let f = try LectorFIT(data)
        #expect(f.de(20).isEmpty)
        #expect(f.de(18).count == 1)
    }
}

/// `make exportar-fit`: convierte la exportación real de taylor-zwift en archivos .fit para probarlos
/// a mano en intervals.icu y Garmin Connect. No hay datos en el repo.
@Suite(
    "Exportar a .fit las actividades reales",
    .enabled(if: ProcessInfo.processInfo.environment["SOMMET_FIT_SALIDA"] != nil))
struct ExportarFITRealTests {
    @Test("Cada actividad pasa a un .fit válido")
    func exportar() throws {
        let entorno = ProcessInfo.processInfo.environment
        let origen = URL(fileURLWithPath: try #require(entorno["SOMMET_EXPORTACION_TAYLOR"]))
        let salida = URL(fileURLWithPath: try #require(entorno["SOMMET_FIT_SALIDA"]))
        try FileManager.default.createDirectory(at: salida, withIntermediateDirectories: true)
        let e = try ExportacionTaylor(carpeta: origen)
        for a in e.actividades {
            let muestras = a.muestras
            let resumen = ResumenSesion(
                muestras: muestras, ftp: a.ftp, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: [])
            let data = CodificadorFIT.codificar(cabecera: a.cabecera, muestras: muestras, resumen: resumen)
            let f = try LectorFIT(data)
            #expect(f.de(20).count == muestras.count)
            let fecha = a.start.formatted(.iso8601.year().month().day())
            let nombre = "\(fecha) \(a.name)".replacingOccurrences(of: "/", with: "-")
            try data.write(to: salida.appendingPathComponent("\(nombre).fit"))
            print("FIT \(nombre).fit  \(data.count / 1024) KB")
        }
    }
}
