import Foundation
import SommetKit
import SwiftData

/// Todo lo de la app en un archivo JSON (las muestras y los `.fit` van al lado, en la carpeta de la copia).
public struct CopiaSeguridad: Codable, Equatable, Sendable {
    public static let versionActual = 1

    public struct PerfilC: Codable, Equatable, Sendable {
        var nombre: String
        var pesoKg: Double
        var alturaCm: Double?
        var ftp: Int
        var fcMax: Int?
        var fcReposo: Int?
        var limitesZonasPotencia: [Double]
        var limitesZonasPulso: [Double]
    }

    public struct DesarrolloC: Codable, Equatable, Sendable {
        var predefinido: String?
        var nombre: String
        var platos: [Int]
        var pinones: [Int]
        var circunferenciaRuedaMetros: Double
    }

    public struct BiciC: Codable, Equatable, Sendable {
        var nombre: String
        var activa: Bool
        var creada: Date
        var desarrollo: DesarrolloC?
    }

    public struct EntrenoC: Codable, Equatable, Sendable {
        var nombre: String
        var descripcion: String
        var bloquesJSON: Data?
        var origen: String
        var creado: Date
    }

    public struct SubidaC: Codable, Equatable, Sendable {
        var conector: String
        var estado: String
        var idRemoto: String?
    }

    public struct SesionC: Codable, Equatable, Sendable {
        var fecha: Date
        var nombre: String
        var duracionSegundos: Double
        var distanciaMetros: Double
        var kilojulios: Double
        var potenciaMedia: Double?
        var potenciaNormalizada: Double?
        var factorIntensidad: Double?
        var tss: Double?
        var fcMedia: Double?
        var fcMaxima: Double?
        var cadenciaMedia: Double?
        var ftpUsado: Int?
        var sensaciones: String?
        var esfuerzo: Int?
        var notas: String
        var archivoMuestras: String?
        /// Desde la V2 del esquema; las copias anteriores no lo traen.
        var entrenoID: String?
        var subidas: [SubidaC]
    }

    public struct SalidaC: Codable, Equatable, Sendable {
        var fecha: Date
        var nombre: String
        var duracionSegundos: Double
        var tss: Double?
        var idRemoto: String?
    }

    /// Semana del plan en curso (vive en las preferencias, no en SwiftData).
    public struct Plan: Codable, Equatable, Sendable {
        public var inicio: Date?
        public var movidas: [String: String]

        public init(inicio: Date?, movidas: [String: String]) {
            self.inicio = inicio
            self.movidas = movidas
        }
    }

    var version: Int
    var creada: Date
    var perfil: PerfilC
    var bicis: [BiciC]
    var entrenos: [EntrenoC]
    var sesiones: [SesionC]
    var salidas: [SalidaC]
    var plan: Plan
}

/// Exportar todo a una carpeta y traerlo de vuelta (F5.5). La carpeta lleva `copia.json`, las muestras
/// de cada sesión en `sesiones/` y su `.fit` en `fit/`. Importar suma lo que falta, sin duplicar.
@MainActor
public enum Copias {
    public enum Error: Swift.Error, Equatable {
        case noEsCopia
        case versionNueva(Int)

        public var mensaje: String {
            switch self {
            case .noEsCopia: "Esa carpeta no es una copia de SOMMET: elige la carpeta «SOMMET-copia-…» entera."
            case .versionNueva(let v): "La copia es de una versión más nueva de SOMMET (\(v)). Actualiza la app."
            }
        }
    }

    public struct Resultado: Equatable, Sendable {
        public var sesionesNuevas = 0
        public var sesionesRepetidas = 0
        public var plan: CopiaSeguridad.Plan
    }

    static let json = "copia.json"
    static let carpetaMuestras = "sesiones"
    static let carpetaFIT = "fit"

    /// Crea la copia. `fit` convierte el archivo de muestras de una sesión en su `.fit` (`nil` si no se puede).
    public static func crear(
        context: ModelContext, carpetaSesiones: URL, plan: CopiaSeguridad.Plan, fecha: Date = .now,
        fit: (URL) -> Data?
    ) throws -> FileWrapper {
        let p = try RepositorioPerfil(context: context).perfil()
        let sesiones = try context.fetch(FetchDescriptor<Sesion>(sortBy: [SortDescriptor(\.fecha)]))
        let copia = CopiaSeguridad(
            version: CopiaSeguridad.versionActual, creada: fecha,
            perfil: .init(
                nombre: p.nombre, pesoKg: p.pesoKg, alturaCm: p.alturaCm, ftp: p.ftp, fcMax: p.fcMax,
                fcReposo: p.fcReposo, limitesZonasPotencia: p.limitesZonasPotencia,
                limitesZonasPulso: p.limitesZonasPulso),
            bicis: try context.fetch(FetchDescriptor<Bici>(sortBy: [SortDescriptor(\.creada)])).map { b in
                .init(
                    nombre: b.nombre, activa: b.activa, creada: b.creada,
                    desarrollo: b.desarrollo.map {
                        .init(
                            predefinido: $0.predefinido, nombre: $0.nombre, platos: $0.platos, pinones: $0.pinones,
                            circunferenciaRuedaMetros: $0.circunferenciaRuedaMetros)
                    })
            },
            entrenos: try context.fetch(FetchDescriptor<Entreno>(sortBy: [SortDescriptor(\.creado)])).map {
                .init(
                    nombre: $0.nombre, descripcion: $0.descripcion, bloquesJSON: $0.bloquesJSON, origen: $0.origen,
                    creado: $0.creado)
            },
            sesiones: sesiones.map { s in
                .init(
                    fecha: s.fecha, nombre: s.nombre, duracionSegundos: s.duracionSegundos,
                    distanciaMetros: s.distanciaMetros, kilojulios: s.kilojulios, potenciaMedia: s.potenciaMedia,
                    potenciaNormalizada: s.potenciaNormalizada, factorIntensidad: s.factorIntensidad, tss: s.tss,
                    fcMedia: s.fcMedia, fcMaxima: s.fcMaxima, cadenciaMedia: s.cadenciaMedia, ftpUsado: s.ftpUsado,
                    sensaciones: s.sensacionesTexto, esfuerzo: s.esfuerzoValor, notas: s.notas,
                    archivoMuestras: s.archivoMuestras, entrenoID: s.entrenoID,
                    subidas: (s.subidas ?? []).map {
                        .init(conector: $0.conector, estado: $0.estado, idRemoto: $0.idRemoto)
                    }
                )
            },
            salidas: try RepositorioSalidas(context: context).todas().map {
                .init(
                    fecha: $0.fecha, nombre: $0.nombre, duracionSegundos: $0.duracionSegundos, tss: $0.tss,
                    idRemoto: $0.idRemoto)
            },
            plan: plan)

        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys]
        codificador.dateEncodingStrategy = .iso8601
        var muestras: [String: FileWrapper] = [:]
        var fits: [String: FileWrapper] = [:]
        for s in sesiones {
            guard let archivo = s.archivoMuestras else { continue }
            let url = carpetaSesiones.appendingPathComponent(archivo)
            guard let datos = try? Data(contentsOf: url) else { continue }
            muestras[archivo] = FileWrapper(regularFileWithContents: datos)
            if let f = fit(url) {
                fits[(archivo as NSString).deletingPathExtension + ".fit"] = FileWrapper(regularFileWithContents: f)
            }
        }
        return FileWrapper(directoryWithFileWrappers: [
            json: FileWrapper(regularFileWithContents: try codificador.encode(copia)),
            carpetaMuestras: FileWrapper(directoryWithFileWrappers: muestras),
            carpetaFIT: FileWrapper(directoryWithFileWrappers: fits),
        ])
    }

    /// Trae una copia: el perfil se sustituye; bicis, entrenos, sesiones (con sus muestras y subidas) y
    /// salidas se añaden si no están ya (misma fecha y nombre, o mismo id remoto).
    @discardableResult
    public static func restaurar(desde carpeta: URL, context: ModelContext, carpetaSesiones: URL) throws -> Resultado {
        guard let datos = try? Data(contentsOf: carpeta.appendingPathComponent(json)) else { throw Error.noEsCopia }
        let decodificador = JSONDecoder()
        decodificador.dateDecodingStrategy = .iso8601
        guard let copia = try? decodificador.decode(CopiaSeguridad.self, from: datos) else { throw Error.noEsCopia }
        guard copia.version <= CopiaSeguridad.versionActual else { throw Error.versionNueva(copia.version) }

        let p = try RepositorioPerfil(context: context).perfil()
        p.nombre = copia.perfil.nombre
        p.pesoKg = copia.perfil.pesoKg
        p.alturaCm = copia.perfil.alturaCm
        p.ftp = copia.perfil.ftp
        p.fcMax = copia.perfil.fcMax
        p.fcReposo = copia.perfil.fcReposo
        p.limitesZonasPotencia = copia.perfil.limitesZonasPotencia
        p.limitesZonasPulso = copia.perfil.limitesZonasPulso

        let bicis = try context.fetch(FetchDescriptor<Bici>())
        for b in copia.bicis where !bicis.contains(where: { $0.nombre == b.nombre }) {
            let nueva = Bici(nombre: b.nombre)
            nueva.activa = b.activa && !bicis.contains { $0.activa }
            nueva.creada = b.creada
            if let d = b.desarrollo {
                let des = Desarrollo(nombre: d.nombre, platos: d.platos, pinones: d.pinones)
                des.predefinido = d.predefinido
                des.circunferenciaRuedaMetros = d.circunferenciaRuedaMetros
                nueva.desarrollo = des
            }
            context.insert(nueva)
        }

        let entrenos = try context.fetch(FetchDescriptor<Entreno>())
        for e in copia.entrenos where !entrenos.contains(where: { $0.nombre == e.nombre && $0.creado == e.creado }) {
            let nuevo = Entreno(nombre: e.nombre)
            nuevo.descripcion = e.descripcion
            nuevo.bloquesJSON = e.bloquesJSON
            nuevo.origen = e.origen
            nuevo.creado = e.creado
            context.insert(nuevo)
        }

        var resultado = Resultado(plan: copia.plan)
        let existentes = try context.fetch(FetchDescriptor<Sesion>())
        try FileManager.default.createDirectory(at: carpetaSesiones, withIntermediateDirectories: true)
        for s in copia.sesiones {
            if existentes.contains(where: { abs($0.fecha.timeIntervalSince(s.fecha)) < 1 && $0.nombre == s.nombre }) {
                resultado.sesionesRepetidas += 1
                continue
            }
            let nueva = Sesion(fecha: s.fecha)
            nueva.nombre = s.nombre
            nueva.duracionSegundos = s.duracionSegundos
            nueva.distanciaMetros = s.distanciaMetros
            nueva.kilojulios = s.kilojulios
            nueva.potenciaMedia = s.potenciaMedia
            nueva.potenciaNormalizada = s.potenciaNormalizada
            nueva.factorIntensidad = s.factorIntensidad
            nueva.tss = s.tss
            nueva.fcMedia = s.fcMedia
            nueva.fcMaxima = s.fcMaxima
            nueva.cadenciaMedia = s.cadenciaMedia
            nueva.ftpUsado = s.ftpUsado
            nueva.sensacionesTexto = s.sensaciones
            nueva.esfuerzoValor = s.esfuerzo
            nueva.notas = s.notas
            nueva.archivoMuestras = s.archivoMuestras
            nueva.entrenoID = s.entrenoID
            context.insert(nueva)
            for sub in s.subidas {
                let subida = SubidaSesion(conector: sub.conector, estado: sub.estado)
                subida.idRemoto = sub.idRemoto
                subida.sesion = nueva
                context.insert(subida)
            }
            if let archivo = s.archivoMuestras {
                let origen = carpeta.appendingPathComponent(carpetaMuestras).appendingPathComponent(archivo)
                let destino = carpetaSesiones.appendingPathComponent(archivo)
                if !FileManager.default.fileExists(atPath: destino.path) {
                    try? FileManager.default.copyItem(at: origen, to: destino)
                }
            }
            resultado.sesionesNuevas += 1
        }

        let salidas = try RepositorioSalidas(context: context).todas()
        for s in copia.salidas
        where !salidas.contains(where: {
            ($0.idRemoto != nil && $0.idRemoto == s.idRemoto) || ($0.fecha == s.fecha && $0.nombre == s.nombre)
        }) {
            let nueva = SalidaExterior(fecha: s.fecha)
            nueva.nombre = s.nombre
            nueva.duracionSegundos = s.duracionSegundos
            nueva.tss = s.tss
            nueva.idRemoto = s.idRemoto
            context.insert(nueva)
        }
        try context.save()
        return resultado
    }
}
