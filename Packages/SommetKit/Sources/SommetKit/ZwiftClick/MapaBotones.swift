/// Lo que puede hacer un botón de los mandos mientras se rueda.
public enum AccionMando: String, CaseIterable, Codable, Sendable {
    case marchaMas
    case marchaMenos
    case pausa
    case saltarIntervalo
    case intensidadMas
    case intensidadMenos
    /// Silencia los avisos 10 minutos (o quita el silencio). Sin botón por defecto: se asigna en Ajustes.
    case silenciarAvisos
    /// Cambia de plato (con dos o más). Sin botón por defecto: se asigna en Ajustes.
    case cambiarPlato

    public var nombre: String {
        switch self {
        case .marchaMas: "Marcha más dura"
        case .marchaMenos: "Marcha más blanda"
        case .pausa: "Pausa"
        case .saltarIntervalo: "Saltar intervalo"
        case .intensidadMas: "Intensidad +5 %"
        case .intensidadMenos: "Intensidad −5 %"
        case .silenciarAvisos: "Silenciar avisos 10 min"
        case .cambiarPlato: "Cambiar de plato"
        }
    }
}

/// Qué hace cada botón de los Click. Editable en Ajustes.
public struct MapaBotones: Codable, Hashable, Sendable {
    /// Botón (un solo bit de `ZwiftButton`) → acción.
    private var asignaciones: [UInt32: AccionMando]

    /// Propuesta del manual: + / − marchas, A pausa, B saltar intervalo, Y/Z intensidad ±5 %.
    public static let porDefecto = MapaBotones(asignaciones: [
        ZwiftButton.shiftUpRight.rawValue: .marchaMas,
        // El «−» del Click V2 izquierdo llega como `shiftUpLeft` (visto con hardware en taylor-zwift
        // y el 1-dic en SOMMET); `shiftDownLeft` se deja también por si otro mando lo usa.
        ZwiftButton.shiftUpLeft.rawValue: .marchaMenos,
        ZwiftButton.shiftDownLeft.rawValue: .marchaMenos,
        ZwiftButton.a.rawValue: .pausa,
        ZwiftButton.b.rawValue: .saltarIntervalo,
        ZwiftButton.y.rawValue: .intensidadMas,
        ZwiftButton.z.rawValue: .intensidadMenos,
    ])

    /// Respaldo por si el Click izquierdo se bloquea (F2.4): lo crítico también en el derecho.
    /// Z pasa a bajar marcha (la intensidad −5 % queda solo en el izquierdo si se asigna).
    public static let respaldoDerecho: MapaBotones = {
        var m = porDefecto
        m.asignar(.z, a: .marchaMenos)
        return m
    }()

    private init(asignaciones: [UInt32: AccionMando]) {
        self.asignaciones = asignaciones
    }

    /// Botones que se pueden asignar, en orden fijo.
    public static let botones: [ZwiftButton] = (0..<16).map { ZwiftButton(rawValue: 1 << $0) }

    public func accion(para boton: ZwiftButton) -> AccionMando? {
        asignaciones[boton.rawValue]
    }

    /// Acciones de una pulsación (puede traer varios botones), en el orden de `AccionMando`.
    public func acciones(para pulsacion: ZwiftButton) -> [AccionMando] {
        let todas = Set(Self.botones.filter { pulsacion.contains($0) }.compactMap { accion(para: $0) })
        return AccionMando.allCases.filter { todas.contains($0) }
    }

    public func botones(de accion: AccionMando) -> [ZwiftButton] {
        Self.botones.filter { asignaciones[$0.rawValue] == accion }
    }

    /// Asigna `boton` a `accion` (`nil` lo deja sin uso).
    public mutating func asignar(_ boton: ZwiftButton, a accion: AccionMando?) {
        asignaciones[boton.rawValue] = accion
    }
}
