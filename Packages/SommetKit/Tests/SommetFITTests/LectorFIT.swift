import Foundation

@testable import SommetFIT

/// Lector FIT mínimo, solo para los tests: comprueba los CRC y devuelve los mensajes con sus campos.
struct LectorFIT {
    struct Mensaje {
        let global: UInt16
        let campos: [UInt8: UInt64]
    }

    enum Error: Swift.Error {
        case cabecera, crcCabecera, crcArchivo, definicionDesconocida(UInt8)
    }

    let mensajes: [Mensaje]
    let versionPerfil: UInt16

    init(_ data: Data) throws {
        let b = [UInt8](data)
        guard b.count >= 16, b[0] == 14, Array(b[8..<12]) == Array(".FIT".utf8) else { throw Error.cabecera }
        let crcCabecera = UInt16(b[12]) | UInt16(b[13]) << 8
        guard crcCabecera == CodificadorFIT.crc(b[0..<12]) else { throw Error.crcCabecera }
        versionPerfil = UInt16(b[2]) | UInt16(b[3]) << 8
        let tamano = Int(UInt32(b[4]) | UInt32(b[5]) << 8 | UInt32(b[6]) << 16 | UInt32(b[7]) << 24)
        let fin = 14 + tamano
        guard b.count == fin + 2 else { throw Error.cabecera }
        let crcArchivo = UInt16(b[fin]) | UInt16(b[fin + 1]) << 8
        guard crcArchivo == CodificadorFIT.crc(b[0..<fin]) else { throw Error.crcArchivo }

        var definiciones: [UInt8: (global: UInt16, campos: [(numero: UInt8, tamano: Int)])] = [:]
        var mensajes: [Mensaje] = []
        var i = 14
        while i < fin {
            let cabecera = b[i]
            let local = cabecera & 0x0F
            i += 1
            if cabecera & 0x40 != 0 {
                let global = UInt16(b[i + 2]) | UInt16(b[i + 3]) << 8
                let n = Int(b[i + 4])
                i += 5
                var campos: [(UInt8, Int)] = []
                for _ in 0..<n {
                    campos.append((b[i], Int(b[i + 1])))
                    i += 3
                }
                definiciones[local] = (global, campos)
            } else {
                guard let d = definiciones[local] else { throw Error.definicionDesconocida(local) }
                var campos: [UInt8: UInt64] = [:]
                for (numero, tamano) in d.campos {
                    var v: UInt64 = 0
                    for k in 0..<tamano { v |= UInt64(b[i + k]) << (8 * UInt64(k)) }
                    campos[numero] = v
                    i += tamano
                }
                mensajes.append(Mensaje(global: d.global, campos: campos))
            }
        }
        self.mensajes = mensajes
    }

    func de(_ global: UInt16) -> [Mensaje] {
        mensajes.filter { $0.global == global }
    }
}
