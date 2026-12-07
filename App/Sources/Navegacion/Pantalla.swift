import SommetDesign
import SommetKit
import SwiftUI

/// Marco común de las pantallas: título, indicador de dispositivos siempre visible y contenido.
struct Pantalla<Contenido: View>: View {
    let titulo: String
    let contenido: Contenido
    @Environment(\.desplazable) private var desplazable
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var clase
        private var margen: CGFloat { clase == .compact ? Espacio.e4 : Espacio.e8 }
    #else
        private let margen = Espacio.e8
    #endif

    init(_ titulo: String, @ViewBuilder contenido: () -> Contenido) {
        self.titulo = titulo
        self.contenido = contenido()
    }

    var body: some View {
        let cuerpo = VStack(alignment: .leading, spacing: Espacio.e8) {
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e4) {
                Text(titulo).estilo(.titulo).foregroundStyle(Paleta.texto).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                IndicadorDispositivos()
            }
            contenido
        }
        .padding(margen)
        .frame(maxWidth: .infinity, alignment: .topLeading)

        Group {
            if desplazable {
                ScrollView { cuerpo }
            } else {
                cuerpo
            }
        }
        .background(Paleta.fondo)
    }
}

/// Rodillo, mandos y banda con su batería. Siempre visible arriba de cada pantalla.
struct IndicadorDispositivos: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        // En estrecho (iPhone en vertical), sin baterías: el color del icono ya dice si está conectado.
        ViewThatFits(in: .horizontal) {
            fila(conBateria: true)
            fila(conBateria: false)
        }
    }

    private func fila(conBateria: Bool) -> some View {
        let dispositivos = entorno.hub.devices
        return HStack(spacing: Espacio.e4) {
            if entorno.modoDemo {
                Text("Demo").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            }
            if dispositivos.isEmpty {
                Text("Sin dispositivos").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            }
            ForEach(dispositivos) { d in
                HStack(spacing: Espacio.e1) {
                    IconoView(icono(d.kind), tamano: 18)
                    if conBateria, let b = d.batteryPercent {
                        Text(Formato.porcentaje(Double(b) / 100).texto).estilo(.unidad).fixedSize()
                    }
                }
                .foregroundStyle(d.status == .connected ? Paleta.texto : Paleta.textoTerciario)
                .help("\(d.name): \(d.status.displayName)")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(d.name), \(d.status.displayName)"))
            }
        }
    }

    private func icono(_ kind: DeviceKind) -> Icono {
        switch kind {
        case .trainer: .rodillo
        case .controller: .mando
        case .heartRate: .pulsometro
        case .other: .bluetooth
        }
    }
}

/// En modo demo, el teclado hace de mandos.
struct TeclasDemo: ViewModifier {
    @Environment(Entorno.self) private var entorno

    func body(content: Content) -> some View {
        content
            .focusable(entorno.modoDemo)
            .focusEffectDisabled()
            .onKeyPress { press in
                guard entorno.modoDemo else { return .ignored }
                return entorno.teclaDemo(Self.texto(de: press.key)) ? .handled : .ignored
            }
    }

    private static func texto(de key: KeyEquivalent) -> String {
        switch key {
        case .upArrow: "↑"
        case .downArrow: "↓"
        case .leftArrow: "←"
        case .rightArrow: "→"
        default: String(key.character)
        }
    }
}

extension View {
    func teclasDemo() -> some View { modifier(TeclasDemo()) }
}
