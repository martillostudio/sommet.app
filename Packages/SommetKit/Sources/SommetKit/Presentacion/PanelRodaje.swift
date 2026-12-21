/// Lo que se ve en grande al rodar: vatios, pulso y cadencia, cada uno con lo que llevas, lo ideal
/// del tramo y si vas por encima o por debajo. Los límites son los mismos que usan los avisos.
public enum PanelRodaje {
    public struct Lectura: Equatable, Sendable {
        public enum Estado: Equatable, Sendable {
            case enZona, alto, bajo
            /// No hay dato (sin banda, sin pedalear).
            case sinDato
            /// No hay ideal con qué comparar (rodaje libre, tramo libre, sin FC máxima).
            case sinIdeal

            public var texto: String? {
                switch self {
                case .enZona: "En zona"
                case .alto: "Por encima"
                case .bajo: "Por debajo"
                case .sinDato, .sinIdeal: nil
                }
            }
        }

        /// Lo que llevas, sin unidad («150»).
        public var valor: String
        public var unidad: String
        /// Junto al valor: la zona de pulso en la que vas («Z3»).
        public var detalle: String?
        /// Lo que pide el tramo («154 W», «Z2 · 111–130 ppm», «90 rpm · 85–95»).
        public var ideal: String?
        public var estado: Estado
    }

    /// Vatios frente al objetivo del ERG: en zona entre el 90 y el 110 % (como los avisos).
    public static func potencia(_ vatios: Int?, objetivo: Int?) -> Lectura {
        let medida = Formato.potencia(vatios)
        var l = Lectura(
            valor: medida.valor, unidad: medida.unidad, ideal: objetivo.map { "\($0) W" }, estado: .sinIdeal)
        guard let o = objetivo, o > 0 else { return l }
        guard let w = vatios else {
            l.estado = .sinDato
            return l
        }
        let ajustes = MotorAvisos.Ajustes()
        l.estado =
            Double(w) < Double(o) * ajustes.fraccionBaja
            ? .bajo : Double(w) > Double(o) * ajustes.fraccionAlta ? .alto : .enZona
        return l
    }

    /// Pulso con la zona en la que vas y la que toca en el tramo.
    /// `limites`: límites inferiores de Z2…Z5 en fracción de la FC máxima (perfil).
    public static func pulso(_ ppm: Int?, fcMax: Int?, limites: [Double], guia: GuiaTramo?) -> Lectura {
        let medida = Formato.pulso(ppm)
        var l = Lectura(valor: medida.valor, unidad: medida.unidad, estado: .sinIdeal)
        if let ppm, ppm > 0, let fc = fcMax, fc > 0 {
            l.detalle = "Z\(zonaPulso(ppm, fcMax: fc, limites: limites))"
        }
        guard let g = guia, let zona = g.zonaPulso, let r = g.rangoPulso else { return l }
        l.ideal =
            r.lowerBound == 0 ? "\(zona) · hasta \(r.upperBound) ppm" : "\(zona) · \(r.lowerBound)–\(r.upperBound) ppm"
        guard let ppm, ppm > 0 else {
            l.estado = .sinDato
            return l
        }
        l.estado = ppm > r.upperBound ? .alto : ppm < r.lowerBound ? .bajo : .enZona
        return l
    }

    /// Cadencia frente a la ideal del tramo y su rango.
    public static func cadencia(_ rpm: Double?, guia: GuiaTramo?) -> Lectura {
        let medida = Formato.cadencia(rpm)
        var l = Lectura(valor: medida.valor, unidad: medida.unidad, estado: .sinIdeal)
        guard let g = guia else { return l }
        let r = g.rangoCadencia
        l.ideal = "\(g.cadenciaIdeal) rpm · \(r.lowerBound)–\(r.upperBound)"
        guard let rpm, rpm > 0 else {
            l.estado = .sinDato
            return l
        }
        let c = Int(rpm.rounded())
        l.estado = c > r.upperBound ? .alto : c < r.lowerBound ? .bajo : .enZona
        return l
    }

    /// Zona de pulso (1…5) de unas pulsaciones, con los mismos límites que el resumen.
    public static func zonaPulso(_ ppm: Int, fcMax: Int, limites: [Double]) -> Int {
        let fraccion = Double(ppm) / Double(fcMax)
        return (limites.lastIndex { fraccion >= $0 } ?? -1) + 2
    }

    /// Barra fina: tras lo que llevas, lo que pide el tramo en una sola cifra, sin rangos
    /// («185 / 154 W», «88 / 90 rpm», «142 ppm · Z2»). Sin ideal, solo la unidad.
    public struct Barra: Equatable, Sendable {
        public var potencia: String
        public var cadencia: String
        public var pulso: String

        public init(objetivo: Int?, guia: GuiaTramo?) {
            potencia = objetivo.map { "/ \($0) W" } ?? "W"
            cadencia = guia.map { "/ \($0.cadenciaIdeal) rpm" } ?? "rpm"
            pulso = guia?.zonaPulso.map { "ppm · \($0)" } ?? "ppm"
        }
    }
}
