import Foundation
import SommetKit

/// Escribe una sesión en formato FIT, el que entienden intervals.icu, Garmin Connect, Strava y
/// TrainingPeaks.
///
/// Implementación propia del formato (no usa el SDK de Garmin, cuya licencia es incompatible con la
/// GPL: ver `docs/decisiones.md`). Escribe lo mínimo que piden esos servicios: file_id, eventos del
/// cronómetro (también en las pausas), un record por segundo, una lap por vuelta, session y activity.
/// Deporte ciclismo, subdeporte en interior.
public enum CodificadorFIT {
    /// 31-dic-1989 00:00 UTC: el «año cero» de las fechas FIT.
    static let epocaFIT: TimeInterval = 631_065_600
    static let versionPerfil: UInt16 = 2140

    public static func timestamp(_ fecha: Date) -> UInt32 {
        UInt32(clamping: Int64(max(0, fecha.timeIntervalSince1970 - epocaFIT)))
    }

    // MARK: CRC

    /// Tabla de 16 entradas del CRC-16/ARC (polinomio 0xA001, el del formato FIT), calculada aquí.
    static let tablaCRC: [UInt16] = (0..<16).map { i in
        var c = UInt16(i)
        for _ in 0..<4 { c = c & 1 != 0 ? (c >> 1) ^ 0xA001 : c >> 1 }
        return c
    }

    /// CRC del formato FIT, de cuatro en cuatro bits.
    public static func crc(_ datos: some Sequence<UInt8>, inicial: UInt16 = 0) -> UInt16 {
        var crc = inicial
        for byte in datos {
            crc = (crc >> 4) ^ tablaCRC[Int((crc ^ UInt16(byte)) & 0xF)]
            crc = (crc >> 4) ^ tablaCRC[Int((crc ^ UInt16(byte >> 4)) & 0xF)]
        }
        return crc
    }

    // MARK: Tipos y escritura

    enum Tipo: UInt8 {
        case enumerado = 0x00
        case uint8 = 0x02
        case uint16 = 0x84
        case sint32 = 0x85
        case uint32 = 0x86
        case uint32z = 0x8C

        var tamano: Int {
            switch self {
            case .enumerado, .uint8: 1
            case .uint16: 2
            case .sint32, .uint32, .uint32z: 4
            }
        }

        /// Valor que significa «sin dato».
        var invalido: UInt64 {
            switch self {
            case .enumerado, .uint8: 0xFF
            case .uint16: 0xFFFF
            case .sint32: 0x7FFF_FFFF
            case .uint32: 0xFFFF_FFFF
            case .uint32z: 0
            }
        }

        /// Con signo, el valor ya va en complemento a dos: no se recorta.
        var maximo: UInt64 {
            if self == .sint32 { return 0xFFFF_FFFF }
            return invalido == 0 ? 0xFFFF_FFFE : invalido - 1
        }
    }

    struct Campo {
        let numero: UInt8
        let tipo: Tipo
        let valor: UInt64?

        init(_ numero: UInt8, _ tipo: Tipo, _ valor: UInt64?) {
            self.numero = numero
            self.tipo = tipo
            self.valor = valor
        }
    }

    struct Escritor {
        var bytes: [UInt8] = []
        private var definiciones: [UInt8: [UInt16]] = [:]

        /// Escribe un mensaje; si su forma cambia, antes escribe su definición.
        mutating func escribir(local: UInt8, global: UInt16, _ campos: [Campo]) {
            let firma = [global] + campos.map { UInt16($0.numero) << 8 | UInt16($0.tipo.rawValue) }
            if definiciones[local] != firma {
                definiciones[local] = firma
                bytes.append(0x40 | local)
                bytes.append(0)  // reservado
                bytes.append(0)  // little endian
                anadir(UInt64(global), tamano: 2)
                bytes.append(UInt8(campos.count))
                for c in campos {
                    bytes.append(c.numero)
                    bytes.append(UInt8(c.tipo.tamano))
                    bytes.append(c.tipo.rawValue)
                }
            }
            bytes.append(local)
            for c in campos {
                anadir(c.valor.map { Swift.min($0, c.tipo.maximo) } ?? c.tipo.invalido, tamano: c.tipo.tamano)
            }
        }

        private mutating func anadir(_ valor: UInt64, tamano: Int) {
            for i in 0..<tamano { bytes.append(UInt8((valor >> (8 * UInt64(i))) & 0xFF)) }
        }
    }

    // MARK: Codificar

    /// - Parameters:
    ///   - vueltas: rangos de segundos rodados (índices de `muestras`) de cada vuelta; `nil` = una sola.
    ///   - zonaHoraria: para la hora local de la actividad.
    public static func codificar(
        cabecera: CabeceraSesion, muestras: [Muestra], resumen: ResumenSesion, vueltas: [Range<Int>]? = nil,
        zonaHoraria: TimeZone = .current
    ) -> Data {
        var w = Escritor()
        let inicio = timestamp(cabecera.inicio)
        let duracionReloj = muestras.last.map { $0.reloj + 1 } ?? 0
        let fin = inicio &+ UInt32(duracionReloj.rounded())
        func hora(_ m: Muestra) -> UInt32 { inicio &+ UInt32(max(0, m.reloj.rounded())) }
        // Subdeporte: interior (6) o, si se rodó una ruta con posición, actividad virtual (58).
        let subdeporte: UInt64 = muestras.contains { $0.latitud != nil } ? 58 : 6

        // file_id: actividad, fabricante «development» (255); la serie sale del id (siempre igual).
        let serie = cabecera.id.uuid
        let numeroSerie =
            (UInt32(serie.0) << 24 | UInt32(serie.1) << 16 | UInt32(serie.2) << 8 | UInt32(serie.3)) | 1
        w.escribir(
            local: 0, global: 0,
            [
                Campo(0, .enumerado, 4), Campo(1, .uint16, 255), Campo(2, .uint16, 1),
                Campo(3, .uint32z, UInt64(numeroSerie)), Campo(4, .uint32, UInt64(inicio)),
            ])

        // event: arranca el cronómetro.
        w.escribir(local: 1, global: 21, evento(inicio, tipo: 0))

        var anterior: Muestra?
        for m in muestras {
            // Una pausa (hueco en el reloj) se marca como parada y vuelta del cronómetro.
            if let a = anterior, m.reloj - a.reloj > 1.5 {
                w.escribir(local: 1, global: 21, evento(hora(a), tipo: 4))
                w.escribir(local: 1, global: 21, evento(hora(m), tipo: 0))
            }
            var campos = [
                Campo(253, .uint32, UInt64(hora(m))),
                Campo(7, .uint16, entero(m.potencia)),
                Campo(4, .uint8, entero(m.cadencia)),
                Campo(3, .uint8, entero(m.pulso).flatMap { $0 > 0 ? $0 : nil }),
                Campo(5, .uint32, decimal(m.distancia * 100)),
                Campo(6, .uint16, decimal(m.velocidad.map { $0 / 3.6 * 1000 })),
            ]
            // Rutas en SIM: posición (semicírculos) y altitud (escala 5, desfase 500 m), para el mapa.
            if let lat = m.latitud, let lon = m.longitud {
                campos += [
                    Campo(0, .sint32, semicirculos(lat)), Campo(1, .sint32, semicirculos(lon)),
                    Campo(2, .uint16, decimal(m.altitud.map { ($0 + 500) * 5 })),
                ]
            }
            w.escribir(local: 2, global: 20, campos)
            anterior = m
        }

        // event: para el cronómetro.
        w.escribir(local: 1, global: 21, evento(fin, tipo: 4))

        // lap: una por vuelta, cada una con sus medias.
        let rangos = (vueltas ?? [0..<muestras.count]).filter { !$0.isEmpty || muestras.isEmpty }
        for rango in rangos {
            let tramo = rango.isEmpty ? [] : Array(muestras[rango.clamped(to: 0..<muestras.count)])
            let r = ResumenSesion(
                muestras: tramo, ftp: cabecera.ftp, fcMax: nil, limitesZonasPotencia: [], limitesZonasPulso: [])
            let desde = tramo.first.map(hora) ?? inicio
            let hasta = tramo.last.map { hora($0) &+ 1 } ?? fin
            let distanciaInicial = rango.lowerBound > 0 ? muestras[rango.lowerBound - 1].distancia : 0
            w.escribir(
                local: 3, global: 19,
                [
                    Campo(253, .uint32, UInt64(hasta)), Campo(0, .enumerado, 9), Campo(1, .enumerado, 1),
                    Campo(2, .uint32, UInt64(desde)), Campo(7, .uint32, UInt64(hasta - desde) * 1000),
                    Campo(8, .uint32, UInt64(tramo.count) * 1000),
                    Campo(9, .uint32, decimal((r.distancia - distanciaInicial) * 100)),
                    Campo(15, .uint8, entero(r.pulsoMedio)), Campo(16, .uint8, entero(r.pulsoMaximo)),
                    Campo(17, .uint8, entero(r.cadenciaMedia)), Campo(19, .uint16, entero(r.potenciaMedia)),
                    Campo(20, .uint16, entero(r.potenciaMaxima)), Campo(25, .enumerado, 2),
                    Campo(39, .enumerado, subdeporte),
                ])
        }

        // session: ciclismo en interior, con las métricas de SOMMET.
        let total = UInt64(duracionReloj * 1000)
        let cronometro = UInt64(resumen.segundos) * 1000
        let maxVelocidad = muestras.compactMap(\.velocidad).max()
        w.escribir(
            local: 4, global: 18,
            [
                Campo(253, .uint32, UInt64(fin)), Campo(0, .enumerado, 8), Campo(1, .enumerado, 1),
                Campo(2, .uint32, UInt64(inicio)), Campo(5, .enumerado, 2), Campo(6, .enumerado, subdeporte),
                Campo(7, .uint32, total), Campo(8, .uint32, cronometro),
                Campo(9, .uint32, decimal(resumen.distancia * 100)),
                Campo(11, .uint16, decimal(resumen.kilojulios)),
                Campo(14, .uint16, decimal(resumen.velocidadMedia.map { $0 / 3.6 * 1000 })),
                Campo(15, .uint16, decimal(maxVelocidad.map { $0 / 3.6 * 1000 })),
                Campo(16, .uint8, entero(resumen.pulsoMedio)), Campo(17, .uint8, entero(resumen.pulsoMaximo)),
                Campo(18, .uint8, entero(resumen.cadenciaMedia)), Campo(20, .uint16, entero(resumen.potenciaMedia)),
                Campo(21, .uint16, entero(resumen.potenciaMaxima)),
                Campo(25, .uint16, 0), Campo(26, .uint16, UInt64(rangos.count)),
                Campo(34, .uint16, decimal(resumen.potenciaNormalizada)),
                Campo(35, .uint16, decimal(resumen.tss.map { $0 * 10 })),
                Campo(36, .uint16, decimal(resumen.factorIntensidad.map { $0 * 1000 })),
                Campo(45, .uint16, UInt64(max(cabecera.ftp, 0))),
            ])

        // activity: una sesión; hora local.
        let desfase = Int64(zonaHoraria.secondsFromGMT(for: cabecera.inicio))
        w.escribir(
            local: 5, global: 34,
            [
                Campo(253, .uint32, UInt64(fin)), Campo(0, .uint32, cronometro), Campo(1, .uint16, 1),
                Campo(2, .enumerado, 0), Campo(3, .enumerado, 26), Campo(4, .enumerado, 1),
                Campo(5, .uint32, UInt64(max(0, Int64(fin) + desfase))),
            ])

        var cabeceraFIT: [UInt8] = [14, 0x20, UInt8(versionPerfil & 0xFF), UInt8(versionPerfil >> 8)]
        let tamano = UInt32(w.bytes.count)
        cabeceraFIT += [
            UInt8(tamano & 0xFF), UInt8((tamano >> 8) & 0xFF), UInt8((tamano >> 16) & 0xFF), UInt8(tamano >> 24),
        ]
        cabeceraFIT += Array(".FIT".utf8)
        let crcCabecera = crc(cabeceraFIT)
        cabeceraFIT += [UInt8(crcCabecera & 0xFF), UInt8(crcCabecera >> 8)]

        let archivo = cabeceraFIT + w.bytes
        let crcArchivo = crc(archivo)
        return Data(archivo + [UInt8(crcArchivo & 0xFF), UInt8(crcArchivo >> 8)])
    }

    /// Evento del cronómetro: tipo 0 = arranca, 4 = para del todo.
    private static func evento(_ t: UInt32, tipo: UInt64) -> [Campo] {
        [Campo(253, .uint32, UInt64(t)), Campo(0, .enumerado, 0), Campo(1, .enumerado, tipo)]
    }

    /// Grados a semicírculos (2³¹ = 180°), en complemento a dos.
    private static func semicirculos(_ grados: Double) -> UInt64 {
        let s = Int32(clamping: Int64((grados * 2_147_483_648 / 180).rounded()))
        return UInt64(UInt32(bitPattern: s))
    }

    private static func entero(_ v: Int?) -> UInt64? {
        v.flatMap { $0 >= 0 ? UInt64($0) : nil }
    }

    private static func decimal(_ v: Double?) -> UInt64? {
        v.flatMap { $0 >= 0 && $0.isFinite ? UInt64($0.rounded()) : nil }
    }
}
