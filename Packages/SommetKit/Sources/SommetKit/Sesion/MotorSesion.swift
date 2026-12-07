import Foundation

/// Una muestra por segundo de tiempo rodando.
public struct Muestra: Codable, Equatable, Sendable {
    /// Segundo de tiempo rodando (0, 1, 2…: las pausas no dejan hueco).
    public var segundo: Int
    /// Segundos de reloj desde el inicio (las pausas sí cuentan).
    public var reloj: Double
    public var potencia: Int?
    public var cadencia: Int?
    /// km/h.
    public var velocidad: Double?
    /// Metros acumulados.
    public var distancia: Double
    public var pulso: Int?
    /// % de pendiente (SIM).
    public var pendiente: Double?
    /// Marcha virtual (1 = la más blanda).
    public var marcha: Int?
    /// Objetivo de potencia (ERG), en vatios.
    public var objetivo: Int?
    /// Dónde se va en la ruta (rutas y puertos en SIM), en grados, y su altitud en metros: el mapa del `.fit`.
    public var latitud: Double?
    public var longitud: Double?
    public var altitud: Double?

    public init(
        segundo: Int, reloj: Double, potencia: Int? = nil, cadencia: Int? = nil, velocidad: Double? = nil,
        distancia: Double, pulso: Int? = nil, pendiente: Double? = nil, marcha: Int? = nil, objetivo: Int? = nil
    ) {
        self.segundo = segundo
        self.reloj = reloj
        self.potencia = potencia
        self.cadencia = cadencia
        self.velocidad = velocidad
        self.distancia = distancia
        self.pulso = pulso
        self.pendiente = pendiente
        self.marcha = marcha
        self.objetivo = objetivo
    }

    // Claves cortas y decimales recortados: el archivo de una sesión de 3 h ocupa ~200 KB.
    enum CodingKeys: String, CodingKey {
        case segundo = "s"
        case reloj = "r"
        case potencia = "p"
        case cadencia = "c"
        case velocidad = "v"
        case distancia = "d"
        case pulso = "fc"
        case pendiente = "g"
        case marcha = "m"
        case objetivo = "o"
        case latitud = "la"
        case longitud = "lo"
        case altitud = "al"
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(segundo, forKey: .segundo)
        try c.encode(Self.recortar(reloj, 100), forKey: .reloj)
        try c.encodeIfPresent(potencia, forKey: .potencia)
        try c.encodeIfPresent(cadencia, forKey: .cadencia)
        try c.encodeIfPresent(velocidad.map { Self.recortar($0, 100) }, forKey: .velocidad)
        try c.encode(Self.recortar(distancia, 10), forKey: .distancia)
        try c.encodeIfPresent(pulso, forKey: .pulso)
        try c.encodeIfPresent(pendiente.map { Self.recortar($0, 100) }, forKey: .pendiente)
        try c.encodeIfPresent(marcha, forKey: .marcha)
        try c.encodeIfPresent(objetivo, forKey: .objetivo)
        // 7 decimales de grado ≈ 1 cm.
        try c.encodeIfPresent(latitud.map { Self.recortar($0, 10_000_000) }, forKey: .latitud)
        try c.encodeIfPresent(longitud.map { Self.recortar($0, 10_000_000) }, forKey: .longitud)
        try c.encodeIfPresent(altitud.map { Self.recortar($0, 10) }, forKey: .altitud)
    }

    private static func recortar(_ x: Double, _ escala: Double) -> Double {
        (x * escala).rounded() / escala
    }
}

/// El motor de una sesión: estados, pausas (manual, automática y por corte del rodillo) y una
/// muestra por segundo con el último valor válido de cada dato.
///
/// No tiene reloj propio: quien lo usa le pasa los instantes (segundos de un reloj monótono).
/// Todo lo que pasa entre dos llamadas se reparte con los datos vigentes.
public struct MotorSesion: Sendable {
    public enum Estado: Equatable, Sendable {
        case preparada
        case rodando
        case pausada(MotivoPausa)
        case terminada
        case descartada
    }

    public enum MotivoPausa: Equatable, Sendable {
        /// Botón A.
        case manual
        /// Potencia y cadencia a 0 un rato; vuelve sola al pedalear.
        case automatica
        /// Se ha perdido el rodillo; vuelve sola cuando reaparece.
        case sinRodillo
    }

    public struct Ajustes: Equatable, Sendable {
        public var autopausa: Bool
        /// Segundos con potencia y cadencia a 0 antes de pausar.
        public var segundosAutopausa: Double
        /// Un dato del rodillo más viejo que esto ya no vale.
        public var caducidadRodillo: Double
        public var caducidadPulso: Double

        public init(
            autopausa: Bool = true, segundosAutopausa: Double = 3, caducidadRodillo: Double = 3,
            caducidadPulso: Double = 5
        ) {
            self.autopausa = autopausa
            self.segundosAutopausa = segundosAutopausa
            self.caducidadRodillo = caducidadRodillo
            self.caducidadPulso = caducidadPulso
        }
    }

    public let ajustes: Ajustes
    public private(set) var estado: Estado = .preparada
    /// Segundos rodando (sin pausas).
    public private(set) var tiempoActivo: Double = 0
    /// Metros.
    public private(set) var distancia: Double = 0

    /// Lo que va en cada muestra aunque no venga del rodillo.
    public var objetivo: Int?
    public var pendiente: Double?
    public var marcha: Int?
    /// Rodando una ruta con física: la velocidad (y la distancia) es la de la bici virtual por la
    /// `pendiente` con la potencia de ahora, no la del volante del rodillo. `nil` = la del rodillo.
    public var modelo: ModeloFisico?
    /// Velocidad de la bici virtual, en m/s.
    private var velocidadVirtual: Double = 0
    /// Cuánto tarda la bici virtual en acercarse a su velocidad (constante de tiempo, s): sin esto
    /// la velocidad saltaría con cada pedalada.
    public static let inercia: Double = 4

    private struct Dato<T: Sendable>: Sendable {
        let valor: T
        let instante: Double
    }

    private var potencia: Dato<Int>?
    private var cadencia: Dato<Double>?
    private var velocidad: Dato<Double>?
    private var pulso: Dato<Int>?
    private var cerosDesde: Double?
    private var ultimo: Double?
    private var inicio: Double?
    /// Reloj ya transcurrido antes de `inicio` (sesiones recuperadas).
    private var relojBase: Double = 0
    private var siguienteSegundo = 0
    private var pendientes: [Muestra] = []

    public init(ajustes: Ajustes = Ajustes()) {
        self.ajustes = ajustes
    }

    /// Sigue una sesión recuperada de su archivo: queda en pausa manual hasta pulsar A.
    public init(restaurando muestras: [Muestra], ajustes: Ajustes = Ajustes()) {
        self.ajustes = ajustes
        if let ultima = muestras.last {
            siguienteSegundo = ultima.segundo + 1
            tiempoActivo = Double(siguienteSegundo)
            distancia = ultima.distancia
            relojBase = ultima.reloj + 1
            objetivo = ultima.objetivo
            pendiente = ultima.pendiente
            marcha = ultima.marcha
        }
        estado = .pausada(.manual)
    }

    // MARK: Acciones

    public mutating func empezar(en t: Double) {
        guard estado == .preparada else { return }
        inicio = t
        ultimo = t
        estado = .rodando
    }

    /// Botón A: pausa si se rueda; reanuda una pausa manual o automática.
    public mutating func alternarPausa(en t: Double) {
        mover(hasta: t)
        switch estado {
        case .rodando:
            estado = .pausada(.manual)
        case .pausada(.manual), .pausada(.automatica):
            cerosDesde = nil
            estado = .rodando
        default:
            break
        }
    }

    public mutating func rodilloPerdido(en t: Double) {
        mover(hasta: t)
        potencia = nil
        cadencia = nil
        velocidad = nil
        cerosDesde = nil
        if estado == .rodando || estado == .pausada(.automatica) {
            estado = .pausada(.sinRodillo)
        }
    }

    public mutating func rodilloRecuperado(en t: Double) {
        mover(hasta: t)
        if estado == .pausada(.sinRodillo) {
            estado = .rodando
        }
    }

    /// Datos del rodillo (llegan ~4 veces por segundo).
    public mutating func datosRodillo(_ datos: IndoorBikeData, en t: Double) {
        mover(hasta: t)
        if let p = datos.powerWatts { potencia = Dato(valor: max(p, 0), instante: t) }
        if let c = datos.cadenceRpm { cadencia = Dato(valor: max(c, 0), instante: t) }
        if let v = datos.speedKmh { velocidad = Dato(valor: max(v, 0), instante: t) }

        let pedaleando = (datos.powerWatts ?? 0) > 0 || (datos.cadenceRpm ?? 0) > 0
        if pedaleando {
            cerosDesde = nil
            if estado == .pausada(.automatica) { estado = .rodando }
        } else if datos.powerWatts != nil || datos.cadenceRpm != nil {
            let desde = cerosDesde ?? t
            cerosDesde = desde
            if ajustes.autopausa, estado == .rodando, t - desde >= ajustes.segundosAutopausa {
                estado = .pausada(.automatica)
            }
        }
    }

    /// Pulso de la banda (o del rodillo). `nil` o 0 = sin lectura.
    public mutating func pulso(_ ppm: Int?, en t: Double) {
        mover(hasta: t)
        if let ppm, ppm > 0 { pulso = Dato(valor: ppm, instante: t) }
    }

    /// Avanza hasta `t` y devuelve las muestras nuevas (una por segundo rodado completo).
    public mutating func avanzar(hasta t: Double) -> [Muestra] {
        mover(hasta: t)
        defer { pendientes = [] }
        return pendientes
    }

    /// Termina la sesión y devuelve las últimas muestras completas.
    public mutating func terminar(en t: Double) -> [Muestra] {
        let ultimas = avanzar(hasta: t)
        if estado != .descartada { estado = .terminada }
        return ultimas
    }

    public mutating func descartar() {
        estado = .descartada
        pendientes = []
    }

    // MARK: Interno

    private mutating func mover(hasta t: Double) {
        guard let anterior = ultimo else {
            // Sesión recuperada: el reloj empieza ahora, sin contar lo que estuvo cerrada.
            if case .pausada = estado {
                ultimo = t
                inicio = inicio ?? t
            }
            return
        }
        let dt = t - anterior
        guard dt > 0 else { return }
        ultimo = t
        guard estado == .rodando else { return }

        let kmh: Double?
        if let modelo {
            let equilibrio = modelo.velocidad(
                potencia: Double(vigente(potencia, t, ajustes.caducidadRodillo) ?? 0), pendiente: pendiente ?? 0)
            velocidadVirtual += (equilibrio - velocidadVirtual) * (1 - exp(-dt / Self.inercia))
            kmh = velocidadVirtual * 3.6
        } else {
            kmh = vigente(velocidad, t, ajustes.caducidadRodillo)
        }
        distancia += (kmh ?? 0) / 3.6 * dt
        tiempoActivo += dt
        while tiempoActivo >= Double(siguienteSegundo + 1) - 1e-9 {
            pendientes.append(
                Muestra(
                    segundo: siguienteSegundo,
                    reloj: relojBase + (t - (inicio ?? t)),
                    potencia: vigente(potencia, t, ajustes.caducidadRodillo),
                    cadencia: vigente(cadencia, t, ajustes.caducidadRodillo).map { Int($0.rounded()) },
                    velocidad: kmh,
                    distancia: distancia,
                    pulso: vigente(pulso, t, ajustes.caducidadPulso),
                    pendiente: pendiente,
                    marcha: marcha,
                    objetivo: objetivo))
            siguienteSegundo += 1
        }
    }

    private func vigente<T>(_ dato: Dato<T>?, _ t: Double, _ caducidad: Double) -> T? {
        guard let dato, t - dato.instante <= caducidad else { return nil }
        return dato.valor
    }
}
