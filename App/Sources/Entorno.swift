import Foundation
import Observation
import SommetBluetooth
import SommetConnectors
import SommetData
import SommetDesign
import SommetKit
import SwiftData
import os

/// Composición de la app: datos, preferencias y dispositivos según cómo se haya abierto.
@MainActor
@Observable
final class Entorno {
    @ObservationIgnored let opciones: OpcionesArranque
    @ObservationIgnored let contenedor: ModelContainer
    let preferencias: Preferencias
    private(set) var hub: DeviceHub
    /// Solo en modo demo: para mandar pulsaciones desde el teclado.
    private(set) var simulados: SimDeviceProvider?
    /// Solo con `make captura`.
    @ObservationIgnored private var captura: BluetoothCapture?
    /// Entreno de ejemplo de las vistas minimizadas (F2.8).
    private(set) var entrenoDeEjemplo: EntrenoDeEjemplo
    /// iPad/iPhone: el rodaje minimizado como barra fina encima de la app.
    var rodajeEnBarra = false
    /// Mac: qué enseña la única ventana de la app (la app, el rodaje o el rodaje minimizado).
    var ventana: ModoVentana = .app
    /// La sección elegida en la barra lateral o las pestañas (se conserva al volver del rodaje).
    var seccion: Seccion = .hoy
    /// Dónde se graban las muestras de cada sesión (un archivo por sesión).
    @ObservationIgnored let carpetaSesiones: URL
    /// Rutas GPX importadas (archivos en Application Support/Rutas).
    @ObservationIgnored let rutas: CarpetaRutas
    /// Puertos precargados: los GPX de App/Resources/Puertos (`make puertos`).
    @ObservationIgnored private(set) lazy var puertos: [Puerto] = Puerto.catalogo(
        Bundle.main.urls(forResourcesWithExtension: "gpx", subdirectory: nil) ?? [])
    /// Sesiones que se quedaron a medias (la app se cerró rodando): se ofrecen al abrir.
    private(set) var sesionesAMedias: [SesionGrabada] = []
    /// Cola de subidas a intervals.icu (y a Strava o Garmin cuando se puedan usar).
    @ObservationIgnored private(set) var cola: ColaSubidas
    /// Si hay clave de intervals.icu guardada (nunca en modo demo ni en las capturas).
    private(set) var intervalsConectado = false
    @ObservationIgnored private var ticCola: (any ScheduledTask)?
    @ObservationIgnored private var ticSalidas: (any ScheduledTask)?
    @ObservationIgnored private var ticMedianoche: (any ScheduledTask)?
    /// Día con el que se puso al día el plan por última vez.
    @ObservationIgnored private var diaDelPlan: Date?
    /// Forma de los últimos días (CTL, ATL, TSB) con las sesiones de la app y las salidas de fuera.
    private(set) var forma: [DiaForma] = []
    /// El sistema no deja avisar (permiso denegado en Ajustes del sistema).
    private(set) var avisosDenegados = false
    /// Cuándo se trajeron por última vez las salidas de intervals.icu.
    private(set) var salidasSincronizadas: Date?
    /// La sesión de rodaje en marcha (o preparada, o terminada a falta de guardar).
    private(set) var rodaje: RodajeEnCurso?
    static let cuentaIntervals = "intervals.icu"

    @ObservationIgnored private let log = Registro.logger(.app)
    @ObservationIgnored private let reloj = SystemClock()

    var modoDemo: Bool { simulados != nil }

    /// `make demo`, galería y capturas no tocan los datos ni las preferencias de verdad.
    private var esTemporal: Bool {
        opciones.modoDemo || opciones.modoCaptura || opciones.modoGaleria || opciones.carpetaCapturas != nil
    }

    init(opciones: OpcionesArranque) {
        self.opciones = opciones
        Fuentes.registrar()
        let temporal =
            opciones.modoDemo || opciones.modoCaptura || opciones.modoGaleria || opciones.carpetaCapturas != nil
        contenedor = Self.abrirAlmacen(enMemoria: temporal)
        carpetaSesiones = Self.carpetaSesiones(temporal: temporal)
        rutas = CarpetaRutas(
            carpeta: carpetaSesiones.deletingLastPathComponent().appendingPathComponent("Rutas", isDirectory: true))
        preferencias = Self.abrirPreferencias(temporal: temporal, opciones: opciones)
        hub = DeviceHub(provider: SinDispositivos(), memory: InMemoryDeviceMemory(), clock: reloj)
        entrenoDeEjemplo = EntrenoDeEjemplo(ftp: 185, reloj: reloj, aplicar: { _ in })
        cola = ColaSubidas(
            context: contenedor.mainContext, carpetaSesiones: carpetaSesiones, conectores: [], reloj: reloj)

        do {
            try ConfiguracionInicial.crearSiFalta(en: contenedor.mainContext)
        } catch {
            log.error("No se pudo crear la configuración inicial: \(String(describing: error), privacy: .public)")
        }

        do {
            let n = try RepositorioSesiones(context: contenedor.mainContext)
                .completarEntrenoID(carpetaSesiones: carpetaSesiones)
            if n > 0 { log.notice("Entreno reconocido en \(n) sesiones guardadas antes de la V2") }
        } catch {
            log.error("No se pudo completar el entreno de las sesiones: \(String(describing: error), privacy: .public)")
        }

        buscarSesionesAMedias()
        if let carpeta = opciones.carpetaImportarTaylor { importarTaylorAlAbrir(carpeta) }
        configurarCola(clave: temporal ? nil : Llavero.leer(cuenta: Self.cuentaIntervals))
        actualizarForma()
        reprogramarAvisos()

        if opciones.modoCaptura {
            log.notice("Arranque en modo captura")
            let captura = BluetoothCapture()
            captura.start()
            self.captura = captura
            return
        }
        prepararDispositivos(demo: opciones.modoDemo || opciones.carpetaCapturas != nil || preferencias.modoDemo)
        if let segundos = opciones.segundosEntrenarDemo, opciones.modoDemo { entrenarDemo(segundos) }
    }

    /// `-importarTaylor <carpeta>` (relativa: dentro de la carpeta temporal de la app, por el sandbox).
    private func importarTaylorAlAbrir(_ carpeta: String) {
        let url =
            carpeta.hasPrefix("/")
            ? URL(fileURLWithPath: carpeta)
            : FileManager.default.temporaryDirectory.appendingPathComponent(carpeta, isDirectory: true)
        do {
            let r = try ImportadorTaylor(context: contenedor.mainContext, carpetaSesiones: carpetaSesiones)
                .importar(try ExportacionTaylor(carpeta: url))
            log.notice("Importadas de taylor-zwift: \(r.importadas.count) (ya estaban \(r.yaEstaban))")
        } catch {
            log.error(
                "No se pudo importar \(url.path, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Plan

    /// El plan que manda (invierno o motor, F4.4), con las reglas aplicadas a esta semana. Se rehace al
    /// cambiar la forma, al guardar una sesión y al cambiar el plan.
    private(set) var planActivo: PlanActivo?

    /// Semana del plan de invierno en que estás (`nil` si no se sabe o ya terminó).
    var semanaDelPlan: Int? {
        preferencias.inicioPlan.flatMap { TrainingPlan.winter.weekNumber(on: reloj.date, start: $0) }
    }

    func elegirSemanaDelPlan(_ semana: Int) {
        let n = min(max(semana, 1), TrainingPlan.winter.weeks.count)
        preferencias.inicioPlan = TrainingPlan.start(forWeek: n, on: reloj.date)
        planCambiado()
    }

    /// Pasa al plan de SOMMET desde el lunes de esta semana, sin esperar a que acabe el invierno.
    func pasarAlMotor() {
        preferencias.inicioMotor = TrainingPlan.monday(onOrBefore: reloj.date)
        planCambiado()
    }

    /// Vuelve al plan de invierno (si aún no ha terminado); el motor seguirá al acabarlo.
    func volverAlInvierno() {
        preferencias.inicioMotor = nil
        planCambiado()
    }

    /// Mueve a mano una sesión de esta semana a otro día (o la devuelve al suyo si es el que tenía).
    func moverSesion(_ sesion: SesionDelDia, a dia: Date) {
        let nuevo = TrainingPlan.day(of: dia)
        preferencias.sesionesMovidas[sesion.clave] = nuevo == sesion.diaOriginal ? nil : nuevo
        log.notice("Sesión \(sesion.clave, privacy: .public) movida a \(nuevo, privacy: .public)")
        planCambiado()
    }

    /// Devuelve una sesión movida a mano al día que tenía en el plan.
    func devolverSesion(_ sesion: SesionDelDia) {
        preferencias.sesionesMovidas[sesion.clave] = nil
        planCambiado()
    }

    /// Al volver a la app: si ha cambiado el día, pone el plan al día (lo atrasado pasa a hoy).
    func alVolver() {
        guard let dia = diaDelPlan, !Calendar.current.isDate(dia, inSameDayAs: reloj.date) else { return }
        ponerPlanAlDia()
    }

    /// Rehace el plan con el día nuevo, lo manda al calendario y reprograma los avisos. Se llama a
    /// medianoche y al volver a la app otro día.
    private func ponerPlanAlDia() {
        actualizarForma()
        publicarPlanSiCambia()
        reprogramarAvisos()
    }

    /// Programa la puesta al día de la próxima medianoche (un minuto después, por si el reloj va justo).
    private func programarMedianoche() {
        let calendario = Calendar.current
        let ahora = reloj.date
        guard let manana = calendario.date(byAdding: .day, value: 1, to: calendario.startOfDay(for: ahora)) else {
            return
        }
        ticMedianoche?.cancel()
        ticMedianoche = reloj.schedule(after: manana.timeIntervalSince(ahora) + 60) { [weak self] in
            self?.ponerPlanAlDia()
        }
    }

    private func planCambiado() {
        actualizarPlan()
        publicarPlanSiCambia()
        reprogramarAvisos()
    }

    /// Rehace el plan activo con lo hecho en las dos últimas semanas, las salidas y la forma de hoy.
    func actualizarPlan() {
        let hoy = reloj.date
        let calendario = Calendar.current
        let desde = calendario.date(byAdding: .day, value: -60, to: hoy) ?? hoy
        let contexto = contenedor.mainContext
        let sesiones = ((try? RepositorioSesiones(context: contexto).entre(desde, y: hoy)) ?? []).map {
            (fecha: $0.fecha, nombre: $0.nombre, entrenoID: $0.entrenoID, esfuerzo: $0.esfuerzo)
        }
        let salidas = ((try? RepositorioSalidas(context: contexto).todas()) ?? []).filter { $0.fecha >= desde }.map {
            SituacionPlan.Salida(fecha: $0.fecha, segundos: $0.duracionSegundos, tss: $0.tss ?? 0)
        }
        let situacion = SituacionPlan.desde(hoy: hoy, tsb: forma.last?.tsb, sesiones: sesiones, salidas: salidas)
        planActivo = PlanActivo.elegir(
            inicioInvierno: preferencias.inicioPlan, movidas: preferencias.sesionesMovidas,
            inicioMotor: preferencias.inicioMotor, hoy: hoy, situacion: situacion)
        diaDelPlan = hoy
        if !esTemporal { programarMedianoche() }
    }

    /// Último resultado de mandar el plan al calendario de intervals.icu (para Ajustes).
    private(set) var estadoPlanCalendario: String?

    private static func mensajePlan(_ error: ErrorSubida) -> String {
        switch error {
        case .sinRed, .servidor:
            "No se pudo mandar el plan a intervals.icu ahora. Se reintenta solo en unas horas."
        case .claveIncorrecta:
            "intervals.icu no acepta la clave. Cópiala de nuevo aquí arriba."
        case .rechazada(let codigo, let texto):
            "intervals.icu no acepta el plan (\(codigo)): \(texto.prefix(120))"
        case .noConectado:
            "Conecta intervals.icu para mandar el plan."
        }
    }

    /// Activa o desactiva mandar el plan al calendario de intervals.icu.
    func cambiarPlanAlCalendario(_ activo: Bool) {
        preferencias.planAlCalendario = activo
        preferencias.firmaPlanCalendario = nil
        estadoPlanCalendario = nil
        publicarPlanSiCambia()
    }

    /// Manda los próximos 7 días del plan a intervals.icu si está activado y han cambiado desde la
    /// última vez (cambian al entrar sesiones nuevas en la ventana). Se llama al abrir, cada 6 horas y al
    /// cambiar el plan.
    func publicarPlanSiCambia() {
        guard preferencias.planAlCalendario, !esTemporal, let plan = planActivo,
            let clave = Llavero.leer(cuenta: Self.cuentaIntervals), !clave.isEmpty
        else { return }
        let eventos = plan.eventos(desde: reloj.date)
        let firma = EventoPlan.firma(eventos)
        guard firma != preferencias.firmaPlanCalendario else { return }
        let desde = reloj.date
        let log = self.log
        Task { [weak self] in
            do {
                let n = try await ConectorIntervals(clave: clave).publicarPlan(
                    eventos, planID: TrainingPlan.winter.id, desde: desde)
                self?.preferencias.firmaPlanCalendario = firma
                self?.estadoPlanCalendario =
                    n == 0
                    ? "Sin sesiones en los próximos 7 días." : "Próximos 7 días en intervals.icu: \(n) sesiones."
                log.notice("Plan en intervals.icu: \(n) sesiones")
            } catch let error as ErrorSubida {
                self?.estadoPlanCalendario = Self.mensajePlan(error)
                log.error("No se pudo mandar el plan: \(String(describing: error), privacy: .public)")
            } catch {
                log.error("No se pudo mandar el plan: \(String(describing: error), privacy: .public)")
            }
        }
    }

    // MARK: Rodaje

    /// Prepara una sesión (con entreno o rodaje libre). Se empieza desde la pantalla de rodaje.
    /// Prepara un rodaje: un entreno, una ruta (o puerto) en SIM, o rodaje libre si no hay ninguno.
    func prepararRodaje(_ workout: Workout?, ruta: Ruta? = nil, nombre: String? = nil) {
        if let actual = rodaje, actual.fase == .rodando { return }
        let perfil = try? RepositorioPerfil(context: contenedor.mainContext).perfil()
        let preferencias = self.preferencias
        let desarrollo = (try? RepositorioBicis(context: contenedor.mainContext).activa())?.desarrollo
        let marchas = desarrollo?.marchas ?? MarchasVirtuales(.default)
        let fisica = FisicaRodaje(
            modelo: .para(desarrollo?.tipo ?? .road, pesoCiclistaKg: perfil?.pesoKg ?? 75),
            estrategia: preferencias.estrategiaMarchas,
            relacionRodillo: Double(marchas.platos[0]) / Double(max(preferencias.pinonRodillo, 1)),
            circunferencia: marchas.circunferencia)
        rodaje = RodajeEnCurso(
            workout: workout, ftp: perfil?.ftp ?? 185, fcMax: perfil?.fcMax,
            limitesPotencia: perfil?.limitesZonasPotencia ?? [0.55, 0.75, 0.90, 1.05, 1.20, 1.50],
            limitesPulso: perfil?.limitesZonasPulso ?? [0.60, 0.70, 0.80, 0.90], marchas: marchas, fisica: fisica,
            modoLibre: preferencias.modoLibre, ruta: ruta, nombre: nombre,
            carpeta: carpetaSesiones, reloj: reloj,
            aplicar: { [weak self] objetivo in
                switch objetivo {
                case .vatios(let w): self?.hub.apply(.targetPower(watts: w))
                case .llano: self?.hub.apply(.flat)
                case .simulacion(let p): self?.hub.apply(.simulation(p))
                }
            },
            sonar: { s in if preferencias.sonidos { Sonidos.reproducir(s) } })
    }

    /// Guarda la sesión terminada en Historial y la pone en cola para intervals.icu.
    func guardarRodaje(esfuerzo: Int? = nil, notas: String = "") {
        guard let rodaje, case .terminada(let resumen) = rodaje.fase else { return }
        do {
            let archivo = try rodaje.cerrarArchivo()
            let sesion = try RepositorioSesiones(context: contenedor.mainContext).guardarTerminada(
                nombre: rodaje.nombre, inicio: rodaje.inicio ?? .now, resumen: resumen, ftp: rodaje.ftp,
                archivo: archivo.lastPathComponent, comoVenias: rodaje.comoVienes, esfuerzo: esfuerzo, notas: notas,
                entrenoID: rodaje.workout?.id)
            log.notice("Sesión guardada: «\(rodaje.nombre, privacy: .public)»")
            actualizarForma()
            publicarPlanSiCambia()
            reprogramarAvisos()
            if !esTemporal { subir(sesion) }
        } catch {
            log.error("No se pudo guardar la sesión: \(String(describing: error), privacy: .public)")
        }
        self.rodaje = nil
    }

    /// Cambia el FTP del perfil (tras confirmar el resultado de un test). Las sesiones ya hechas
    /// conservan el FTP con el que se hicieron.
    func usarFTP(_ ftp: Int) {
        do {
            let repo = RepositorioPerfil(context: contenedor.mainContext)
            let perfil = try repo.perfil()
            let antes = perfil.ftp
            perfil.ftp = ftp
            perfil.actualizado = reloj.date
            try repo.guardar()
            log.notice("FTP: \(antes) → \(ftp) W")
        } catch {
            log.error("No se pudo guardar el FTP: \(String(describing: error), privacy: .public)")
        }
    }

    /// `-entrenarDemo <segundos>`: un entreno corto de punta a punta, solo, en modo demo.
    private func entrenarDemo(_ segundos: Double) {
        let prueba = Workout(
            id: "prueba-demo", name: "Prueba de rodaje", category: .threshold, summary: "Entreno corto para probar.",
            steps: [.steady(seconds: 8, power: 0.5), .steady(seconds: 8, power: 1.0), .steady(seconds: 8, power: 0.6)])
        reloj.schedule(after: 2) { [weak self] in
            guard let self else { return }
            self.prepararRodaje(prueba)
            self.rodaje?.empezar(comoVienes: .bien)
            self.reloj.schedule(after: segundos) { [weak self] in
                guard let self, let rodaje = self.rodaje else { return }
                rodaje.terminar()
                if case .terminada(let r) = rodaje.fase {
                    self.log.notice(
                        "Entreno demo terminado: \(r.segundos) s, media \(r.potenciaMedia ?? 0) W, TSS \(Formato.decimal(r.tss ?? 0, cifras: 1), privacy: .public)"
                    )
                }
                self.guardarRodaje(esfuerzo: 6, notas: "Prueba automática.")
                let n = (try? RepositorioSesiones(context: self.contenedor.mainContext).ultimas(5).count) ?? 0
                self.log.notice("Sesiones en Historial: \(n)")
            }
        }
    }

    /// «Cansado» y aceptas la versión suave: cambia el entreno preparado y empieza.
    func empezarVersionSuave(_ oferta: OfertaCansado) {
        guard let suave = Workout.library.first(where: { $0.id == oferta.alternativa }) else { return }
        prepararRodaje(suave)
        rodaje?.empezar(comoVienes: .cansado)
        log.notice("Vienes cansado: cambia a «\(suave.name, privacy: .public)»")
    }

    func descartarRodaje() {
        rodaje?.descartar()
        rodaje = nil
    }

    // MARK: Subidas

    /// Rehace la cola con la clave de intervals.icu y la procesa ahora y cada 5 minutos.
    func configurarCola(clave: String?) {
        intervalsConectado = !(clave ?? "").isEmpty
        cola = ColaSubidas(
            context: contenedor.mainContext, carpetaSesiones: carpetaSesiones,
            conectores: [ConectorIntervals(clave: clave), ConectorDesactivado.strava, ConectorDesactivado.garmin],
            reloj: reloj)
        ticCola?.cancel()
        procesarColaYProgramar()
        ticSalidas?.cancel()
        sincronizarSalidasYProgramar(clave: clave)
    }

    // MARK: Avisos

    /// Activa o desactiva el aviso diario (pide permiso la primera vez).
    func cambiarAvisoDiario(_ activo: Bool) {
        Task {
            if activo, !(await Notificaciones.pedirPermiso()) {
                avisosDenegados = true
                return
            }
            avisosDenegados = false
            preferencias.avisoDiario = activo
            reprogramarAvisos()
        }
    }

    func cambiarResumenSemanal(_ activo: Bool) {
        Task {
            if activo, !(await Notificaciones.pedirPermiso()) {
                avisosDenegados = true
                return
            }
            avisosDenegados = false
            preferencias.resumenSemanal = activo
            reprogramarAvisos()
        }
    }

    func cambiarHoraAviso(minutos: Int) {
        preferencias.minutoAviso = (minutos + 24 * 60) % (24 * 60)
        reprogramarAvisos()
    }

    /// Vuelve a programar los avisos (próximos 7 días y el resumen del domingo) con lo que hay ahora.
    func reprogramarAvisos() {
        guard !esTemporal else { return }
        let ahora = reloj.date
        var avisos: [AvisoProgramado] = []
        let ftp = (try? RepositorioPerfil(context: contenedor.mainContext).perfil().ftp) ?? 185
        if preferencias.avisoDiario, let plan = planActivo {
            avisos += AvisosPlan.diarios(
                plan: plan, desde: ahora, hora: preferencias.minutoAviso / 60, minuto: preferencias.minutoAviso % 60,
                ftp: ftp)
        }
        if preferencias.resumenSemanal {
            let lunes = TrainingPlan.monday(onOrBefore: ahora)
            let hechas = (try? RepositorioSesiones(context: contenedor.mainContext).entre(lunes, y: ahora)) ?? []
            let semana = planActivo?.semana(en: ahora)
            let siguiente = Calendar.current.date(byAdding: .day, value: 7, to: ahora).flatMap {
                planActivo?.semana(en: $0)
            }
            if let resumen = AvisosPlan.resumenSemanal(
                ahora: ahora, hechas: hechas.count, previstas: semana?.sesiones.filter { $0.workout != nil }.count ?? 0,
                tss: hechas.compactMap(\.tss).reduce(0, +), forma: forma.last?.forma,
                siguiente: siguiente.map { "Semana \($0.numero) · \($0.titulo)" })
            {
                avisos.append(resumen)
            }
        }
        Task { await Notificaciones.programar(avisos) }
    }

    // MARK: Carga y forma

    /// Días de salidas que se traen de intervals.icu: un año basta para que la CTL (42 días) no dependa
    /// de lo que hubo antes.
    static let diasSalidas = 365

    /// Recalcula la forma de los últimos 42 días con todo lo que hay en la app.
    func actualizarForma() {
        forma = serieForma(dias: 42)
        actualizarPlan()
    }

    /// Forma (CTL, ATL, TSB) de los últimos `dias` días hasta hoy, con las sesiones de la app y las salidas de fuera.
    func serieForma(dias: Int) -> [DiaForma] {
        let calendario = Calendar.current
        let hoy = reloj.date
        guard let desde = calendario.date(byAdding: .day, value: -Self.diasSalidas, to: hoy),
            let mostrar = calendario.date(byAdding: .day, value: -(dias - 1), to: hoy)
        else { return [] }
        do {
            let cargas = try RepositorioSalidas(context: contenedor.mainContext).cargas(desde: desde)
            return CargaForma.serie(cargas: cargas, desde: mostrar, hasta: hoy, calendario: calendario)
        } catch {
            log.error("No se pudo calcular la forma: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    /// Trae las salidas de fuera de intervals.icu (al abrir y cada 6 horas) y recalcula la forma.
    private func sincronizarSalidasYProgramar(clave: String?) {
        guard let clave, !clave.isEmpty, !esTemporal else { return }
        let hasta = reloj.date
        guard let desde = Calendar.current.date(byAdding: .day, value: -Self.diasSalidas, to: hasta) else { return }
        let conector = ConectorIntervals(clave: clave)
        let log = self.log
        Task { [weak self] in
            do {
                let actividades = try await conector.actividades(desde: desde, hasta: hasta)
                guard let self else { return }
                try RepositorioSalidas(context: self.contenedor.mainContext)
                    .sincronizar(actividades, desde: desde, hasta: hasta)
                self.salidasSincronizadas = self.reloj.date
                self.actualizarForma()
                // Con el plan ya rehecho (al abrir, aún no lo estaba cuando se intentó abajo).
                self.publicarPlanSiCambia()
                log.notice("Salidas de intervals.icu: \(actividades.count) actividades leídas")
            } catch {
                log.error("No se pudieron traer las salidas: \(String(describing: error), privacy: .public)")
            }
        }
        publicarPlanSiCambia()
        ticSalidas = reloj.schedule(after: 6 * 3600) { [weak self] in
            self?.sincronizarSalidasYProgramar(clave: clave)
        }
    }

    private func procesarColaYProgramar() {
        let cola = self.cola
        Task { await cola.procesar() }
        ticCola = reloj.schedule(after: 300) { [weak self] in self?.procesarColaYProgramar() }
    }

    /// Guarda la clave en el Llavero si intervals.icu la acepta. Devuelve el nombre del atleta.
    func conectarIntervals(clave: String) async throws -> String {
        let limpia = clave.trimmingCharacters(in: .whitespacesAndNewlines)
        let nombre = try await ConectorIntervals(clave: limpia).comprobar()
        Llavero.guardar(limpia, cuenta: Self.cuentaIntervals)
        try? cola.reintentarTodo()
        configurarCola(clave: limpia)
        return nombre
    }

    func desconectarIntervals() {
        Llavero.borrar(cuenta: Self.cuentaIntervals)
        configurarCola(clave: nil)
    }

    /// Pone una sesión en cola y lo intenta ya.
    func subir(_ sesion: Sesion) {
        try? cola.encolar(sesion)
        try? cola.reintentarTodo()
        let cola = self.cola
        Task { await cola.procesar() }
    }

    // MARK: Sesiones a medias

    func buscarSesionesAMedias() {
        sesionesAMedias = (try? GrabadorSesion.aMedias(en: carpetaSesiones)) ?? []
        for s in sesionesAMedias {
            log.notice("Sesión a medias: «\(s.cabecera.nombre, privacy: .public)» con \(s.muestras.count) s")
        }
    }

    /// La cierra tal cual (el resumen y el Historial llegan con F3.8).
    func conservar(_ sesion: SesionGrabada) {
        do {
            try GrabadorSesion(continuando: sesion.url).terminar(en: .now)
        } catch {
            log.error("No se pudo cerrar la sesión: \(String(describing: error), privacy: .public)")
        }
        buscarSesionesAMedias()
    }

    func descartar(_ sesion: SesionGrabada) {
        try? FileManager.default.removeItem(at: sesion.url)
        buscarSesionesAMedias()
    }

    private static func carpetaSesiones(temporal: Bool) -> URL {
        if temporal {
            return FileManager.default.temporaryDirectory.appendingPathComponent("Sesiones", isDirectory: true)
        }
        let base =
            (try? FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Sesiones", isDirectory: true)
    }

    /// Cambia entre dispositivos simulados y Bluetooth real (Ajustes → Modo demo).
    func cambiarModoDemo(_ activo: Bool) {
        preferencias.modoDemo = activo
        prepararDispositivos(demo: activo)
    }

    /// Tecla pulsada en modo demo. Devuelve `true` si era un botón de los mandos.
    /// `X` bloquea el Click izquierdo simulado (para ver al vigilante reconectarlo).
    func teclaDemo(_ tecla: String) -> Bool {
        guard let simulados else { return false }
        if tecla.lowercased() == "x" {
            log.notice("Demo: bloqueo el Click izquierdo simulado")
            simulados.left.simulateBlock()
            return true
        }
        guard let boton = SimKeyMap.button(for: tecla) else { return false }
        simulados.press(boton)
        return true
    }

    private func prepararDispositivos(demo: Bool) {
        hub.stop()
        let nuevo: DeviceHub
        if demo {
            log.notice("Dispositivos simulados (teclado: + − A B Y Z y flechas)")
            let perfil = try? RepositorioPerfil(context: contenedor.mainContext).perfil()
            let sim = SimDeviceProvider(
                clock: reloj, ftp: Double(perfil?.ftp ?? 185), maxHeartRate: Double(perfil?.fcMax ?? 185))
            nuevo = DeviceHub(provider: sim, memory: InMemoryDeviceMemory(sim.allRemembered), clock: reloj)
            simulados = sim
        } else {
            log.notice("Dispositivos reales por Bluetooth")
            nuevo = DeviceHub(
                provider: BluetoothDeviceProvider(), memory: SwiftDataDeviceMemory(context: contenedor.mainContext),
                clock: reloj)
            simulados = nil
        }
        let log = self.log
        let preferencias = self.preferencias
        nuevo.onButtonPress = { [weak self] botones in
            let acciones = preferencias.mapaBotones.acciones(para: botones)
            let nombres = acciones.map(\.nombre)
            log.notice(
                "Botón: \(botones.names.joined(separator: " + "), privacy: .public) → \(nombres.isEmpty ? "sin acción" : nombres.joined(separator: ", "), privacy: .public)"
            )
            for accion in acciones { self?.rodaje?.accion(accion) }
        }
        nuevo.onTrainerAvailabilityChanged = { [weak self] disponible in
            log.notice("Rodillo \(disponible ? "disponible" : "perdido", privacy: .public)")
            self?.rodaje?.rodillo(disponible: disponible)
        }
        nuevo.onDatosRodillo = { [weak self] in self?.rodaje?.datos($0) }
        nuevo.onPulso = { [weak self] in self?.rodaje?.pulso($0) }
        nuevo.start()
        hub = nuevo
        let ftp = (try? RepositorioPerfil(context: contenedor.mainContext).perfil().ftp) ?? 185
        entrenoDeEjemplo.parar()
        // Solo el rodillo simulado sigue los objetivos del entreno de ejemplo.
        entrenoDeEjemplo = EntrenoDeEjemplo(ftp: ftp, reloj: reloj) { [weak nuevo] objetivo in
            if demo { nuevo?.apply(objetivo) }
        }
    }

    private static func abrirPreferencias(temporal: Bool, opciones: OpcionesArranque) -> Preferencias {
        guard temporal else { return Preferencias() }
        let nombre = "app.sommet.temporal"
        let defaults = UserDefaults(suiteName: nombre) ?? .standard
        defaults.removePersistentDomain(forName: nombre)
        let preferencias = Preferencias(defaults: defaults)
        preferencias.primeraConfiguracionHecha = !opciones.forzarPrimeraConfiguracion
        return preferencias
    }

    private static func abrirAlmacen(enMemoria: Bool) -> ModelContainer {
        let log = Registro.logger(.app)
        do {
            return try Almacen.contenedor(enMemoria: enMemoria)
        } catch {
            // No debería pasar; si pasa, la app sigue funcionando sin guardar y lo deja en el log.
            log.fault("No se pudo abrir el almacén: \(String(describing: error), privacy: .public). Sigo en memoria.")
            do {
                return try Almacen.contenedor(enMemoria: true)
            } catch {
                fatalError("No se pudo crear ni un almacén en memoria: \(error)")
            }
        }
    }
}

/// Proveedor vacío (modo captura: los dispositivos los lleva `BluetoothCapture`).
@MainActor
private final class SinDispositivos: DeviceProvider {
    var onDiscovered: (@MainActor (DiscoveredDevice) -> Void)?
    func startScan() {}
    func stopScan() {}
    func device(id: UUID, name: String, kind: DeviceKind) -> (any Device)? { nil }
}
