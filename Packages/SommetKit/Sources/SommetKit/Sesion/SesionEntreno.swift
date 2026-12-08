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
    /// Límites de las zonas de potencia del perfil (fracción del FTP).
    public let limitesPotencia: [Double]
    /// Cómo se rueda sin entreno (pendiente, vatios o mantener zona). Sin efecto con entreno.
    public private(set) var modoLibre: ModoLibre
    /// Ruta que se sigue en SIM (F5.1): la pendiente sale de ella según la distancia recorrida.
    public let ruta: Ruta?
    /// Tiempo activo en que se eligió el modo libre (margen para los avisos al cambiar).
    private var inicioModo: Double = 0
    /// Vatios de las últimas muestras, para la media de 10 s de «mantener zona de potencia».
    private var potenciasRecientes: [Int] = []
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
        fisica: FisicaRodaje? = nil, limitesPotencia: [Double] = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50],
        modoLibre: ModoLibre = .porDefecto, ruta: Ruta? = nil
    ) {
        self.ruta = workout == nil ? ruta : nil
        self.limitesPotencia = limitesPotencia
        self.modoLibre = modoLibre
        if workout == nil, case .pendiente(let p) = modoLibre { pendiente = p }
        self.marchas = fisica == nil ? nil : marchas
        self.fisica = marchas == nil ? nil : fisica
        self.workout = workout
        motor = MotorSesion(ajustes: ajustes)
        if self.ruta != nil, let fisica = self.fisica { motor.modelo = fisica.modelo }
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
        if let ruta { return motor.distancia >= ruta.distancia }
        return workout.map { tiempoEntreno >= Double($0.durationSeconds) } ?? false
    }

    /// Metros que faltan para acabar la ruta (`nil` sin ruta).
    public var distanciaRestante: Double? {
        ruta.map { max($0.distancia - motor.distancia, 0) }
    }

    /// El modo libre, si se rueda sin entreno ni ruta.
    public var libre: ModoLibre? { workout == nil && ruta == nil ? modoLibre : nil }

    /// Vatios fijos: los del entreno o los del rodaje libre en modo vatios.
    private var vatiosFijos: Int? {
        if let w = erg?.objetivo(en: tiempoEntreno) { return w }
        if case .vatios(let w)? = libre { return w }
        return nil
    }

    /// Objetivo que toca ahora: vatios fijos o, si no los hay, lo que pidan las marchas por la pendiente.
    public var objetivoActual: ObjetivoRodillo {
        if let w = vatiosFijos { return .vatios(w) }
        if let fisica, let marchas {
            return fisica.objetivo(
                pendiente: pendiente, relacion: marchas.relacion, cadencia: ultimaCadencia,
                velocidadRodillo: ultimaVelocidad)
        }
        return pendiente == 0 ? .llano : .simulacion(SimulationParameters(gradePercent: pendiente))
    }

    /// Los mandos +/− cambian de marcha (y no la intensidad) cuando no hay vatios fijos.
    public var usaMarchas: Bool {
        marchas != nil && vatiosFijos == nil
    }

    /// Lo que pide el rodaje libre, para enseñarlo: «Pendiente 2,0 %», «180 W», «Mantener Z2 · 110–149 W».
    public var textoLibre: String? {
        guard let libre else { return nil }
        switch libre {
        case .pendiente:
            return "Pendiente \(Formato.pendiente(pendiente).texto)"
        case .vatios(let w):
            return Formato.potencia(w).texto
        case .zonaPotencia(let z):
            let r = TablaZonas.rangoPotencia(zona: z, ftp: ftp, limites: limitesPotencia)
            let ultima = z >= limitesPotencia.count + 1
            return "Mantener Z\(z) · \(Self.texto(r, unidad: "W", ultima: ultima))"
        case .zonaPulso(let z):
            guard let r = TablaZonas.rangoPulso(zona: z, fcMax: fcMax, limites: limitesPulso) else {
                return "Mantener Z\(z) de pulso · falta tu FC máxima en Ajustes → Perfil"
            }
            return "Mantener Z\(z) · \(Self.texto(r, unidad: "ppm", ultima: false))"
        }
    }

    private static func texto(_ r: ClosedRange<Int>, unidad: String, ultima: Bool) -> String {
        if r.lowerBound == 0 { return "hasta \(r.upperBound)\(Formato.espacio)\(unidad)" }
        if ultima { return "desde \(r.lowerBound)\(Formato.espacio)\(unidad)" }
        return "\(r.lowerBound)–\(r.upperBound)\(Formato.espacio)\(unidad)"
    }

    /// Cambia el modo del rodaje libre (antes o durante el rodaje).
    public mutating func cambiarModoLibre(_ modo: ModoLibre, en t: Double) {
        guard workout == nil, modo != modoLibre else { return }
        if case .pendiente(let p) = modo { pendiente = p }
        modoLibre = modo
        inicioModo = motor.tiempoActivo
        potenciasRecientes = []
        avisos.reiniciar(en: t)
    }

    /// Cambia solo el tipo (desde la pantalla, rodando). A pendiente se sigue con la pendiente que se
    /// llevaba (en los modos de zona también se rueda por una pendiente); al resto, su valor de partida.
    public mutating func cambiarTipoLibre(_ tipo: ModoLibre.Tipo, en t: Double) {
        guard tipo != modoLibre.tipo else { return }
        let nuevo: ModoLibre = tipo == .pendiente ? .pendiente(pendiente) : modoLibre.con(tipo: tipo, ftp: ftp)
        cambiarModoLibre(nuevo, en: t)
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
        if let libre, ajustarLibre(libre, accion) { return }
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

    /// En rodaje libre: con vatios, +/− cambian 10 W e Y/Z 5 W; si no, Y/Z (y +/− sin marchas) cambian la
    /// pendiente medio punto. Devuelve `false` si la acción no es de esas (o son marchas).
    private mutating func ajustarLibre(_ libre: ModoLibre, _ accion: AccionMando) -> Bool {
        let sube: Bool
        switch accion {
        case .intensidadMas, .marchaMas: sube = true
        case .intensidadMenos, .marchaMenos: sube = false
        default: return false
        }
        let esMarcha = accion == .marchaMas || accion == .marchaMenos
        if case .vatios = libre {
            let paso = esMarcha ? 10 : 5
            modoLibre = sube ? libre.subir(paso) : libre.bajar(paso)
            return true
        }
        if esMarcha && usaMarchas { return false }
        pendiente = ModoLibre.pendientes.limitar(pendiente + (sube ? 0.5 : -0.5))
        if case .pendiente = libre { modoLibre = .pendiente(pendiente) }
        return true
    }

    /// Segundos de la media de potencia en «mantener zona».
    public static let segundosMediaZona = 10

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
        seguirRuta()
        motor.objetivo = vatiosFijos
        motor.marcha = usaMarchas ? marchas?.numero : nil
        motor.pendiente = vatiosFijos == nil && (usaMarchas || libre != nil || ruta != nil) ? pendiente : nil
        paso.muestras = motor.avanzar(hasta: t)
        if let ruta {
            for i in paso.muestras.indices {
                let d = min(paso.muestras[i].distancia, ruta.distancia)
                if !ruta.aproximada {
                    let p = ruta.posicion(en: d)
                    paso.muestras[i].latitud = p.latitud
                    paso.muestras[i].longitud = p.longitud
                }
                paso.muestras[i].altitud = ruta.altitud(en: d)
            }
        }
        seguirRuta()
        potenciasRecientes += paso.muestras.map { $0.potencia ?? 0 }
        if potenciasRecientes.count > Self.segundosMediaZona {
            potenciasRecientes.removeFirst(potenciasRecientes.count - Self.segundosMediaZona)
        }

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

    /// Con ruta, la pendiente es la del punto en que se va; pasada la meta, llano.
    private mutating func seguirRuta() {
        guard let ruta else { return }
        pendiente = entrenoTerminado ? 0 : ruta.pendiente(en: motor.distancia)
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
        if let libre {
            l.segundosEnTramo = motor.tiempoActivo - inicioModo
            switch libre {
            case .zonaPotencia(let z):
                l.mantenerZona = true
                l.zonaPotencia = "Z\(z)"
                l.rangoPotencia = TablaZonas.rangoPotencia(zona: z, ftp: ftp, limites: limitesPotencia)
                if !potenciasRecientes.isEmpty {
                    l.potencia = potenciasRecientes.reduce(0, +) / potenciasRecientes.count
                }
            case .zonaPulso(let z):
                l.mantenerZona = true
                l.zonaPulso = "Z\(z)"
                l.rangoPulso = TablaZonas.rangoPulso(zona: z, fcMax: fcMax, limites: limitesPulso)
                l.segundosEnBloquePulso = l.segundosEnTramo
            case .pendiente, .vatios:
                break
            }
            return l
        }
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
        if ruta != nil {
            guard entrenoTerminado, !finAvisado else { return [] }
            finAvisado = true
            return [.finDelEntreno]
        }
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
