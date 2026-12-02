/// Decide qué potencia pedir al rodillo en modo ERG en cada momento de un entreno.
///
/// - Objetivo = fracción del FTP del tramo × FTP × intensidad (±5 % con los mandos, entre 50 y 130 %).
/// - Al cambiar de bloque, sube o baja en `segundosRampa` para no dar un tirón.
/// - Si la cadencia cae por debajo de `cadenciaMinima` unos segundos (riesgo de «espiral de la
///   muerte»: a menos rpm, el rodillo frena más), baja el objetivo hasta recuperar cadencia.
/// - En los tramos libres y al acabar no hay objetivo: el rodillo va en SIM llano.
public struct ControladorERG: Sendable {
    public let workout: Workout
    public let ftp: Int
    public private(set) var intensidad: Double = 1
    /// `true` mientras se baja el objetivo por cadencia baja.
    public private(set) var protegiendo = false

    public var segundosRampa: Double = 3
    public var cadenciaMinima: Double = 60
    public var cadenciaRecuperada: Double = 70
    public var segundosCadenciaBaja: Double = 3
    /// Fracción del objetivo mientras se protege.
    public var reduccion: Double = 0.8

    static let paso = 0.05
    static let rangoIntensidad = 0.5...1.3

    private var cadenciaBajaDesde: Double?

    public init(workout: Workout, ftp: Int) {
        self.workout = workout
        self.ftp = ftp
    }

    public mutating func subirIntensidad() {
        intensidad = Self.acotar(intensidad + Self.paso)
    }

    public mutating func bajarIntensidad() {
        intensidad = Self.acotar(intensidad - Self.paso)
    }

    /// «105 %».
    public var intensidadTexto: String {
        Formato.porcentaje(intensidad).texto
    }

    /// Cadencia actual (rpm) en el instante `t` (segundos de un reloj monótono).
    public mutating func cadencia(_ rpm: Double?, en t: Double) {
        guard let rpm else { return }
        if protegiendo {
            if rpm >= cadenciaRecuperada {
                protegiendo = false
                cadenciaBajaDesde = nil
            }
            return
        }
        if rpm < cadenciaMinima {
            let desde = cadenciaBajaDesde ?? t
            cadenciaBajaDesde = desde
            if t - desde >= segundosCadenciaBaja { protegiendo = true }
        } else {
            cadenciaBajaDesde = nil
        }
    }

    /// Vatios a pedir en el segundo `t` del entreno; `nil` si el tramo es libre o ya ha terminado.
    public func objetivo(en t: Double) -> Int? {
        guard let i = workout.segmentIndex(at: t) else { return nil }
        let tramo = workout.segments[i]
        guard var fraccion = tramo.power(at: t) else { return nil }

        let dentro = t - Double(tramo.startSeconds)
        if i > 0, dentro < segundosRampa {
            let anterior = workout.segments[i - 1]
            if let final = anterior.endPower, let inicio = tramo.startPower, final != inicio {
                fraccion = final + (fraccion - final) * (dentro / segundosRampa)
            }
        }
        let vatios = fraccion * Double(ftp) * intensidad * (protegiendo ? reduccion : 1)
        return Int(vatios.rounded())
    }

    private static func acotar(_ x: Double) -> Double {
        let redondeado = (x / paso).rounded() * paso
        return min(max(redondeado, rangoIntensidad.lowerBound), rangoIntensidad.upperBound)
    }
}
