import Foundation
import SommetKit
import SwiftData

/// El perfil del ciclista (solo hay uno).
@MainActor
public struct RepositorioPerfil {
    let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// El perfil; si no hay, lo crea con los valores por defecto.
    public func perfil() throws -> Perfil {
        var descriptor = FetchDescriptor<Perfil>(sortBy: [SortDescriptor(\.actualizado)])
        descriptor.fetchLimit = 1
        if let existente = try context.fetch(descriptor).first { return existente }
        let nuevo = Perfil()
        context.insert(nuevo)
        try context.save()
        return nuevo
    }

    public func guardar() throws {
        try perfil().actualizado = .now
        try context.save()
    }
}

@MainActor
public struct RepositorioBicis {
    let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func todas() throws -> [Bici] {
        try context.fetch(FetchDescriptor<Bici>(sortBy: [SortDescriptor(\.creada)]))
    }

    public func activa() throws -> Bici? {
        try todas().first(where: \.activa)
    }

    @discardableResult
    public func crear(nombre: String, desarrollo preset: DrivetrainPreset) throws -> Bici {
        let bici = Bici(nombre: nombre)
        context.insert(bici)
        bici.desarrollo = Desarrollo(preset)
        if try activa() == nil { bici.activa = true }
        try context.save()
        return bici
    }

    /// Cambia el desarrollo de `bici` por uno predefinido.
    public func cambiarDesarrollo(_ bici: Bici, a preset: DrivetrainPreset) throws {
        if let viejo = bici.desarrollo {
            bici.desarrollo = nil
            context.delete(viejo)
        }
        bici.desarrollo = Desarrollo(preset)
        try context.save()
    }

    /// Deja `bici` como la única activa.
    public func activar(_ bici: Bici) throws {
        for otra in try todas() { otra.activa = otra === bici }
        try context.save()
    }

    public func borrar(_ bici: Bici) throws {
        context.delete(bici)
        try context.save()
    }
}

@MainActor
public struct RepositorioSesiones {
    let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func guardar(sesion: Sesion) throws {
        if sesion.modelContext == nil { context.insert(sesion) }
        try context.save()
    }

    /// Guarda una sesión recién terminada con todo: métricas, cómo venías, esfuerzo, notas y archivo.
    @discardableResult
    public func guardarTerminada(
        nombre: String, inicio: Date, resumen: ResumenSesion, ftp: Int, archivo: String, comoVenias: ComoVienes?,
        esfuerzo: Int?, notas: String, entrenoID: String? = nil
    ) throws -> Sesion {
        let sesion = Sesion(fecha: inicio)
        sesion.nombre = nombre
        sesion.entrenoID = entrenoID
        sesion.aplicar(resumen, ftp: ftp)
        sesion.archivoMuestras = archivo
        sesion.sensaciones = comoVenias?.sensacion
        sesion.esfuerzo = esfuerzo
        sesion.notas = notas.trimmingCharacters(in: .whitespacesAndNewlines)
        try guardar(sesion: sesion)
        return sesion
    }

    /// Pone `entrenoID` a las sesiones que no lo tienen (las guardadas antes de la V2 del esquema): el id que
    /// grabó su archivo de muestras o, si no, el del entreno de la biblioteca con ese nombre. Las que no tienen
    /// entreno (rutas, rodaje libre) se quedan sin él y se vuelven a mirar la próxima vez (es barato: solo
    /// lee la primera línea del archivo). Devuelve cuántas completó.
    @discardableResult
    public func completarEntrenoID(carpetaSesiones: URL) throws -> Int {
        let sin = try context.fetch(FetchDescriptor<Sesion>(predicate: #Predicate { $0.entrenoID == nil }))
        var completadas = 0
        for s in sin {
            let grabado = s.archivoMuestras.flatMap {
                try? GrabadorSesion.cabecera(carpetaSesiones.appendingPathComponent($0)).workoutID
            }
            if let id = Workout.idDeSesion(grabado: grabado, nombre: s.nombre) {
                s.entrenoID = id
                completadas += 1
            }
        }
        if completadas > 0 { try context.save() }
        return completadas
    }

    /// Las `n` más recientes, de la más nueva a la más antigua.
    public func ultimas(_ n: Int) throws -> [Sesion] {
        var descriptor = FetchDescriptor<Sesion>(sortBy: [SortDescriptor(\.fecha, order: .reverse)])
        descriptor.fetchLimit = n
        return try context.fetch(descriptor)
    }

    /// Entre dos fechas (ambas incluidas), de la más antigua a la más nueva.
    public func entre(_ desde: Date, y hasta: Date) throws -> [Sesion] {
        let descriptor = FetchDescriptor<Sesion>(
            predicate: #Predicate { $0.fecha >= desde && $0.fecha <= hasta },
            sortBy: [SortDescriptor(\.fecha)])
        return try context.fetch(descriptor)
    }

    public func borrar(_ sesion: Sesion) throws {
        context.delete(sesion)
        try context.save()
    }

    /// Apunta cómo va la subida de `sesion` a `conector`.
    public func marcarSubida(
        _ sesion: Sesion, conector: Conector, estado: EstadoSubida, idRemoto: String? = nil, error: String? = nil,
        fecha: Date = .now
    ) throws {
        let subida: SubidaSesion
        if let existente = (sesion.subidas ?? []).first(where: { $0.conector == conector.rawValue }) {
            subida = existente
        } else {
            subida = SubidaSesion(conector: conector.rawValue, estado: estado.rawValue)
            context.insert(subida)
            subida.sesion = sesion
        }
        subida.estado = estado.rawValue
        subida.actualizado = fecha
        if estado == .subiendo { subida.intentos += 1 }
        if let idRemoto { subida.idRemoto = idRemoto }
        subida.ultimoError = error
        try context.save()
    }

    /// Sesiones que quedan por subir a `conector` (pendientes, con error que se reintenta o que se
    /// quedaron «subiendo» porque la app se cerró), de la más antigua a la más nueva.
    public func pendientesDeSubir(a conector: Conector) throws -> [Sesion] {
        let nombre = conector.rawValue
        let pendiente = EstadoSubida.pendiente.rawValue
        let fallida = EstadoSubida.error.rawValue
        let subiendo = EstadoSubida.subiendo.rawValue
        let descriptor = FetchDescriptor<SubidaSesion>(
            predicate: #Predicate {
                $0.conector == nombre && ($0.estado == pendiente || $0.estado == fallida || $0.estado == subiendo)
            })
        return try context.fetch(descriptor).compactMap(\.sesion).sorted { $0.fecha < $1.fecha }
    }
}

@MainActor
public struct RepositorioEntrenos {
    let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public func todos() throws -> [Entreno] {
        try context.fetch(FetchDescriptor<Entreno>(sortBy: [SortDescriptor(\.nombre)]))
    }

    public func guardar(_ entreno: Entreno) throws {
        if entreno.modelContext == nil { context.insert(entreno) }
        try context.save()
    }

    public func borrar(_ entreno: Entreno) throws {
        context.delete(entreno)
        try context.save()
    }

    /// Importa un archivo `.zwo` (Zwift, MyWhoosh, TrainerRoad, intervals.icu…) y lo guarda.
    @discardableResult
    public func importarZwo(_ datos: Data, nombreArchivo: String) throws -> Entreno {
        let nombre = (nombreArchivo as NSString).deletingPathExtension
        let leido = try ZwoParser.parse(datos, id: nombre, fallbackName: nombre)
        let entreno = Entreno(nombre: leido.name, descripcion: leido.summary, pasos: leido.steps, origen: "zwo")
        try guardar(entreno)
        return entreno
    }
}

/// Dispositivos recordados del gestor de dispositivos (`DeviceHub`), guardados en SwiftData.
@MainActor
public final class SwiftDataDeviceMemory: DeviceMemory {
    private let context: ModelContext
    private let log = Registro.logger(.datos)

    public init(context: ModelContext) {
        self.context = context
    }

    public func load() -> [RememberedDevice] {
        do {
            let guardados = try context.fetch(FetchDescriptor<DispositivoRecordado>(sortBy: [SortDescriptor(\.orden)]))
            return guardados.compactMap { d in
                guard let id = UUID(uuidString: d.identificador), let kind = DeviceKind(rawValue: d.tipo) else {
                    return nil
                }
                return RememberedDevice(id: id, name: d.nombre, kind: kind)
            }
        } catch {
            log.error("No se pudieron leer los dispositivos recordados: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    public func save(_ devices: [RememberedDevice]) {
        do {
            let guardados = try context.fetch(FetchDescriptor<DispositivoRecordado>())
            var porId = Dictionary(guardados.map { ($0.identificador, $0) }, uniquingKeysWith: { a, _ in a })
            for (orden, device) in devices.enumerated() {
                let clave = device.id.uuidString
                if let existente = porId.removeValue(forKey: clave) {
                    existente.nombre = device.name
                    existente.tipo = device.kind.rawValue
                    existente.orden = orden
                } else {
                    context.insert(
                        DispositivoRecordado(
                            identificador: clave, nombre: device.name, tipo: device.kind.rawValue, orden: orden))
                }
            }
            for sobrante in porId.values { context.delete(sobrante) }
            try context.save()
        } catch {
            log.error(
                "No se pudieron guardar los dispositivos recordados: \(String(describing: error), privacy: .public)")
        }
    }
}

/// Salidas de fuera de la app (traídas de intervals.icu) y la carga de todo junto, para la forma.
@MainActor
public struct RepositorioSalidas {
    let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// De la más antigua a la más nueva.
    public func todas() throws -> [SalidaExterior] {
        try context.fetch(FetchDescriptor<SalidaExterior>(sortBy: [SortDescriptor(\.fecha)]))
    }

    /// Deja en la app las salidas de fuera de `desde`–`hasta` tal como están en intervals.icu: añade las
    /// nuevas, actualiza las que cambian y quita las que ya no están. Fuera quedan las subidas por SOMMET
    /// y las que coinciden con una sesión de la app (`ActividadExterna.exteriores`).
    public func sincronizar(_ actividades: [ActividadExterna], desde: Date, hasta: Date) throws {
        let margen = ActividadExterna.margenMismaSesion
        let sesiones = try RepositorioSesiones(context: context)
            .entre(desde.addingTimeInterval(-margen), y: hasta.addingTimeInterval(margen)).map(\.fecha)
        let exteriores = ActividadExterna.exteriores(actividades, iniciosSesiones: sesiones)
        let existentes = try context.fetch(
            FetchDescriptor<SalidaExterior>(predicate: #Predicate { $0.fecha >= desde && $0.fecha <= hasta }))
        var porId: [String: SalidaExterior] = [:]
        for s in existentes {
            if let id = s.idRemoto, porId[id] == nil { porId[id] = s } else { context.delete(s) }
        }
        for a in exteriores {
            let salida = porId.removeValue(forKey: a.id) ?? SalidaExterior(fecha: a.inicio)
            if salida.modelContext == nil { context.insert(salida) }
            salida.idRemoto = a.id
            salida.fecha = a.inicio
            salida.nombre = a.nombre
            salida.duracionSegundos = a.segundos
            salida.tss = a.carga
        }
        for sobra in porId.values { context.delete(sobra) }
        try context.save()
    }

    /// Carga de las sesiones de la app y de las salidas de fuera desde `desde`, en orden.
    public func cargas(desde: Date) throws -> [Carga] {
        let sesiones = try context.fetch(FetchDescriptor<Sesion>(predicate: #Predicate { $0.fecha >= desde }))
        let salidas = try context.fetch(FetchDescriptor<SalidaExterior>(predicate: #Predicate { $0.fecha >= desde }))
        let todas =
            sesiones.compactMap { s in s.tss.map { Carga(fecha: s.fecha, tss: $0) } }
            + salidas.compactMap { s in s.tss.map { Carga(fecha: s.fecha, tss: $0) } }
        return todas.sorted { $0.fecha < $1.fecha }
    }
}
