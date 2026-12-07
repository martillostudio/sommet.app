/// Lo que hay que pedirle al rodillo.
public enum ObjetivoRodillo: Equatable, Sendable {
    /// Modo ERG a estos vatios.
    case vatios(Int)
    /// Modo SIM en llano (tramos libres, rodaje libre, fin del entreno).
    case llano
    /// Modo SIM con estos parámetros (marchas virtuales).
    case simulacion(SimulationParameters)
}

/// Sonidos del rodaje (desactivables en Ajustes).
public enum Sonido: Equatable, Sendable {
    case cuentaAtras(Int)
    case cambioDeTramo
    case finDelEntreno
    /// Aparece un aviso (pasarse, no llegar, cadencia, pulso).
    case aviso(AvisoRodaje.Nivel)
}

/// Lo que pasa en un paso de la sesión.
public struct PasoSesion: Equatable, Sendable {
    public var muestras: [Muestra] = []
    /// Nuevo objetivo para el rodillo (solo cuando cambia).
    public var objetivo: ObjetivoRodillo?
    public var sonidos: [Sonido] = []
    /// Aviso que acaba de aparecer.
    public var aviso: AvisoRodaje?
}

/// Una sesión de entreno: el motor de sesión, el ERG y el reloj del entreno juntos.
///
/// El reloj del entreno es el tiempo rodando más lo que se ha saltado con B; se para en las pausas.
/// No tiene reloj propio ni toca Bluetooth: quien la usa le pasa los datos y los instantes, y manda
/// al rodillo el objetivo que devuelve `avanzar(hasta:)`.
public struct SesionEntreno: Sendable {
    public let workout: Workout?
    public private(set) var motor: MotorSesion
    public private(set) var erg: ControladorERG?
    public private(set) var avisos: MotorAvisos
    public let ftp: Int
    public let fcMax: Int?
    /// Límites de las zonas de pulso del perfil (fracción de la FC máxima).
    public let limitesPulso: [Double]
    /// Marchas virtuales: mandan cuando no hay vatios fijos (rodaje libre, tramos libres). `nil` sin bici.
    public private(set) var marchas: MarchasVirtuales?
    /// Cómo se traducen las marchas al rodillo. `nil` = sin marchas (SIM en llano).
    public let fisica: FisicaRodaje?
    /// Pendiente por la que se rueda con marchas, en %.
    public var pendiente: Double = 0
    private var ultimaCadencia: Double?
    private var ultimaVelocidad: Double?
    /// Cuándo se mandó el último SIM de las marchas y con qué marcha (para no mandar más de uno por segundo).
    private var ultimoSIM: (instante: Double, marcha: Int?)?
    /// Separación mínima entre dos SIM seguidos de las marchas, si no se cambia de marcha.
    public static let segundosEntreSIM: Double = 1
    private var saltado: Double = 0
    private var ultimoObjetivo: ObjetivoRodillo?
    private var tiempoAnterior: Double = 0
    private var finAvisado = false

    public init(
        workout: Workout?, ftp: Int, fcMax: Int? = nil, limitesPulso: [Double] = [0.60, 0.70, 0.80, 0.90],
        ajustes: MotorSesion.Ajustes = MotorSesion.Ajustes(), marchas: MarchasVirtuales? = nil,
        fisica: FisicaRodaje? = nil
    ) {
        self.marchas = fisica == nil ? nil : marchas
        self.fisica = marchas == nil ? nil : fisica
        self.workout = workout
        motor = MotorSesion(ajustes: ajustes)
        avisos = MotorAvisos(fcMax: fcMax)
        self.ftp = ftp
        self.fcMax = fcMax
        self.limitesPulso = limitesPulso
        erg = workout.map { ControladorERG(workout: $0, ftp: ftp) }
    }

    /// Segundos del entreno (rodando + saltados).
    public var tiempoEntreno: Double { motor.tiempoActivo + saltado }

    public var progreso: WorkoutProgress? {
        workout?.progress(at: tiempoEntreno)
    }

    /// Cómo ir en el tramo de ahora (vatios, zona de pulso, cadencia ideal).
    public var guia: GuiaTramo? { progreso.map { guia($0.segment) } }

    public func guia(_ tramo: WorkoutSegment) -> GuiaTramo {
        guard let workout, workout.segments.indices.contains(tramo.id) else {
            return GuiaTramo(tramo: tramo, ftp: ftp, fcMax: fcMax, limitesPulso: limitesPulso)
        }
        return workout.guia(tramo.id, ftp: ftp, fcMax: fcMax, limitesPulso: limitesPulso)
    }

    public var entrenoTerminado: Bool {
        workout.map { tiempoEntreno >= Double($0.durationSeconds) } ?? false
    }

    /// Objetivo que toca ahora: los vatios del entreno o, si no los hay, lo que pidan las marchas.
    public var objetivoActual: ObjetivoRodillo {
        if let w = erg?.objetivo(en: tiempoEntreno) { return .vatios(w) }
        guard let fisica, let marchas else { return .llano }
        return fisica.objetivo(
            pendiente: pendiente, relacion: marchas.relacion, cadencia: ultimaCadencia,
            velocidadRodillo: ultimaVelocidad)
    }

    /// Los mandos +/− cambian de marcha (y no la intensidad) cuando no hay vatios fijos.
    public var usaMarchas: Bool {
        marchas != nil && erg?.objetivo(en: tiempoEntreno) == nil
    }

    // MARK: Acciones

    public mutating func empezar(en t: Double) {
        motor.empezar(en: t)
        tiempoAnterior = tiempoEntreno
    }

    public mutating func datosRodillo(_ datos: IndoorBikeData, en t: Double) {
        motor.datosRodillo(datos, en: t)
        erg?.cadencia(datos.cadenceRpm, en: t)
        ultimaCadencia = datos.cadenceRpm
        ultimaVelocidad = datos.speedKmh.map { $0 / 3.6 }
    }

    public mutating func pulso(_ ppm: Int?, en t: Double) {
        motor.pulso(ppm, en: t)
    }

    public mutating func rodilloPerdido(en t: Double) {
        motor.rodilloPerdido(en: t)
        // Al volver hay que mandarle otra vez el objetivo.
        ultimoObjetivo = nil
    }

    public mutating func rodilloRecuperado(en t: Double) {
        motor.rodilloRecuperado(en: t)
    }

    /// Lo que piden los mandos (o los botones de la pantalla).
    public mutating func accion(_ accion: AccionMando, en t: Double) {
        switch accion {
        case .pausa:
            motor.alternarPausa(en: t)
        case .saltarIntervalo:
            if let p = progreso, p.next != nil {
                saltado += p.secondsLeftInSegment
                tiempoAnterior = tiempoEntreno
            }
        case .marchaMas where usaMarchas:
            marchas?.masDura()
        case .marchaMenos where usaMarchas:
            marchas?.masBlanda()
        case .cambiarPlato:
            if usaMarchas { marchas?.cambiarPlato() }
        case .intensidadMas, .marchaMas:
            erg?.subirIntensidad()
        case .intensidadMenos, .marchaMenos:
            erg?.bajarIntensidad()
        case .silenciarAvisos:
            if avisos.silenciado(en: t) {
                avisos.quitarSilencio()
            } else {
                avisos.silenciar(hasta: t + Self.segundosSilencio)
            }
        }
    }

    /// Cuánto dura el silencio de los avisos.
    public static let segundosSilencio: Double = 600

    /// Segundos que quedan de silencio (`nil` si no está silenciado).
    public func silencioRestante(en t: Double) -> Double? {
        guard avisos.silenciado(en: t), let hasta = avisos.silencioHasta else { return nil }
        return hasta - t
    }

    /// Avanza hasta `t`: muestras nuevas, objetivo para el rodillo si cambia y sonidos.
    public mutating func avanzar(hasta t: Double) -> PasoSesion {
        var paso = PasoSesion()
        motor.objetivo = erg?.objetivo(en: tiempoEntreno)
        motor.marcha = usaMarchas ? marchas?.numero : nil
        motor.pendiente = usaMarchas ? pendiente : nil
        paso.muestras = motor.avanzar(hasta: t)

        let activo = motor.estado == .rodando || motor.estado == .pausada(.automatica)
        if activo {
            let objetivo = objetivoActual
            if objetivo != ultimoObjetivo, !esperarSIM(objetivo, en: t) {
                paso.objetivo = objetivo
                ultimoObjetivo = objetivo
                if case .simulacion = objetivo { ultimoSIM = (t, marchas?.numero) }
            }
        }
        paso.sonidos = sonidos(desde: tiempoAnterior, hasta: tiempoEntreno)
        tiempoAnterior = tiempoEntreno

        if motor.estado != .rodando {
            if avisos.actual != nil { avisos.reiniciar(en: t) }
        } else if let m = paso.muestras.last, let nuevo = avisos.evaluar(lectura(m), en: t) {
            paso.aviso = nuevo
            // Los de información (cadencia, pulso bajo) solo se ven: así no machacan.
            if nuevo.nivel >= .aviso { paso.sonidos.append(.aviso(nuevo.nivel)) }
        }
        return paso
    }

    /// Un SIM de las marchas que llega antes de un segundo del anterior, con la misma marcha, espera:
    /// la pendiente equivalente cambia con la velocidad y el rodillo no necesita tantos mensajes.
    private func esperarSIM(_ objetivo: ObjetivoRodillo, en t: Double) -> Bool {
        guard case .simulacion = objetivo, case .simulacion = ultimoObjetivo, let ultimoSIM else { return false }
        return ultimoSIM.marcha == marchas?.numero && t - ultimoSIM.instante < Self.segundosEntreSIM
    }

    public mutating func terminar(en t: Double) -> [Muestra] {
        motor.terminar(en: t)
    }

    public mutating func descartar() {
        motor.descartar()
    }

    /// Lo que mira el motor de avisos: la última muestra y lo que pide el tramo de ahora.
    private func lectura(_ m: Muestra) -> LecturaAvisos {
        var l = LecturaAvisos(potencia: m.potencia, cadencia: m.cadencia, pulso: m.pulso, objetivo: m.objetivo)
        guard let s = progreso?.segment else { return l }  // rodaje libre o entreno ya acabado
        let g = guia(s)
        l.rangoCadencia = g.rangoCadencia
        l.segundosEnTramo = tiempoEntreno - Double(s.startSeconds)
        l.zonaPulso = g.zonaPulso
        l.rangoPulso = g.rangoPulso
        // El pulso se mira por bloques de la misma zona (varios tramos cortos de Z2 son un bloque).
        let bloque = workout?.bloquePulso(s.id)
        l.segundosEnBloquePulso = tiempoEntreno - Double(bloque?.inicio ?? s.startSeconds)
        l.tramoEstable = !s.isFree && !s.isRamp && (bloque?.duracion ?? s.durationSeconds) >= 480
        return l
    }

    // MARK: Sonidos

    private mutating func sonidos(desde a: Double, hasta b: Double) -> [Sonido] {
        guard let workout, b > a else { return [] }
        var resultado: [Sonido] = []
        for (i, tramo) in workout.segments.enumerated() {
            let fin = Double(tramo.endSeconds)
            let ultimo = i == workout.segments.count - 1
            for k in [3, 2, 1] where !ultimo {
                let instante = fin - Double(k)
                if a < instante, b >= instante { resultado.append(.cuentaAtras(k)) }
            }
            if a < fin, b >= fin {
                if ultimo {
                    if !finAvisado {
                        resultado.append(.finDelEntreno)
                        finAvisado = true
                    }
                } else {
                    resultado.append(.cambioDeTramo)
                }
            }
        }
        return resultado
    }
}
