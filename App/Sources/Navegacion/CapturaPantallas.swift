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
        Task { @MainActor in
            entorno.entrenoDeEjemplo.empezar()
            try? await Task.sleep(for: .seconds(3))
            let pantallas: [(String, AnyView)] = [
                ("hoy", AnyView(HoyView())),
                ("entrenar", AnyView(EntrenarView())),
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
            // El rodaje en marcha (Z2 con el rodillo y la banda simulados), ancho y estrecho como un iPhone.
            if let z2 = Workout.library.first(where: { $0.id == "z2-60" }) {
                // Las capturas usan un almacén temporal: se le da una FC máxima para que salgan las zonas de pulso.
                let perfiles = RepositorioPerfil(context: entorno.contenedor.mainContext)
                if let perfil = try? perfiles.perfil(), perfil.fcMax == nil {
                    perfil.fcMax = 185
                    try? perfiles.guardar()
                }
                entorno.prepararRodaje(z2)
                entorno.rodaje?.empezar(comoVienes: .bien)
                entorno.rodaje?.accion(.saltarIntervalo)  // el calentamiento es una rampa: mejor un tramo de Z2
                try? await Task.sleep(for: .seconds(4))
                capturar(
                    "rodaje-rodando", AnyView(RodajeView().frame(height: 900)), ancho: 1200, en: url, entorno: entorno)
                capturar(
                    "rodaje-estrecho", AnyView(RodajeView().frame(height: 1400)), ancho: 390, en: url, entorno: entorno)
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
            log.notice("Capturas guardadas en \(url.path, privacy: .public)")
            exit(0)
        }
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
