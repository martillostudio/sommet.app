import SwiftUI

/// Una fila de datos que salta de línea cuando no cabe (iPhone en vertical), en vez de aplastarlos.
/// Cada elemento conserva su tamaño ideal; las líneas se alinean arriba.
public struct FilaFlexible: Layout {
    let espacio: CGFloat
    let entreLineas: CGFloat

    public init(espacio: CGFloat = Espacio.e8, entreLineas: CGFloat = Espacio.e4) {
        self.espacio = espacio
        self.entreLineas = entreLineas
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        Self.colocar(
            subviews.map { $0.sizeThatFits(.unspecified) }, ancho: proposal.width, espacio: espacio,
            entreLineas: entreLineas
        ).tamano
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let tamanos = subviews.map { $0.sizeThatFits(.unspecified) }
        let r = Self.colocar(tamanos, ancho: bounds.width, espacio: espacio, entreLineas: entreLineas)
        for (i, s) in subviews.enumerated() {
            let p = r.posiciones[i]
            s.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(tamanos[i]))
        }
    }

    /// Dónde va cada elemento (esquina superior izquierda) y el tamaño total. Sin `ancho`, todo en una fila.
    static func colocar(
        _ tamanos: [CGSize], ancho: CGFloat?, espacio: CGFloat, entreLineas: CGFloat
    ) -> (posiciones: [CGPoint], tamano: CGSize) {
        let limite = ancho ?? .infinity
        var posiciones: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var altoLinea: CGFloat = 0
        var anchoTotal: CGFloat = 0
        for t in tamanos {
            if x > 0, x + t.width > limite {
                y += altoLinea + entreLineas
                x = 0
                altoLinea = 0
            }
            posiciones.append(CGPoint(x: x, y: y))
            anchoTotal = max(anchoTotal, x + t.width)
            x += t.width + espacio
            altoLinea = max(altoLinea, t.height)
        }
        return (posiciones, CGSize(width: anchoTotal, height: tamanos.isEmpty ? 0 : y + altoLinea))
    }
}
