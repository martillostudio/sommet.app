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
    /// Dónde se graban las muestras de cada sesión (un archivo por sesión).
    @ObservationIgnored let carpetaSesiones: URL
    /// Sesiones que se quedaron a medias (la app se cerró rodando): se ofrecen al abrir.
    private(set) var sesionesAMedias: [SesionGrabada] = []
    /// Cola de subidas a intervals.icu (y a Strava o Garmin cuando se puedan usar).
    @ObservationIgnored private(set) var cola: ColaSubidas
    /// Si hay clave de intervals.icu guardada (nunca en modo demo ni en las capturas).
    private(set) var intervalsConectado = false
    @ObservationIgnored private var ticCola: (any ScheduledTask)?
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

        buscarSesionesAMedias()
        if let carpeta = opciones.carpetaImportarTaylor { importarTaylorAlAbrir(carpeta) }
        configurarCola(clave: temporal ? nil : Llavero.leer(cuenta: Self.cuentaIntervals))

        if opciones.modoCaptura {
            log.notice("Arranque en modo captura")
            let captura = BluetoothCapture()
            captura.start()
            self.captura = captura
            return
        }
        prepararDispositivos(demo: opciones.modoDemo || opciones.carpetaCapturas != nil || preferencias.modoDemo)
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
        nuevo.onButtonPress = { botones in
            let acciones = preferencias.mapaBotones.acciones(para: botones).map(\.nombre)
            log.notice(
                "Botón: \(botones.names.joined(separator: " + "), privacy: .public) → \(acciones.isEmpty ? "sin acción" : acciones.joined(separator: ", "), privacy: .public)"
            )
        }
        nuevo.onTrainerAvailabilityChanged = {
            log.notice("Rodillo \($0 ? "disponible" : "perdido", privacy: .public)")
        }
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
