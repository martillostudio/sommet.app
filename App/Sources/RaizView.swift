import SommetDesign
import SwiftUI

/// Vista raíz. Por ahora, una ventana vacía con el fondo de marca;
/// la navegación (Hoy, Entrenar, Plan, Historial, Ajustes) llega en F2.7.
struct RaizView: View {
    /// En modo demo, las teclas hacen de botones de los mandos.
    var tecla: ((String) -> Bool)?

    var body: some View {
        Rectangle()
            .fill(Paleta.fondo)
            .ignoresSafeArea()
            #if os(macOS)
                .frame(minWidth: 640, minHeight: 420)
            #endif
            .focusable(tecla != nil)
            .focusEffectDisabled()
            .onKeyPress { press in
                guard let tecla else { return .ignored }
                return tecla(Self.texto(de: press.key)) ? .handled : .ignored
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

#Preview {
    RaizView()
}
