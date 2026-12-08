import Foundation

/// Datos de una sesión que van al principio de su archivo.
public struct CabeceraSesion: Codable, Equatable, Sendable {
    public var version = 1
    public var id: UUID
    public var inicio: Date
    public var nombre: String
    public var workoutID: String?
    /// FTP con el que se hizo (para IF y TSS).
    public var ftp: Int

    public init(id: UUID, inicio: Date, nombre: String, workoutID: String?, ftp: Int) {
        self.id = id
        self.inicio = inicio
        self.nombre = nombre
        self.workoutID = workoutID
        self.ftp = ftp
    }
}

/// Una sesión leída de su archivo.
public struct SesionGrabada: Equatable, Sendable {
    public let url: URL
    public let cabecera: CabeceraSesion
    public let muestras: [Muestra]
    /// Tiene la marca de fin. Si no, la app se cerró a mitad y se puede recuperar.
    public let terminada: Bool
}

/// Graba las muestras de una sesión en su propio archivo, poco a poco, para que sobreviva a un
/// cierre inesperado. Formato: una línea JSON por registro (cabecera, muestras y, al terminar,
/// la marca de fin). SwiftData solo guardará el resumen y la ruta de este archivo (F3.8).
public final class GrabadorSesion {
    public static let extensionArchivo = "sesion"

    public let url: URL
    public let cabecera: CabeceraSesion
    private let intervaloVolcado: Double
    private var pendientes: [Muestra] = []
    private var ultimoVolcado = -Double.infinity
    private var handle: FileHandle?
    private let codificador = JSONEncoder()

    private struct Fin: Codable {
        let fin: Date
    }

    /// Crea el archivo de una sesión nueva en `carpeta`.
    public init(carpeta: URL, cabecera: CabeceraSesion, intervaloVolcado: Double = 5) throws {
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        url = carpeta.appendingPathComponent("\(cabecera.id.uuidString).\(Self.extensionArchivo)")
        self.cabecera = cabecera
        self.intervaloVolcado = intervaloVolcado
        var datos = try codificador.encode(cabecera)
        datos.append(0x0A)
        try datos.write(to: url, options: .atomic)
        handle = try FileHandle(forWritingTo: url)
        try handle?.seekToEnd()
    }

    /// Sigue grabando en el archivo de una sesión recuperada.
    public init(continuando url: URL, intervaloVolcado: Double = 5) throws {
        let leida = try Self.leer(url)
        self.url = url
        cabecera = leida.cabecera
        self.intervaloVolcado = intervaloVolcado
        handle = try FileHandle(forWritingTo: url)
        try handle?.seekToEnd()
        try asegurarFinDeLinea()
    }

    deinit {
        try? handle?.close()
    }

    /// Añade muestras; las vuelca a disco la primera vez y luego cada `intervaloVolcado` segundos.
    public func anadir(_ muestras: [Muestra], en t: Double) throws {
        pendientes += muestras
        if t - ultimoVolcado >= intervaloVolcado {
            try volcar()
            ultimoVolcado = t
        }
    }

    /// Escribe ya lo que haya en memoria.
    public func volcar() throws {
        guard !pendientes.isEmpty, let handle else { return }
        var datos = Data()
        for m in pendientes {
            datos.append(try codificador.encode(m))
            datos.append(0x0A)
        }
        try handle.write(contentsOf: datos)
        pendientes = []
    }

    /// Escribe todo, añade la marca de fin y cierra el archivo.
    public func terminar(en fecha: Date) throws {
        try volcar()
        var datos = try codificador.encode(Fin(fin: fecha))
        datos.append(0x0A)
        try handle?.write(contentsOf: datos)
        try handle?.close()
        handle = nil
    }

    /// Cierra y borra el archivo.
    public func descartar() throws {
        pendientes = []
        try handle?.close()
        handle = nil
        try FileManager.default.removeItem(at: url)
    }

    /// Si el archivo quedó con una línea a medias (cierre inesperado), empieza en una nueva.
    private func asegurarFinDeLinea() throws {
        let datos = try Data(contentsOf: url)
        if let ultimo = datos.last, ultimo != 0x0A {
            try handle?.write(contentsOf: Data([0x0A]))
        }
    }

    // MARK: Leer

    /// Solo la cabecera (la primera línea), sin leer las muestras.
    public static func cabecera(_ url: URL) throws -> CabeceraSesion {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var datos = Data()
        while let trozo = try handle.read(upToCount: 4096), !trozo.isEmpty {
            if let fin = trozo.firstIndex(of: 0x0A) {
                datos.append(trozo[trozo.startIndex..<fin])
                break
            }
            datos.append(trozo)
        }
        return try JSONDecoder().decode(CabeceraSesion.self, from: datos)
    }

    /// Lee una sesión. Las líneas que no se entienden (p. ej. una cortada al final) se ignoran.
    public static func leer(_ url: URL) throws -> SesionGrabada {
        let texto = try Data(contentsOf: url)
        let lineas = texto.split(separator: 0x0A, omittingEmptySubsequences: true)
        let decodificador = JSONDecoder()
        guard let primera = lineas.first else { throw CocoaError(.fileReadCorruptFile) }
        let cabecera = try decodificador.decode(CabeceraSesion.self, from: Data(primera))
        var muestras: [Muestra] = []
        var terminada = false
        for linea in lineas.dropFirst() {
            let datos = Data(linea)
            if let m = try? decodificador.decode(Muestra.self, from: datos) {
                muestras.append(m)
            } else if (try? decodificador.decode(Fin.self, from: datos)) != nil {
                terminada = true
            }
        }
        return SesionGrabada(url: url, cabecera: cabecera, muestras: muestras, terminada: terminada)
    }

    /// Sesiones de `carpeta` que se quedaron a medias (sin marca de fin), de la más reciente a la más antigua.
    public static func aMedias(en carpeta: URL) throws -> [SesionGrabada] {
        let archivos =
            (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? []
        return
            archivos
            .filter { $0.pathExtension == extensionArchivo }
            .compactMap { try? leer($0) }
            .filter { !$0.terminada }
            .sorted { $0.cabecera.inicio > $1.cabecera.inicio }
    }
}
