import Foundation
import SommetKit
import SwiftData
import Testing

@testable import SommetData

@MainActor
@Suite("Repositorios")
struct RepositoriosTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Almacen.contenedor(enMemoria: true)
    }

    // MARK: Primera configuración

    @Test("La primera configuración crea perfil (FTP 185 W) y una bici con el 2×12 por defecto")
    func primeraConfiguracion() throws {
        try ConfiguracionInicial.crearSiFalta(en: context)
        let perfil = try RepositorioPerfil(context: context).perfil()
        #expect(perfil.ftp == 185)
        let bici = try #require(try RepositorioBicis(context: context).activa())
        #expect(bici.desarrollo?.platos == [50, 34])
        #expect(bici.desarrollo?.pinones.last == 34)
    }

    @Test("La primera configuración no duplica nada si se repite")
    func idempotente() throws {
        try ConfiguracionInicial.crearSiFalta(en: context)
        try ConfiguracionInicial.crearSiFalta(en: context)
        #expect(try context.fetchCount(FetchDescriptor<Perfil>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Bici>()) == 1)
    }

    // MARK: Perfil

    @Test("El perfil se edita y se guarda")
    func editarPerfil() throws {
        let repo = RepositorioPerfil(context: context)
        let perfil = try repo.perfil()
        perfil.ftp = 210
        perfil.pesoKg = 71.5
        perfil.fcMax = 188
        try repo.guardar()
        let otro = RepositorioPerfil(context: context)
        #expect(try otro.perfil().ftp == 210)
        #expect(try otro.perfil().fcMax == 188)
    }

    @Test("Zonas por defecto: potencia en % del FTP y pulso en % de la FC máxima")
    func zonasPorDefecto() throws {
        let perfil = try RepositorioPerfil(context: context).perfil()
        #expect(perfil.limitesZonasPotencia == [0.55, 0.75, 0.90, 1.05, 1.20, 1.50])
        #expect(perfil.limitesZonasPulso == [0.60, 0.70, 0.80, 0.90])
    }

    // MARK: Bicis

    @Test("Añadir una bici con otro desarrollo y activarla")
    func bicis() throws {
        try ConfiguracionInicial.crearSiFalta(en: context)
        let repo = RepositorioBicis(context: context)
        let grx = try #require(DrivetrainPreset.all.first { $0.id == "grx-1x12" })
        let gravel = try repo.crear(nombre: "Gravel", desarrollo: grx)
        try repo.activar(gravel)
        #expect(try repo.activa()?.nombre == "Gravel")
        #expect(try repo.activa()?.desarrollo?.platos == [40])
        #expect(try repo.todas().filter(\.activa).count == 1)
        #expect(try repo.todas().count == 2)
    }

    @Test("Borrar una bici borra su desarrollo")
    func borrarBici() throws {
        let repo = RepositorioBicis(context: context)
        let bici = try repo.crear(nombre: "Vieja", desarrollo: .default)
        try repo.borrar(bici)
        #expect(try context.fetchCount(FetchDescriptor<Desarrollo>()) == 0)
    }

    // MARK: Sesiones

    func sesion(_ dias: Int, tss: Double = 50) -> Sesion {
        let s = Sesion(fecha: Date(timeIntervalSince1970: 1_800_000_000 + Double(dias) * 86_400))
        s.duracionSegundos = 3600
        s.tss = tss
        return s
    }

    @Test("Guardar sesiones y leer las últimas, de la más reciente a la más antigua")
    func ultimas() throws {
        let repo = RepositorioSesiones(context: context)
        for d in [1, 3, 2, 5, 4] {
            try repo.guardar(sesion: sesion(d, tss: Double(d)))
        }
        let tres = try repo.ultimas(3)
        #expect(tres.map(\.tss) == [5, 4, 3])
        #expect(try repo.ultimas(10).count == 5)
    }

    @Test("Sesiones entre dos fechas")
    func entreFechas() throws {
        let repo = RepositorioSesiones(context: context)
        for d in 0..<10 { try repo.guardar(sesion: sesion(d)) }
        let desde = Date(timeIntervalSince1970: 1_800_000_000 + 3 * 86_400)
        let hasta = Date(timeIntervalSince1970: 1_800_000_000 + 6 * 86_400)
        #expect(try repo.entre(desde, y: hasta).count == 4)
    }

    @Test("Sensaciones, esfuerzo (1–10) y archivo de muestras")
    func datosDeSesion() throws {
        let repo = RepositorioSesiones(context: context)
        let s = sesion(0)
        s.sensaciones = .bien
        s.esfuerzo = 12
        s.archivoMuestras = "Sesiones/abc.muestras"
        try repo.guardar(sesion: s)
        let leida = try #require(try repo.ultimas(1).first)
        #expect(leida.sensaciones == .bien)
        #expect(leida.esfuerzo == 10)  // se recorta al rango 1–10
        #expect(leida.archivoMuestras == "Sesiones/abc.muestras")
    }

    @Test("Estado de subida por conector y lista de pendientes")
    func subidas() throws {
        let repo = RepositorioSesiones(context: context)
        let a = sesion(0)
        let b = sesion(1)
        try repo.guardar(sesion: a)
        try repo.guardar(sesion: b)
        try repo.marcarSubida(a, conector: .intervals, estado: .pendiente)
        try repo.marcarSubida(b, conector: .intervals, estado: .pendiente)
        try repo.marcarSubida(b, conector: .intervals, estado: .subida, idRemoto: "i123")
        try repo.marcarSubida(b, conector: .strava, estado: .error, error: "Sin conexión")

        #expect(a.estadoSubida(.intervals) == .pendiente)
        #expect(b.estadoSubida(.intervals) == .subida)
        #expect(b.estadoSubida(.strava) == .error)
        #expect(b.estadoSubida(.garmin) == nil)
        #expect(b.subidas?.count == 2)
        #expect(try repo.pendientesDeSubir(a: .intervals).map(\.fecha) == [a.fecha])
    }

    @Test("Borrar una sesión borra sus estados de subida")
    func borrarSesion() throws {
        let repo = RepositorioSesiones(context: context)
        let s = sesion(0)
        try repo.guardar(sesion: s)
        try repo.marcarSubida(s, conector: .intervals, estado: .pendiente)
        try repo.borrar(s)
        #expect(try context.fetchCount(FetchDescriptor<SubidaSesion>()) == 0)
    }

    // MARK: Entrenos

    @Test("Entrenos con sus pasos")
    func entrenos() throws {
        let repo = RepositorioEntrenos(context: context)
        let pasos: [WorkoutStep] = [
            .ramp(seconds: 600, from: 0.5, to: 0.75),
            .cadence(seconds: 1200, power: 0.9, rpm: 85),
            .intervals(repeats: 3, onSeconds: 60, onPower: 1.2, offSeconds: 60, offPower: 0.5),
            .freeRide(seconds: 60),
        ]
        try repo.guardar(Entreno(nombre: "Sweet spot 20", pasos: pasos))
        let leido = try #require(try repo.todos().first)
        #expect(leido.pasos == pasos)
        #expect(leido.duracionSegundos == 600 + 1200 + 360 + 60)
        #expect(leido.workout.segments.count == 1 + 1 + 6 + 1)
    }

    @Test("Importar un .zwo lo guarda como entreno")
    func importarZwo() throws {
        let xml = """
            <workout_file><name>Umbral 2×15</name><description>Dos de quince.</description><workout>
            <Warmup Duration="600" PowerLow="0.45" PowerHigh="0.75"/>
            <IntervalsT Repeat="2" OnDuration="900" OffDuration="300" OnPower="0.98" OffPower="0.5"/>
            <Cooldown Duration="600" PowerLow="0.6" PowerHigh="0.4"/>
            </workout></workout_file>
            """
        let repo = RepositorioEntrenos(context: context)
        let e = try repo.importarZwo(Data(xml.utf8), nombreArchivo: "umbral.zwo")
        #expect(e.nombre == "Umbral 2×15")
        #expect(e.origen == "zwo")
        #expect(e.duracionSegundos == 600 + 2 * 1200 + 600)
        #expect(try repo.todos().count == 1)
    }

    @Test("Un .zwo sin nombre toma el del archivo; uno roto no guarda nada")
    func importarZwoRaro() throws {
        let repo = RepositorioEntrenos(context: context)
        let e = try repo.importarZwo(
            Data("<workout_file><workout><SteadyState Duration=\"60\" Power=\"0.6\"/></workout></workout_file>".utf8),
            nombreArchivo: "mi entreno.zwo")
        #expect(e.nombre == "mi entreno")
        #expect(throws: (any Error).self) { try repo.importarZwo(Data("no es xml <".utf8), nombreArchivo: "x.zwo") }
        #expect(try repo.todos().count == 1)
    }

    // MARK: Dispositivos recordados

    @Test("Los dispositivos recordados se guardan en SwiftData")
    func dispositivos() throws {
        let memoria = SwiftDataDeviceMemory(context: context)
        let kickr = RememberedDevice(id: UUID(), name: "KICKR CORE 7A53", kind: .trainer)
        let click = RememberedDevice(id: UUID(), name: "Zwift Click", kind: .controller)
        memoria.save([kickr, click])
        #expect(memoria.load() == [kickr, click])
        memoria.save([click])
        #expect(memoria.load() == [click])
        #expect(try context.fetchCount(FetchDescriptor<DispositivoRecordado>()) == 1)
    }

    @Test("El orden de los dispositivos recordados se conserva")
    func ordenDispositivos() {
        let memoria = SwiftDataDeviceMemory(context: context)
        let lista = (0..<5).map { RememberedDevice(id: UUID(), name: "D\($0)", kind: .controller) }
        memoria.save(lista)
        #expect(memoria.load() == lista)
        memoria.save(lista.reversed())
        #expect(memoria.load() == lista.reversed())
    }
}

@MainActor
@Suite("Repositorios: cambios de bici")
struct RepositorioBicisCambiosTests {
    @Test("Cambiar el desarrollo de una bici sustituye el anterior")
    func cambiarDesarrollo() throws {
        let container = try Almacen.contenedor(enMemoria: true)
        let context = container.mainContext
        let repo = RepositorioBicis(context: context)
        let bici = try repo.crear(nombre: "Carretera", desarrollo: .default)
        try repo.cambiarDesarrollo(bici, a: .grx1x12)
        #expect(bici.desarrollo?.predefinido == "grx-1x12")
        #expect(bici.desarrollo?.platos == [40])
        #expect(try context.fetchCount(FetchDescriptor<Desarrollo>()) == 1)
    }
}

@MainActor
@Suite("Guardar una sesión terminada (F3.8)")
struct GuardarSesionTests {
    @Test("Se guarda con métricas, cómo venías, esfuerzo, notas y archivo; aparece la primera en Historial")
    func guardar() throws {
        let container = try Almacen.contenedor(enMemoria: true)
        let context = container.mainContext
        let muestras = (0..<600).map {
            Muestra(segundo: $0, reloj: Double($0), potencia: 150, cadencia: 88, distancia: Double($0) * 8, pulso: 130)
        }
        let resumen = ResumenSesion(
            muestras: muestras, ftp: 185, fcMax: 185, limitesZonasPotencia: [0.55, 0.75, 0.90, 1.05, 1.20, 1.50],
            limitesZonasPulso: [0.6, 0.7, 0.8, 0.9])
        let repo = RepositorioSesiones(context: context)
        let s = try repo.guardarTerminada(
            nombre: "Sweet spot 2×20", inicio: .now, resumen: resumen, ftp: 185, archivo: "abc.sesion",
            comoVenias: .cansado, esfuerzo: 7, notas: "Piernas pesadas.")
        #expect(s.sensaciones == .mal)
        #expect(s.esfuerzo == 7)
        #expect(s.notas == "Piernas pesadas.")
        #expect(s.archivoMuestras == "abc.sesion")
        #expect(s.potenciaMedia == 150)
        #expect(s.duracionSegundos == 600)
        #expect(try repo.ultimas(1).first?.nombre == "Sweet spot 2×20")
    }

    @Test("«¿Cómo vienes?»: bien, normal o cansado")
    func comoVienes() {
        #expect(ComoVienes.allCases.map(\.nombre) == ["Bien", "Normal", "Cansado"])
        #expect(ComoVienes.bien.sensacion == .bien)
        #expect(ComoVienes.cansado.sensacion == .mal)
    }
}
