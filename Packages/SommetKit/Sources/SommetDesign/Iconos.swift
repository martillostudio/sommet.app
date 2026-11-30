import SwiftUI

/// Iconos de SOMMET: retícula de 24, trazo de 1,5 y puntas rectas.
/// Set inicial sobrio, pendiente de contrastar con el capítulo 05 del manual.
public enum Icono: String, CaseIterable, Sendable {
    case hoy, entrenar, plan, historial, ajustes
    case rodillo, mando, pulsometro, bateria, bluetooth
    case mas, menos, play, pausa

    /// Nombre para mostrar y para la accesibilidad.
    public var nombre: String {
        switch self {
        case .hoy: "Hoy"
        case .entrenar: "Entrenar"
        case .plan: "Plan"
        case .historial: "Historial"
        case .ajustes: "Ajustes"
        case .rodillo: "Rodillo"
        case .mando: "Mando"
        case .pulsometro: "Pulsómetro"
        case .bateria: "Batería"
        case .bluetooth: "Bluetooth"
        case .mas: "Más"
        case .menos: "Menos"
        case .play: "Empezar"
        case .pausa: "Pausa"
        }
    }

    /// Un trazo: puntos unidos por rectas; `cerrado` vuelve al primero.
    public struct Trazo: Sendable {
        public let puntos: [CGPoint]
        public let cerrado: Bool

        init(_ puntos: [(CGFloat, CGFloat)], cerrado: Bool = false) {
            self.puntos = puntos.map { CGPoint(x: $0.0, y: $0.1) }
            self.cerrado = cerrado
        }

        static func rect(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> Trazo {
            Trazo([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], cerrado: true)
        }

        static func linea(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> Trazo {
            Trazo([(x0, y0), (x1, y1)])
        }
    }

    public var trazos: [Trazo] {
        switch self {
        case .hoy:
            [
                .rect(8, 8, 16, 16), .linea(12, 3, 12, 6), .linea(12, 18, 12, 21), .linea(3, 12, 6, 12),
                .linea(18, 12, 21, 12),
            ]
        case .entrenar:
            [
                .linea(4, 20, 20, 20), .linea(6, 20, 6, 15), .linea(10, 20, 10, 10), .linea(14, 20, 14, 13),
                .linea(18, 20, 18, 5),
            ]
        case .plan:
            [.rect(4, 6, 20, 20), .linea(4, 10, 20, 10), .linea(8, 4, 8, 8), .linea(16, 4, 16, 8)]
        case .historial:
            [.rect(4, 4, 20, 20), Trazo([(12, 8), (12, 12), (15.5, 12)])]
        case .ajustes:
            [.linea(4, 8, 20, 8), .linea(4, 16, 20, 16), .linea(9, 5, 9, 11), .linea(15, 13, 15, 19)]
        case .rodillo:
            [.linea(3, 20, 21, 20), .linea(6, 20, 10, 13), .linea(18, 20, 14, 13), .rect(9, 7, 15, 13)]
        case .mando:
            [.rect(4, 7, 20, 17), .linea(9, 10, 9, 14), .linea(7, 12, 11, 12), .rect(14, 11, 16, 13)]
        case .pulsometro:
            [Trazo([(3, 12), (8, 12), (10, 7), (13, 17), (15, 12), (21, 12)])]
        case .bateria:
            [.rect(3, 8, 19, 16), Trazo([(19, 10.5), (21, 10.5), (21, 13.5), (19, 13.5)])]
        case .bluetooth:
            [Trazo([(7, 8), (17, 16), (12, 20), (12, 4), (17, 8), (7, 16)])]
        case .mas:
            [.linea(12, 5, 12, 19), .linea(5, 12, 19, 12)]
        case .menos:
            [.linea(5, 12, 19, 12)]
        case .play:
            [Trazo([(8, 5), (19, 12), (8, 19)], cerrado: true)]
        case .pausa:
            [.linea(9, 5, 9, 19), .linea(15, 5, 15, 19)]
        }
    }
}

/// Dibuja un icono a cualquier tamaño (el trazo escala con él).
public struct IconoView: View {
    let icono: Icono
    let tamano: CGFloat

    public init(_ icono: Icono, tamano: CGFloat = 24) {
        self.icono = icono
        self.tamano = tamano
    }

    public var body: some View {
        let escala = tamano / 24
        Path { path in
            for trazo in icono.trazos {
                guard let primero = trazo.puntos.first else { continue }
                path.move(to: primero.escalado(escala))
                for p in trazo.puntos.dropFirst() { path.addLine(to: p.escalado(escala)) }
                if trazo.cerrado { path.closeSubpath() }
            }
        }
        .stroke(style: StrokeStyle(lineWidth: Grosor.icono * escala, lineCap: .butt, lineJoin: .miter))
        .frame(width: tamano, height: tamano)
        .accessibilityLabel(Text(icono.nombre))
    }
}

extension CGPoint {
    fileprivate func escalado(_ s: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
}
