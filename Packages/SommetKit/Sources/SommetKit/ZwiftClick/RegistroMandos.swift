import Foundation

/// Registro de lo que hacen los mandos: cada pulsación (y si era un eco), conexión, desconexión,
/// batería y reconexión silenciosa, con su hora. Sirve para la prueba larga del Click izquierdo
/// (F2.4) y se exporta como texto.
public struct RegistroMandos: Equatable, Sendable {
    public enum Suceso: Equatable, Sendable {
        case conectado
        case desconectado(error: String?)
        /// `contada` = `false` si era el eco del otro mando.
        case pulsacion(ZwiftButton, contada: Bool)
        case bateria(Int)
        /// Llevaba `silencio` segundos sin noticias y se ha reconectado sin avisar.
        case reconexionSilenciosa(silencio: Double)
        /// Ha vuelto `tras` segundos de empezar una reconexión silenciosa.
        case recuperado(tras: Double)
    }

    public struct Entrada: Equatable, Sendable {
        public let fecha: Date
        public let instante: Double
        public let mando: String
        public let suceso: Suceso
    }

    public struct Resumen: Equatable, Sendable {
        public let mando: String
        public var pulsaciones = 0
        public var ecos = 0
        public var desconexiones = 0
        public var reconexionesSilenciosas = 0
        public var recuperaciones: [Double] = []
        /// Ha mandado algún botón que solo tiene el izquierdo.
        public var esIzquierdo = false

        public var recuperacionMedia: Double? {
            recuperaciones.isEmpty ? nil : recuperaciones.reduce(0, +) / Double(recuperaciones.count)
        }
        public var recuperacionMaxima: Double? { recuperaciones.max() }
    }

    public private(set) var entradas: [Entrada] = []
    public let capacidad: Int

    public init(capacidad: Int = 20_000) {
        self.capacidad = capacidad
    }

    public mutating func apuntar(_ suceso: Suceso, mando: String, fecha: Date, instante: Double) {
        entradas.append(Entrada(fecha: fecha, instante: instante, mando: mando, suceso: suceso))
        if entradas.count > capacidad { entradas.removeFirst(entradas.count - capacidad) }
    }

    public mutating func borrar() {
        entradas = []
    }

    /// Un resumen por mando, en el orden en que aparecen.
    public var resumen: [Resumen] {
        var orden: [String] = []
        var porMando: [String: Resumen] = [:]
        for e in entradas {
            if porMando[e.mando] == nil {
                orden.append(e.mando)
                porMando[e.mando] = Resumen(mando: e.mando)
            }
            switch e.suceso {
            case .pulsacion(let botones, let contada):
                if contada { porMando[e.mando]?.pulsaciones += 1 } else { porMando[e.mando]?.ecos += 1 }
                if botones.isLeftSide { porMando[e.mando]?.esIzquierdo = true }
            case .desconectado:
                porMando[e.mando]?.desconexiones += 1
            case .reconexionSilenciosa:
                porMando[e.mando]?.reconexionesSilenciosas += 1
            case .recuperado(let tras):
                porMando[e.mando]?.recuperaciones.append(tras)
            case .conectado, .bateria:
                break
            }
        }
        return orden.compactMap { porMando[$0] }
    }

    /// Texto para compartir: resumen y una línea por suceso.
    public func texto(zonaHoraria: TimeZone = .current) -> String {
        let hora = DateFormatter()
        hora.locale = Locale(identifier: "en_US_POSIX")
        hora.timeZone = zonaHoraria
        hora.dateFormat = "HH:mm:ss.SSS"
        let dia = DateFormatter()
        dia.locale = Locale(identifier: "es_ES")
        dia.timeZone = zonaHoraria
        dia.dateFormat = "d-MMM-yyyy HH:mm"

        var lineas = ["SOMMET · Registro de los mandos"]
        if let primera = entradas.first, let ultima = entradas.last {
            lineas.append("Del \(dia.string(from: primera.fecha)) al \(dia.string(from: ultima.fecha))")
        }
        lineas.append("")
        for r in resumen {
            var linea =
                "\(r.mando): \(r.pulsaciones) pulsaciones, \(r.ecos) ecos, \(r.desconexiones) desconexiones, \(r.reconexionesSilenciosas) reconexiones silenciosas"
            if let media = r.recuperacionMedia, let maxima = r.recuperacionMaxima {
                linea += "; vuelve en \(Self.segundos(media)) de media (máx. \(Self.segundos(maxima)))"
            }
            if r.esIzquierdo { linea += " · es el izquierdo" }
            lineas.append(linea)
        }
        lineas.append("")
        for e in entradas {
            lineas.append("\(hora.string(from: e.fecha))  \(e.mando)  \(Self.describir(e.suceso))")
        }
        return lineas.joined(separator: "\n")
    }

    static func describir(_ suceso: Suceso) -> String {
        switch suceso {
        case .conectado: "conectado"
        case .desconectado(let error): error.map { "desconectado: \($0)" } ?? "desconectado"
        case .pulsacion(let b, true): "pulsación \(b.names.joined(separator: " + "))"
        case .pulsacion(let b, false): "eco de \(b.names.joined(separator: " + ")) (ignorado)"
        case .bateria(let p): "batería \(p) %"
        case .reconexionSilenciosa(let s): "\(segundos(s)) sin noticias: reconexión silenciosa"
        case .recuperado(let t): "recuperado en \(segundos(t))"
        }
    }

    static func segundos(_ s: Double) -> String {
        "\(Formato.decimal(s, cifras: 1)) s"
    }
}

/// Vigila los mandos que mandan la batería cada pocos segundos (el Click izquierdo): si uno se
/// queda callado más de `silencioMaximo` segundos, puede haberse bloqueado para apps que no son
/// Zwift y conviene reconectarlo. El derecho manda la batería una vez al conectar y luego calla en
/// reposo: no se vigila. Por eso hacen falta **dos** baterías en la misma conexión.
public struct VigilanteMandos: Sendable {
    public var silencioMaximo: Double
    private var ultimaActividad: [UUID: Double] = [:]
    /// Baterías recibidas en la conexión actual de cada mando.
    private var bateriasEnConexion: [UUID: Int] = [:]
    static let bateriasParaVigilar = 2

    public init(silencioMaximo: Double = 20) {
        self.silencioMaximo = silencioMaximo
    }

    public mutating func actividad(_ id: UUID, en instante: Double) {
        ultimaActividad[id] = instante
    }

    public mutating func bateria(_ id: UUID, en instante: Double) {
        bateriasEnConexion[id, default: 0] += 1
        ultimaActividad[id] = instante
    }

    /// Al desconectarse se vuelve a contar desde cero.
    public mutating func desconectado(_ id: UUID) {
        bateriasEnConexion[id] = nil
    }

    public mutating func olvidar(_ id: UUID) {
        ultimaActividad[id] = nil
        bateriasEnConexion[id] = nil
    }

    /// Mandos conectados y vigilados que llevan más de `silencioMaximo` segundos sin noticias.
    public func silenciosos(en instante: Double, conectados: Set<UUID>) -> [(id: UUID, silencio: Double)] {
        let vigilados = Set(bateriasEnConexion.filter { $0.value >= Self.bateriasParaVigilar }.keys)
        return vigilados.intersection(conectados).compactMap { id in
            guard let ultima = ultimaActividad[id], instante - ultima > silencioMaximo else { return nil }
            return (id, instante - ultima)
        }
        .sorted { $0.id.uuidString < $1.id.uuidString }
    }
}
