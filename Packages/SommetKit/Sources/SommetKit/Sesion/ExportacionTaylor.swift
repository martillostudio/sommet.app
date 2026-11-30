import Foundation

/// Una actividad guardada por `taylor-zwift` (el laboratorio anterior a SOMMET).
public struct ActividadTaylor: Decodable, Equatable, Sendable {
    public struct MuestraTaylor: Decodable, Equatable, Sendable {
        public let t: Double
        public let power: Int?
        public let cadence: Int?
        public let speedKmh: Double?
        public let distance: Double
        public let heartRate: Int?
    }

    public let id: UUID
    public let start: Date
    public let name: String
    public let kind: String
    public let workoutID: String?
    public let ftp: Int
    public let samples: [MuestraTaylor]
    public let intervalsActivityID: String?

    /// Las muestras en el formato de SOMMET (una por segundo grabado).
    public var muestras: [Muestra] {
        samples.enumerated().map { i, s in
            Muestra(
                segundo: i, reloj: s.t, potencia: s.power, cadencia: s.cadence, velocidad: s.speedKmh,
                distancia: s.distance, pulso: s.heartRate.flatMap { $0 > 0 ? $0 : nil })
        }
    }

    public var cabecera: CabeceraSesion {
        CabeceraSesion(id: id, inicio: start, nombre: name, workoutID: workoutID, ftp: ftp)
    }
}

/// El resumen que calculó `taylor-zwift` (para comparar con el de SOMMET).
public struct ResumenTaylor: Decodable, Equatable, Sendable {
    public let id: UUID
    public let tss: Double?
    public let normalizedPower: Double?
    public let averagePower: Double?
}

/// El perfil que tenía `taylor-zwift`.
public struct PerfilTaylor: Codable, Equatable, Sendable {
    public let ftp: Int?
    public let pesoKg: Double?
    public let fcMax: Int?
    /// Id del desarrollo (`DrivetrainPreset.id`).
    public let desarrollo: String?

    public init(ftp: Int?, pesoKg: Double?, fcMax: Int?, desarrollo: String?) {
        self.ftp = ftp
        self.pesoKg = pesoKg
        self.fcMax = fcMax
        self.desarrollo = desarrollo
    }
}

/// La carpeta que deja `make exportar-taylor`: un `.json` por actividad, `indice.json` y `perfil.json`.
public struct ExportacionTaylor: Sendable {
    public enum Error: Swift.Error, Equatable {
        case sinActividades
    }

    public let actividades: [ActividadTaylor]
    public let perfil: PerfilTaylor?
    public let resumenTaylor: [UUID: ResumenTaylor]
    /// Archivos que no se pudieron leer.
    public let fallidos: [String]

    /// Fechas en ISO 8601 (archivos de actividad) o en segundos desde 2001 (índice y versiones antiguas).
    public static let decodificador: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            if let segundos = try? c.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: segundos)
            }
            let texto = try c.decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let fecha = f.date(from: texto) ?? ISO8601DateFormatter().date(from: texto) { return fecha }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Fecha no válida: \(texto)")
        }
        return d
    }()

    public init(carpeta: URL) throws {
        let archivos =
            (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
        let d = Self.decodificador
        var actividades: [ActividadTaylor] = []
        var fallidos: [String] = []
        for url in archivos where url.pathExtension == "json" {
            switch url.lastPathComponent {
            case "indice.json", "perfil.json":
                continue
            default:
                do {
                    actividades.append(try d.decode(ActividadTaylor.self, from: Data(contentsOf: url)))
                } catch {
                    fallidos.append(url.lastPathComponent)
                }
            }
        }
        guard !actividades.isEmpty else { throw Error.sinActividades }
        self.actividades = actividades.sorted { $0.start < $1.start }
        self.fallidos = fallidos.sorted()

        let perfilURL = carpeta.appendingPathComponent("perfil.json")
        perfil = (try? Data(contentsOf: perfilURL)).flatMap { try? d.decode(PerfilTaylor.self, from: $0) }

        struct Indice: Decodable { let summaries: [ResumenTaylor] }
        let indiceURL = carpeta.appendingPathComponent("indice.json")
        let indice = (try? Data(contentsOf: indiceURL)).flatMap { try? d.decode(Indice.self, from: $0) }
        resumenTaylor = Dictionary((indice?.summaries ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
}
