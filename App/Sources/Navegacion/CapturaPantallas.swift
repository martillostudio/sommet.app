import CoreGraphics
import Foundation
import ImageIO
import SommetData
import SommetDesign
import SommetKit
import SwiftUI
import os

/// `-capturarPantallas <carpeta>` (relativa: dentro del contenedor de la app): dibuja cada pantalla fuera de la ventana, de día y de noche,
/// la guarda en PNG y cierra la app. Sirve para revisar el diseño sin abrir nada a mano.
@MainActor
enum CapturaPantallas {
    static func guardar(en carpeta: String, entorno: Entorno) {
        let log = Registro.logger(.app)
        // Con App Sandbox solo se puede escribir en el contenedor: una ruta relativa va a su carpeta temporal.
        let url =
            carpeta.hasPrefix("/")
            ? URL(fileURLWithPath: carpeta, isDirectory: true)
            : FileManager.default.temporaryDirectory.appendingPathComponent(carpeta, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // Deja que los simulados se conecten para que salgan en el indicador.
        // Una subida de ejemplo (4 km con rampas del 4 al 9 %) para que Entrenar enseñe una ruta.
        var gpx = "<gpx><trk><name>Subida de ejemplo</name><trkseg>"
        var altitud = 600.0
        for i in 0...160 {
            let pendiente = 4 + 5 * abs(sin(Double(i) / 18))
            gpx += "<trkpt lat=\"\(42.8 + Double(i) * 0.000225)\" lon=\"-1.7\"><ele>\(altitud)</ele></trkpt>"
            altitud += 25 * pendiente / 100
        }
        gpx += "</trkseg></trk></gpx>"
        if entorno.rutas.todas().isEmpty {
            _ = try? entorno.rutas.importar(Data(gpx.utf8), nombreArchivo: "ejemplo.gpx")
        }
        sesionesDeEjemplo(entorno)
        Task { @MainActor in
            entorno.entrenoDeEjemplo.empezar()
            // Sin plan elegido (almacén temporal), la semana 4 del invierno para que Hoy y Plan enseñen algo.
            if entorno.preferencias.inicioPlan == nil { entorno.elegirSemanaDelPlan(4) }
            try? await Task.sleep(for: .seconds(3))
            let pantallas: [(String, AnyView)] = [
                ("hoy", AnyView(HoyView())),
                ("entrenar", AnyView(EntrenarView(pestana: .entrenos))),
                ("entrenar-rutas", AnyView(EntrenarView(pestana: .rutas))),
                ("entrenar-tests", AnyView(EntrenarView(pestana: .tests))),
                ("plan", AnyView(PlanView())),
                ("historial", AnyView(HistorialView())),
                ("ajustes", AnyView(AjustesView())),
                ("rodaje", AnyView(RodajeView().frame(height: 700))),
                ("primera-1", AnyView(PrimeraConfiguracionView(paso: 0))),
                ("primera-2", AnyView(PrimeraConfiguracionView(paso: 1))),
                ("mini-flotante", AnyView(MiniRodaje(formato: .flotante))),
            ]
            var conDetalle = pantallas
            if let primera = try? RepositorioSesiones(context: entorno.contenedor.mainContext).ultimas(1).first {
                conDetalle.append(("historial-detalle", AnyView(SesionDetalle(sesion: primera) {})))
            }
            let todas =
                conDetalle + [
                    ("mini-barra", AnyView(MiniRodaje(formato: .barra).frame(width: 760)))
                ]
            for (nombre, vista) in todas {
                capturar(nombre, vista, ancho: nombre.hasPrefix("mini") ? nil : 1000, en: url, entorno: entorno)
            }
            // Las de cada día en un iPhone en vertical (F5.4).
            for (nombre, vista) in conDetalle
            where ["hoy", "plan", "historial", "historial-detalle", "entrenar", "entrenar-rutas"].contains(nombre) {
                capturar("\(nombre)-estrecho", vista, ancho: 390, en: url, entorno: entorno)
            }
            // El plan de SOMMET (F4.4): como si se hubiera pasado a él esta semana.
            entorno.pasarAlMotor()
            capturar("plan-motor", AnyView(PlanView()), ancho: 1000, en: url, entorno: entorno)
            capturar("hoy-motor", AnyView(HoyView()), ancho: 1000, en: url, entorno: entorno)
            entorno.volverAlInvierno()
            // El rodaje en marcha (Z2 con el rodillo y la banda simulados), ancho y estrecho como un iPhone.
            if let z2 = Workout.library.first(where: { $0.id == "z2-60" }) {
                // Las capturas usan un almacén temporal: se le da una FC máxima para que salgan las zonas de pulso.
                let perfiles = RepositorioPerfil(context: entorno.contenedor.mainContext)
                if let perfil = try? perfiles.perfil(), perfil.fcMax == nil {
                    perfil.fcMax = 185
                    try? perfiles.guardar()
                }
                entorno.prepararRodaje(z2)
                capturar(
                    "mini-barra-preparada", AnyView(MiniRodaje(formato: .barra).frame(width: 900)), ancho: nil,
                    en: url, entorno: entorno)
                entorno.rodaje?.empezar(comoVienes: .bien)
                entorno.rodaje?.accion(.saltarIntervalo)  // el calentamiento es una rampa: mejor un tramo de Z2
                try? await Task.sleep(for: .seconds(4))
                capturar(
                    "rodaje-rodando", AnyView(RodajeView().frame(height: 900)), ancho: 1200, en: url, entorno: entorno)
                capturar(
                    "rodaje-estrecho", AnyView(RodajeView().frame(height: 1400)), ancho: 390, en: url, entorno: entorno)
                capturar(
                    "mini-barra-rodando", AnyView(MiniRodaje(formato: .barra).frame(width: 900)), ancho: nil,
                    en: url, entorno: entorno)
                entorno.descartarRodaje()
            }
            // Rodaje libre (F3.7): preparado y rodando con marchas.
            entorno.prepararRodaje(nil)
            capturar("rodaje-libre", AnyView(RodajeView().frame(height: 700)), ancho: 1000, en: url, entorno: entorno)
            entorno.rodaje?.empezar()
            try? await Task.sleep(for: .seconds(4))
            capturar(
                "rodaje-libre-rodando", AnyView(RodajeView().frame(height: 900)), ancho: 1200, en: url, entorno: entorno
            )
            entorno.descartarRodaje()
            // Puerto en SIM (F5.1/F5.2): preparado y rodando.
            if let puerto = entorno.puertos.first {
                entorno.prepararRodaje(nil, ruta: puerto.ruta, nombre: puerto.titulo)
                capturar(
                    "rodaje-puerto", AnyView(RodajeView().frame(height: 700)), ancho: 1000, en: url, entorno: entorno)
                entorno.rodaje?.empezar()
                try? await Task.sleep(for: .seconds(6))
                capturar(
                    "rodaje-puerto-rodando", AnyView(RodajeView().frame(height: 900)), ancho: 1200, en: url,
                    entorno: entorno)
                entorno.descartarRodaje()
            }
            log.notice("Capturas guardadas en \(url.path, privacy: .public)")
            exit(0)
        }
    }

    /// Sin sesiones (sin la carpeta de taylor-zwift), unas de ejemplo para que Historial enseñe algo: Z2 y
    /// tempo en las últimas 8 semanas, con un cambio de FTP y el pulso bajando poco a poco en el mismo Z2.
    private static func sesionesDeEjemplo(_ entorno: Entorno) {
        let contexto = entorno.contenedor.mainContext
        let repositorio = RepositorioSesiones(context: contexto)
        guard (try? repositorio.ultimas(1).isEmpty) == true else { return }
        let fcMax = 185
        let pulso = [0.60, 0.70, 0.80, 0.90]
        let potencia = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
        for semana in 0..<8 {
            for (dia, nombre) in [(1, "Z2 60'"), (4, "Tempo 3×10'")] {
                let diasAtras = (7 - semana) * 7 + (6 - dia)
                guard let inicio = Calendar.current.date(byAdding: .day, value: -diasAtras, to: .now) else { continue }
                let ftp = semana < 4 ? 180 : 188
                let esTempo = nombre.hasPrefix("Tempo")
                var muestras: [Muestra] = []
                var distancia = 0.0
                for t in 0..<3600 {
                    let enBloque = esTempo && t >= 900 && (t - 900) % 1200 < 600 && t < 900 + 3 * 1200
                    let base = Double(ftp) * (enBloque ? 0.85 : 0.65)
                    let w = base + 12 * sin(Double(t) / 37) + (t < 300 ? -40 : 0)
                    // El mismo esfuerzo cuesta un poco menos de pulso cada semana.
                    let fc = 92 + (w / Double(ftp)) * 70 + Double(t) / 400 - Double(semana) * 1.2
                    let v = 7.5 + w / 120
                    distancia += v
                    muestras.append(
                        Muestra(
                            segundo: t, reloj: Double(t), potencia: Int(w), cadencia: Int(88 + 4 * sin(Double(t) / 53)),
                            velocidad: v * 3.6, distancia: distancia, pulso: Int(fc)))
                }
                let cabecera = CabeceraSesion(id: UUID(), inicio: inicio, nombre: nombre, workoutID: nil, ftp: ftp)
                guard let grabador = try? GrabadorSesion(carpeta: entorno.carpetaSesiones, cabecera: cabecera) else {
                    continue
                }
                try? grabador.anadir(muestras, en: 3600)
                try? grabador.terminar(en: inicio.addingTimeInterval(3600))
                let resumen = ResumenSesion(
                    muestras: muestras, ftp: ftp, fcMax: fcMax, limitesZonasPotencia: potencia, limitesZonasPulso: pulso
                )
                _ = try? repositorio.guardarTerminada(
                    nombre: nombre, inicio: inicio, resumen: resumen, ftp: ftp,
                    archivo: "\(cabecera.id.uuidString).\(GrabadorSesion.extensionArchivo)", comoVenias: nil,
                    esfuerzo: nil, notas: "")
            }
        }
        if let perfil = try? RepositorioPerfil(context: contexto).perfil() {
            perfil.ftp = 188
            perfil.fcMax = perfil.fcMax ?? fcMax
            try? RepositorioPerfil(context: contexto).guardar()
        }
        entorno.actualizarForma()
    }

    private static func capturar(_ nombre: String, _ vista: AnyView, ancho: CGFloat?, en url: URL, entorno: Entorno) {
        let log = Registro.logger(.app)
        for (modo, esquema) in [("dia", ColorScheme.light), ("noche", .dark)] {
            let contenido =
                vista
                .frame(width: ancho)
                .environment(\.desplazable, false)
                .marca(entorno)
                .environment(\.colorScheme, esquema)
            let renderer = ImageRenderer(content: contenido)
            renderer.scale = 2
            guard let imagen = renderer.cgImage,
                let destino = CGImageDestinationCreateWithURL(
                    url.appendingPathComponent("\(nombre)-\(modo).png") as CFURL, "public.png" as CFString, 1,
                    nil)
            else {
                log.error("No se pudo capturar \(nombre, privacy: .public)")
                continue
            }
            CGImageDestinationAddImage(destino, imagen, nil)
            CGImageDestinationFinalize(destino)
        }
    }
}
