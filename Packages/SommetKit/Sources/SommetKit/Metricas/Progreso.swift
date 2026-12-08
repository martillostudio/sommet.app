import Foundation

/// Lo que hace falta de una sesión guardada para compararla con otra.
public struct DatosSesion: Equatable, Sendable {
    public var id: String
    public var fecha: Date
    public var nombre: String
    public var duracion: Double
    public var tss: Double?
    public var potenciaNormalizada: Double?
    public var fcMedia: Double?
    public var cadenciaMedia: Double?
    /// El entreno que se siguió (`Workout.id`), si se sabe.
    public var entrenoID: String?

    public init(
        id: String, fecha: Date, nombre: String, duracion: Double, tss: Double?, potenciaNormalizada: Double?,
        fcMedia: Double?, cadenciaMedia: Double?, entrenoID: String? = nil
    ) {
        self.entrenoID = entrenoID
        self.id = id
        self.fecha = fecha
        self.nombre = nombre
        self.duracion = duracion
        self.tss = tss
        self.potenciaNormalizada = potenciaNormalizada
        self.fcMedia = fcMedia
        self.cadenciaMedia = cadenciaMedia
    }

    /// Eficiencia: NP entre pulso medio (W/ppm). Sube cuando se gana forma aeróbica.
    public var eficiencia: Double? {
        guard let np = potenciaNormalizada, let fc = fcMedia, fc > 0, np > 0 else { return nil }
        return np / fc
    }
}

/// Una fila de «frente a la anterior».
public struct FilaComparacion: Equatable, Sendable {
    public var etiqueta: String
    public var ahora: String
    public var antes: String
    public var diferencia: String
    /// `true` si es mejor, `false` si es peor, `nil` si no cambia o no es ni mejor ni peor.
    public var mejora: Bool?
}

/// Un cambio de FTP a lo largo del tiempo.
public struct CambioFTP: Equatable, Sendable {
    public var fecha: Date
    public var ftp: Int
    /// Cuánto cambió frente al anterior (`nil` en el primero).
    public var cambio: Int?
}

/// ¿Estoy mejorando? Comparar una sesión con la anterior del mismo entreno y ver cómo cambia el FTP.
public enum Progreso {
    /// Los rodajes libres se llaman todos igual, pero no son el mismo entreno.
    public static let nombreRodajeLibre = "Rodaje libre"

    /// La última sesión anterior a `s` del mismo entreno o ruta. Con id de entreno, las del mismo id
    /// (aunque el entreno se haya renombrado) y las de antes de guardarlo (sin id) con el mismo nombre;
    /// sin id (rutas), las que tampoco lo tienen y se llaman igual, sin mirar mayúsculas ni espacios.
    /// Los rodajes libres no tienen anterior.
    public static func anterior(a s: DatosSesion, entre todas: [DatosSesion]) -> DatosSesion? {
        let clave = Self.clave(s.nombre)
        func mismo(_ o: DatosSesion) -> Bool {
            if let id = s.entrenoID, o.entrenoID == id { return true }
            return o.entrenoID == nil && !clave.isEmpty && Self.clave(o.nombre) == clave
        }
        guard s.entrenoID != nil || (!clave.isEmpty && clave != Self.clave(nombreRodajeLibre)) else { return nil }
        return
            todas
            .filter { $0.id != s.id && $0.fecha < s.fecha && mismo($0) }
            .max { $0.fecha < $1.fecha }
    }

    private static func clave(_ nombre: String) -> String {
        nombre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Filas con lo que cambia de `antes` a `ahora`: solo las que tienen dato en las dos.
    public static func comparar(_ ahora: DatosSesion, con antes: DatosSesion) -> [FilaComparacion] {
        var filas: [FilaComparacion] = []
        func con(_ valor: String, _ unidad: String) -> String {
            unidad.isEmpty ? valor : valor + Formato.espacio + unidad
        }
        func entero(_ etiqueta: String, _ a: Double?, _ b: Double?, unidad: String, mejorSiSube: Bool?) {
            guard let a, let b else { return }
            let diferencia = Int(a.rounded()) - Int(b.rounded())
            filas.append(
                FilaComparacion(
                    etiqueta: etiqueta, ahora: con(Formato.entero(a), unidad), antes: con(Formato.entero(b), unidad),
                    diferencia: con(Formato.conSigno(Double(diferencia)), unidad),
                    mejora: mejora(diferencia: Double(diferencia), mejorSiSube: mejorSiSube)))
        }
        entero("NP", ahora.potenciaNormalizada, antes.potenciaNormalizada, unidad: "W", mejorSiSube: true)
        entero("Pulso medio", ahora.fcMedia, antes.fcMedia, unidad: "ppm", mejorSiSube: false)
        if let a = ahora.eficiencia, let b = antes.eficiencia {
            let diferencia = ((a - b) * 100).rounded() / 100
            let signo = diferencia > 0 ? "+" : ""
            filas.append(
                FilaComparacion(
                    etiqueta: "Eficiencia", ahora: con(Formato.decimal(a, cifras: 2), "W/ppm"),
                    antes: con(Formato.decimal(b, cifras: 2), "W/ppm"),
                    diferencia: con(signo + Formato.decimal(diferencia, cifras: 2), "W/ppm"),
                    mejora: mejora(diferencia: diferencia, mejorSiSube: true)))
        }
        entero("Cadencia", ahora.cadenciaMedia, antes.cadenciaMedia, unidad: "rpm", mejorSiSube: nil)
        entero("TSS", ahora.tss, antes.tss, unidad: "", mejorSiSube: nil)
        let segundos = (ahora.duracion - antes.duracion).rounded()
        filas.append(
            FilaComparacion(
                etiqueta: "Tiempo", ahora: Formato.duracion(ahora.duracion), antes: Formato.duracion(antes.duracion),
                diferencia: (segundos > 0 ? "+" : segundos < 0 ? Formato.menos : "") + Formato.duracion(abs(segundos)),
                mejora: nil))
        return filas
    }

    private static func mejora(diferencia: Double, mejorSiSube: Bool?) -> Bool? {
        guard let mejorSiSube, diferencia != 0 else { return nil }
        return (diferencia > 0) == mejorSiSube
    }

    /// El FTP a lo largo del tiempo: el primero y cada vez que cambia, en orden de fecha.
    public static func evolucionFTP(_ puntos: [(fecha: Date, ftp: Int)]) -> [CambioFTP] {
        var cambios: [CambioFTP] = []
        for p in puntos.sorted(by: { $0.fecha < $1.fecha }) where p.ftp > 0 {
            guard let ultimo = cambios.last else {
                cambios.append(CambioFTP(fecha: p.fecha, ftp: p.ftp, cambio: nil))
                continue
            }
            if p.ftp != ultimo.ftp { cambios.append(CambioFTP(fecha: p.fecha, ftp: p.ftp, cambio: p.ftp - ultimo.ftp)) }
        }
        return cambios
    }
}
