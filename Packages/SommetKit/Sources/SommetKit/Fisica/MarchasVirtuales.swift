/// Las marchas de la bici, simuladas: en el rodillo la cadena no se mueve y los mandos cambian esto.
public struct MarchasVirtuales: Equatable, Sendable {
    /// De mayor a menor.
    public let platos: [Int]
    /// De menor a mayor.
    public let pinones: [Int]
    /// Circunferencia de la rueda en metros.
    public let circunferencia: Double
    /// Índice en `platos` (0 = el grande).
    public private(set) var plato: Int
    /// Índice en `pinones` (0 = el pequeño, la marcha más dura).
    public private(set) var pinon: Int

    /// Relación con la que se empieza: la de rodar en llano (50×19, 40×16).
    public static let relacionInicial = 2.6

    public init(
        platos: [Int], pinones: [Int], circunferencia: Double = DrivetrainPreset.roadWheelCircumference
    ) {
        let validosPlatos = platos.filter { $0 > 0 }.sorted(by: >)
        let validosPinones = pinones.filter { $0 > 0 }.sorted()
        let p = validosPlatos.isEmpty ? DrivetrainPreset.default.chainrings : validosPlatos
        let c = validosPinones.isEmpty ? DrivetrainPreset.default.cogs : validosPinones
        let grande = Double(p[0])
        self.platos = p
        self.pinones = c
        self.circunferencia = circunferencia > 0 ? circunferencia : DrivetrainPreset.roadWheelCircumference
        plato = 0
        pinon =
            c.indices.min { a, b in
                abs(grande / Double(c[a]) - Self.relacionInicial) < abs(grande / Double(c[b]) - Self.relacionInicial)
            } ?? 0
    }

    public init(_ desarrollo: DrivetrainPreset, circunferencia: Double = DrivetrainPreset.roadWheelCircumference) {
        self.init(platos: desarrollo.chainrings, pinones: desarrollo.cogs, circunferencia: circunferencia)
    }

    public var platoActual: Int { platos[plato] }
    public var pinonActual: Int { pinones[pinon] }

    /// Plato entre piñón.
    public var relacion: Double { Double(platoActual) / Double(pinonActual) }

    /// «50×17».
    public var descripcion: String { "\(platoActual)×\(pinonActual)" }

    /// Número de marchas (platos × piñones).
    public var total: Int { platos.count * pinones.count }

    /// 1 = la más blanda (plato pequeño, piñón grande); `total` = la más dura.
    public var numero: Int {
        (platos.count - 1 - plato) * pinones.count + (pinones.count - pinon)
    }

    /// Un piñón más pequeño. `false` si ya está en el último.
    @discardableResult
    public mutating func masDura() -> Bool {
        guard pinon > 0 else { return false }
        pinon -= 1
        return true
    }

    /// Un piñón más grande. `false` si ya está en el último.
    @discardableResult
    public mutating func masBlanda() -> Bool {
        guard pinon < pinones.count - 1 else { return false }
        pinon += 1
        return true
    }

    /// Pasa al plato siguiente (del grande al pequeño y vuelta) con el mismo piñón, como en la bici.
    /// `false` con un solo plato.
    @discardableResult
    public mutating func cambiarPlato() -> Bool {
        guard platos.count > 1 else { return false }
        plato = (plato + 1) % platos.count
        return true
    }

    /// Velocidad de la rueda en m/s a una cadencia (rpm) con la marcha de ahora.
    public func velocidad(cadencia: Double) -> Double {
        cadencia / 60 * relacion * circunferencia
    }
}
