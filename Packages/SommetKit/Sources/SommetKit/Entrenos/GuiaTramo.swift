/// Cómo ir en un tramo: vatios, zona de pulso y cadencia ideal, a partir del perfil.
public struct GuiaTramo: Equatable, Sendable {
    /// Vatios al principio y al final del tramo (iguales salvo en rampas); `nil` en tramos libres.
    public var vatiosInicio: Int?
    public var vatiosFin: Int?
    public var rangoCadencia: ClosedRange<Int>
    /// El centro del rango (o el objetivo del tramo).
    public var cadenciaIdeal: Int
    /// Zona de pulso que corresponde («Z3», «Z1–Z2») y su rango en ppm. `nil` sin FC máxima o en
    /// tramos libres o demasiado cortos para que el pulso llegue (menos de 3').
    public var zonaPulso: String?
    public var rangoPulso: ClosedRange<Int>?

    /// El pulso tarda en subir: no se mira hasta pasados 2' del tramo.
    public static let segundosRetrasoPulso = 120.0
    /// Tramos de menos de 3' no tienen zona de pulso (no da tiempo a que llegue).
    public static let duracionMinimaPulso = 180

    /// Zona de pulso (1…5) que acompaña a una intensidad (fracción de FTP); 1 = «Z1–Z2».
    public static func zona(_ fraccion: Double) -> Int {
        switch fraccion {
        case ..<0.56: 1
        case ..<0.76: 2
        case ..<0.91: 3
        case ..<1.06: 4
        default: 5
        }
    }

    /// `limitesPulso`: límites de Z1/Z2, Z2/Z3, Z3/Z4 y Z4/Z5 en fracción de la FC máxima.
    /// `duracionBloque`: segundos seguidos en la misma zona de pulso (este tramo y sus vecinos);
    /// por defecto, la del tramo.
    public init(
        tramo s: WorkoutSegment, ftp: Int, fcMax: Int?, limitesPulso: [Double], duracionBloque: Int? = nil
    ) {
        rangoCadencia = s.cadenceRange
        cadenciaIdeal = s.cadence ?? (s.cadenceRange.lowerBound + s.cadenceRange.upperBound) / 2
        guard let a = s.startPower, let b = s.endPower else { return }
        let wa = Int((a * Double(ftp)).rounded())
        let wb = Int((b * Double(ftp)).rounded())
        vatiosInicio = wa
        vatiosFin = wb

        guard let fc = fcMax, limitesPulso.count >= 4, (duracionBloque ?? s.durationSeconds) >= Self.duracionMinimaPulso
        else { return }
        let l = limitesPulso.map { Int((Double(fc) * $0).rounded()) }
        // Zona de pulso que suele acompañar a cada zona de potencia.
        switch Self.zona(max(a, b)) {
        case 1: (zonaPulso, rangoPulso) = ("Z1–Z2", 0...l[1])
        case 2: (zonaPulso, rangoPulso) = ("Z2", l[0]...l[1])
        case 3: (zonaPulso, rangoPulso) = ("Z3", l[1]...l[2])
        case 4: (zonaPulso, rangoPulso) = ("Z4", l[2]...l[3])
        default: (zonaPulso, rangoPulso) = ("Z5", l[3]...fc)
        }
    }

    /// «Z3 · 130–148 ppm», «Z1–Z2 · hasta 130 ppm».
    public var textoPulso: String? {
        guard let zona = zonaPulso, let r = rangoPulso else { return nil }
        return r.lowerBound == 0
            ? "\(zona) · hasta \(r.upperBound) ppm" : "\(zona) · \(r.lowerBound)–\(r.upperBound) ppm"
    }

    /// «Ideal 90 · 85–95 rpm».
    public var textoCadencia: String { "Ideal \(cadenciaIdeal) · \(CadenceGuide.text(rangoCadencia))" }

    /// «154 W», «83→130 W» o «libre».
    public var textoVatios: String {
        guard let a = vatiosInicio, let b = vatiosFin else { return "libre" }
        return a == b ? "\(a) W" : "\(a)→\(b) W"
    }
}

extension Workout {
    /// Bloque de tramos seguidos con la misma zona de pulso alrededor del tramo `i`: cuándo empieza
    /// y cuánto dura (el pulso se asienta en el bloque, no en cada tramo corto).
    public func bloquePulso(_ i: Int) -> (inicio: Int, duracion: Int)? {
        guard segments.indices.contains(i), let z = zonaPulso(i) else { return nil }
        var a = i
        var b = i
        while a > 0, zonaPulso(a - 1) == z { a -= 1 }
        while b < segments.count - 1, zonaPulso(b + 1) == z { b += 1 }
        return (segments[a].startSeconds, segments[b].endSeconds - segments[a].startSeconds)
    }

    private func zonaPulso(_ i: Int) -> Int? {
        let s = segments[i]
        guard let a = s.startPower else { return nil }
        return GuiaTramo.zona(max(a, s.endPower ?? a))
    }

    /// Guía de un tramo teniendo en cuenta su bloque de pulso.
    public func guia(_ i: Int, ftp: Int, fcMax: Int?, limitesPulso: [Double]) -> GuiaTramo {
        GuiaTramo(
            tramo: segments[i], ftp: ftp, fcMax: fcMax, limitesPulso: limitesPulso,
            duracionBloque: bloquePulso(i)?.duracion)
    }
}
