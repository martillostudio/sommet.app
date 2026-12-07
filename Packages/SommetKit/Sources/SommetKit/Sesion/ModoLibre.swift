/// Cómo se rueda sin entreno (F3.7).
public enum ModoLibre: Equatable, Codable, Sendable {
    /// SIM por esta pendiente (en %), con marchas virtuales.
    case pendiente(Double)
    /// ERG a estos vatios.
    case vatios(Int)
    /// Con marchas en llano, avisando si la media de 10 s sale de esta zona de potencia (1…7).
    case zonaPotencia(Int)
    /// Con marchas en llano, avisando si el pulso sale de esta zona (1…5).
    case zonaPulso(Int)

    public static let porDefecto = ModoLibre.pendiente(0)

    public static let pendientes: ClosedRange<Double> = -10...20
    public static let vatiosPosibles: ClosedRange<Int> = 50...1000
    public static let zonasPotencia: ClosedRange<Int> = 1...7
    public static let zonasPulso: ClosedRange<Int> = 1...5

    public enum Tipo: String, CaseIterable, Sendable {
        case pendiente, vatios, zonaPotencia, zonaPulso

        public var nombre: String {
            switch self {
            case .pendiente: "Pendiente"
            case .vatios: "Vatios"
            case .zonaPotencia: "Zona de potencia"
            case .zonaPulso: "Zona de pulso"
            }
        }

        public var explicacion: String {
            switch self {
            case .pendiente: "El rodillo simula una cuesta fija; cambias de marcha con + y −, y la cuesta con Y y Z."
            case .vatios: "El rodillo mantiene los vatios aunque cambies de cadencia. + y − cambian 10 W; Y y Z, 5 W."
            case .zonaPotencia:
                "Ruedas con marchas y te avisa si la media de 10 s sale de la zona. Y y Z cambian la cuesta."
            case .zonaPulso: "Ruedas con marchas y te avisa si el pulso sale de la zona. Y y Z cambian la cuesta."
            }
        }
    }

    public var tipo: Tipo {
        switch self {
        case .pendiente: .pendiente
        case .vatios: .vatios
        case .zonaPotencia: .zonaPotencia
        case .zonaPulso: .zonaPulso
        }
    }

    /// El mismo modo si ya es de ese tipo; si no, uno nuevo con un valor de partida (vatios: 65 % del FTP).
    public func con(tipo nuevo: Tipo, ftp: Int) -> ModoLibre {
        guard nuevo != tipo else { return self }
        switch nuevo {
        case .pendiente: return .pendiente(0)
        case .vatios:
            let w = Int((Double(ftp) * 0.65 / 5).rounded()) * 5
            return .vatios(min(max(w, Self.vatiosPosibles.lowerBound), Self.vatiosPosibles.upperBound))
        case .zonaPotencia: return .zonaPotencia(2)
        case .zonaPulso: return .zonaPulso(2)
        }
    }

    /// Un paso más: +0,5 %, +`vatios` W o la zona siguiente.
    public func subir(_ vatios: Int = 5) -> ModoLibre { mover(1, vatios: vatios) }

    /// Un paso menos.
    public func bajar(_ vatios: Int = 5) -> ModoLibre { mover(-1, vatios: vatios) }

    private func mover(_ signo: Int, vatios paso: Int) -> ModoLibre {
        switch self {
        case .pendiente(let p):
            return .pendiente(Self.pendientes.limitar(p + 0.5 * Double(signo)))
        case .vatios(let w):
            return .vatios(Self.vatiosPosibles.limitar(w + paso * signo))
        case .zonaPotencia(let z):
            return .zonaPotencia(Self.zonasPotencia.limitar(z + signo))
        case .zonaPulso(let z):
            return .zonaPulso(Self.zonasPulso.limitar(z + signo))
        }
    }
}

extension ClosedRange where Bound: Comparable {
    func limitar(_ valor: Bound) -> Bound { Swift.min(Swift.max(valor, lowerBound), upperBound) }
}

extension TablaZonas {
    /// Vatios de una zona de potencia (1…7), como en la tabla de Ajustes.
    public static func rangoPotencia(zona: Int, ftp: Int, limites: [Double]) -> ClosedRange<Int> {
        rango(zona: zona, base: ftp, limites: limites, tope: max(ftp * 10, 2000))
    }

    /// Pulso de una zona (1…5), como en la tabla de Ajustes. Sin FC máxima, `nil`.
    public static func rangoPulso(zona: Int, fcMax: Int?, limites: [Double]) -> ClosedRange<Int>? {
        guard let fcMax, fcMax > 0 else { return nil }
        return rango(zona: zona, base: fcMax, limites: limites, tope: fcMax)
    }

    private static func rango(zona: Int, base: Int, limites: [Double], tope: Int) -> ClosedRange<Int> {
        let cortes = limites.map { Int((Double(base) * $0).rounded()) }
        let i = min(max(zona - 1, 0), cortes.count)
        let desde = i == 0 ? 0 : cortes[i - 1]
        let hasta = i == cortes.count ? tope : cortes[i] - 1
        return desde...max(hasta, desde)
    }
}
