import Foundation
import Observation
import SommetData
import SommetKit
import os

/// Una sesión de rodaje en marcha: une `SesionEntreno` (SommetKit) con el rodillo, el grabador
/// y los sonidos. La lógica está en SommetKit; esto solo la alimenta y ejecuta lo que pide.
@MainActor
@Observable
final class RodajeEnCurso {
    enum Fase: Equatable {
        case preparada
        case rodando
        case terminada(ResumenSesion)
    }

    let workout: Workout?
    /// Ruta que se sigue en SIM (rutas importadas y puertos).
    let ruta: Ruta?
    let nombre: String
    let ftp: Int
    let fcMax: Int?
    let limitesPotencia: [Double]
    let limitesPulso: [Double]
    let id = UUID()
    private(set) var sesion: SesionEntreno
    private(set) var fase: Fase = .preparada
    private(set) var inicio: Date?
    /// «¿Cómo vienes?», si se contestó antes de empezar.
    private(set) var comoVienes: ComoVienes?
    /// Muestras grabadas (para el resumen y el perfil de lo hecho).
    private(set) var muestras: [Muestra] = []

    @ObservationIgnored let grabadorURL: URL
    @ObservationIgnored private var grabador: GrabadorSesion?
    @ObservationIgnored private let carpeta: URL
    @ObservationIgnored private let reloj: any AppClock
    @ObservationIgnored private let aplicar: @MainActor (ObjetivoRodillo) -> Void
    @ObservationIgnored private let sonar: @MainActor (Sonido) -> Void
    @ObservationIgnored private var tic: (any ScheduledTask)?
    @ObservationIgnored private let log = Registro.logger(.app)

    init(
        workout: Workout?, ftp: Int, fcMax: Int?, limitesPotencia: [Double], limitesPulso: [Double],
        marchas: MarchasVirtuales? = nil, fisica: FisicaRodaje? = nil, modoLibre: ModoLibre = .porDefecto,
        ruta: Ruta? = nil, nombre: String? = nil, carpeta: URL,
        reloj: any AppClock, aplicar: @escaping @MainActor (ObjetivoRodillo) -> Void,
        sonar: @escaping @MainActor (Sonido) -> Void
    ) {
        self.workout = workout
        self.ruta = workout == nil ? ruta : nil
        self.nombre = workout?.name ?? nombre ?? ruta?.nombre ?? Progreso.nombreRodajeLibre
        self.ftp = ftp
        self.fcMax = fcMax
        self.limitesPotencia = limitesPotencia
        self.limitesPulso = limitesPulso
        self.carpeta = carpeta
        self.reloj = reloj
        self.aplicar = aplicar
        self.sonar = sonar
        sesion = SesionEntreno(
            workout: workout, ftp: ftp, fcMax: fcMax, limitesPulso: limitesPulso, marchas: marchas, fisica: fisica,
            limitesPotencia: limitesPotencia, modoLibre: modoLibre, ruta: ruta)
        grabadorURL = carpeta.appendingPathComponent("\(id.uuidString).\(GrabadorSesion.extensionArchivo)")
    }

    var cabecera: CabeceraSesion {
        CabeceraSesion(id: id, inicio: inicio ?? .now, nombre: nombre, workoutID: workout?.id, ftp: ftp)
    }

    // MARK: Ciclo

    func empezar(comoVienes: ComoVienes? = nil) {
        guard fase == .preparada else { return }
        self.comoVienes = comoVienes
        inicio = reloj.date
        do {
            grabador = try GrabadorSesion(carpeta: carpeta, cabecera: cabecera)
        } catch {
            log.error("No se pudo crear el archivo de la sesión: \(String(describing: error), privacy: .public)")
        }
        sesion.empezar(en: reloj.now)
        fase = .rodando
        log.notice("Empieza «\(self.nombre, privacy: .public)»")
        programarTic()
    }

    func terminar() {
        guard fase == .rodando else { return }
        tic?.cancel()
        let ultimas = sesion.terminar(en: reloj.now)
        guardarMuestras(ultimas)
        try? grabador?.volcar()
        aplicar(.llano)
        fase = .terminada(resumen)
    }

    /// Cierra el archivo (la sesión se guarda en Historial). Devuelve el archivo.
    func cerrarArchivo() throws -> URL {
        try grabador?.terminar(en: reloj.date)
        return grabadorURL
    }

    func descartar() {
        tic?.cancel()
        sesion.descartar()
        try? grabador?.descartar()
        aplicar(.llano)
    }

    var resumen: ResumenSesion {
        ResumenSesion(
            muestras: muestras, ftp: ftp, fcMax: fcMax, limitesZonasPotencia: limitesPotencia,
            limitesZonasPulso: limitesPulso)
    }

    /// Segundos que quedan de avisos silenciados (`nil` si no lo están).
    var silencioRestante: Double? { sesion.silencioRestante(en: reloj.now) }

    // MARK: Entradas

    func datos(_ d: IndoorBikeData) {
        guard fase == .rodando else { return }
        sesion.datosRodillo(d, en: reloj.now)
    }

    func pulso(_ ppm: Int?) {
        guard fase == .rodando else { return }
        sesion.pulso(ppm, en: reloj.now)
    }

    func rodillo(disponible: Bool) {
        guard fase == .rodando else { return }
        if disponible { sesion.rodilloRecuperado(en: reloj.now) } else { sesion.rodilloPerdido(en: reloj.now) }
    }

    /// Cambia el modo del rodaje libre (antes de empezar o rodando).
    func cambiarModoLibre(_ modo: ModoLibre) {
        sesion.cambiarModoLibre(modo, en: reloj.now)
        if fase == .rodando { avanzar() }
    }

    func cambiarTipoLibre(_ tipo: ModoLibre.Tipo) {
        sesion.cambiarTipoLibre(tipo, en: reloj.now)
        if fase == .rodando { avanzar() }
    }

    func accion(_ a: AccionMando) {
        guard fase == .rodando else { return }
        sesion.accion(a, en: reloj.now)
        avanzar()
    }

    // MARK: Interno

    private func programarTic() {
        tic = reloj.schedule(after: 0.25) { [weak self] in
            guard let self, self.fase == .rodando else { return }
            self.avanzar()
            self.programarTic()
        }
    }

    private func avanzar() {
        let paso = sesion.avanzar(hasta: reloj.now)
        guardarMuestras(paso.muestras)
        if let objetivo = paso.objetivo {
            aplicar(objetivo)
            log.notice("Objetivo al rodillo: \(String(describing: objetivo), privacy: .public)")
        }
        if let aviso = paso.aviso {
            log.notice("Aviso (\(String(describing: aviso.tipo), privacy: .public)): \(aviso.texto, privacy: .public)")
        }
        for s in paso.sonidos {
            sonar(s)
            log.notice("Sonido: \(String(describing: s), privacy: .public)")
        }
    }

    private func guardarMuestras(_ nuevas: [Muestra]) {
        guard !nuevas.isEmpty else { return }
        muestras += nuevas
        try? grabador?.anadir(nuevas, en: reloj.now)
    }
}
