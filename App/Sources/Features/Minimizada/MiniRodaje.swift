import SommetDesign
import SommetKit
import SwiftUI

/// Formatos de la vista minimizada que se prueban en F2.8.
enum FormatoMini {
    /// Ventana pequeña siempre encima (Mac) o imagen en imagen (iPad/iPhone): 16:9.
    case flotante
    /// Tira fina.
    case barra
}

/// Lo esencial del rodaje en poco sitio: potencia y objetivo, cadencia, pulso, lo que queda
/// del tramo y el perfil. La única señal es la barra de «ahora» del perfil.
/// Enseña la sesión en marcha si la hay; si no, el entreno de ejemplo.
struct MiniRodaje: View {
    @Environment(Entorno.self) private var entorno
    let formato: FormatoMini

    struct Fuente {
        var objetivo: Int?
        var tramo: String
        var queda: Double
        var barras: PerfilBarras
        /// Cadencia y zona de pulso recomendadas en el tramo (solo con una sesión en marcha).
        var guia: GuiaTramo?
    }

    /// Lo recomendado ahora: «154 W · 85–95 rpm · Z2 · 112–130 ppm» (vatios con los ajustes de ±5 %).
    static func recomendado(objetivo: Int?, guia: GuiaTramo?) -> String? {
        var partes: [String] = []
        if let objetivo { partes.append("\(objetivo) W") }
        if let guia {
            partes.append(CadenceGuide.text(guia.rangoCadencia))
            if let pulso = guia.textoPulso { partes.append(pulso) }
        }
        return partes.isEmpty ? nil : partes.joined(separator: " · ")
    }

    private var fuente: Fuente {
        if let r = entorno.rodaje, r.fase == .rodando || r.fase == .preparada {
            let s = r.sesion
            var objetivo: Int?
            if case .vatios(let w) = s.objetivoActual { objetivo = w }
            let total = r.workout?.segments.count ?? 0
            let tramo = s.progreso.map { "\($0.segment.id + 1)/\(total) · \($0.segment.summary)" } ?? r.nombre
            let barras =
                r.workout.map {
                    PerfilBarras(
                        tramos: $0.tramos, barras: 48, posicion: min(s.tiempoEntreno, Double($0.durationSeconds)))
                } ?? PerfilBarras(tramos: [], barras: 0)
            let queda =
                r.fase == .preparada
                ? Double(r.workout?.durationSeconds ?? 0)
                : s.progreso?.secondsLeftInSegment ?? s.motor.tiempoActivo
            // Antes de empezar, lo que pide el primer tramo.
            let guia = s.guia ?? r.workout?.segments.first.map { s.guia($0) }
            if r.fase == .preparada { objetivo = guia?.vatiosInicio }
            return Fuente(objetivo: objetivo, tramo: tramo, queda: queda, barras: barras, guia: guia)
        }
        let e = entorno.entrenoDeEjemplo
        let tramo = e.posicion.indice.map { "Tramo \($0 + 1)/\(e.tramos.count) · ejemplo" } ?? "Terminado"
        return Fuente(objetivo: e.objetivo, tramo: tramo, queda: e.posicion.quedaEnTramo, barras: e.barras)
    }

    var body: some View {
        let hub = entorno.hub
        let datos = hub.bikeData
        let f = fuente
        Group {
            switch formato {
            case .flotante: flotante(datos: datos, pulso: hub.heartRateBpm, f: f)
            case .barra: barra(datos: datos, pulso: hub.heartRateBpm, f: f)
            }
        }
        .background(Paleta.fondo)
        .onAppear { if entorno.rodaje == nil { entorno.entrenoDeEjemplo.empezar() } }
    }

    private func flotante(datos: IndoorBikeData, pulso: Int?, f: Fuente) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            HStack(spacing: Espacio.e2) {
                Text(f.tramo).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario).lineLimit(1)
                Spacer()
                Text(Formato.duracion(f.queda)).estilo(.dato).foregroundStyle(Paleta.texto)
            }
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e2) {
                CifraProtagonista(Formato.potencia(datos.powerWatts), tamano: 56)
                Spacer()
                VStack(alignment: .trailing, spacing: Espacio.e1) {
                    dato(Formato.cadencia(datos.cadenceRpm))
                    dato(Formato.pulso(pulso))
                }
            }
            if let recomendado = Self.recomendado(objetivo: f.objetivo, guia: f.guia) {
                Text(recomendado).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            PerfilEtapa(f.barras, coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas), compacto: true)
                .frame(height: 22)
        }
        .padding(Espacio.e3)
        .frame(width: 320, height: 180)
    }

    private func barra(datos: IndoorBikeData, pulso: Int?, f: Fuente) -> some View {
        let ideal = PanelRodaje.Barra(objetivo: f.objetivo, guia: f.guia)
        return HStack(spacing: Espacio.e4) {
            if let r = entorno.rodaje { BotonMarcha(rodaje: r) }
            dato(Formato.potencia(datos.powerWatts).valor, ideal.potencia)
            dato(Formato.cadencia(datos.cadenceRpm).valor, ideal.cadencia)
            dato(Formato.pulso(pulso).valor, ideal.pulso)
            Text(Formato.duracion(f.queda)).estilo(.dato).foregroundStyle(Paleta.texto)
            PerfilEtapa(f.barras, coloreado: .zonasPotencia(limites: Ejemplos.limitesZonas), compacto: true)
                .frame(height: 18)
        }
        .padding(.horizontal, Espacio.e4)
        .frame(height: 44)
        .frame(minWidth: 560)
    }

    private func dato(_ valor: String, _ unidad: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Espacio.e1) {
            Text(valor).estilo(.dato).foregroundStyle(Paleta.texto)
            Text(unidad).estilo(.unidad).foregroundStyle(Paleta.textoSecundario)
        }
        .fixedSize()
    }

    private func dato(_ m: Medida) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Espacio.e1) {
            Text(m.valor).estilo(.dato).foregroundStyle(Paleta.texto)
            Text(m.unidad).estilo(.unidad).foregroundStyle(Paleta.textoSecundario)
        }
    }
}

/// Barra fina: empezar la sesión preparada, o pausarla y seguir (como el botón A del mando).
/// Terminar se hace en el rodaje, para no cerrar una sesión de un toque sin querer.
private struct BotonMarcha: View {
    let rodaje: RodajeEnCurso

    var body: some View {
        if let texto {
            Button {
                if rodaje.fase == .preparada { rodaje.empezar() } else { rodaje.accion(.pausa) }
            } label: {
                Text(texto).estilo(.etiqueta).foregroundStyle(Paleta.texto)
                    .padding(.horizontal, Espacio.e2)
                    .padding(.vertical, Espacio.e1)
                    .overlay(Rectangle().stroke(Paleta.texto, lineWidth: Grosor.filete))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
    }

    private var texto: String? {
        switch rodaje.fase {
        case .preparada: "Empezar"
        case .rodando: rodaje.sesion.motor.estado == .rodando ? "Pausa" : "Seguir"
        case .terminada: nil
        }
    }
}
