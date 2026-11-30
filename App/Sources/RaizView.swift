import SommetDesign
import SwiftUI

/// Vista raíz. En F2.0 es una ventana vacía con el fondo de marca;
/// la navegación (Hoy, Entrenar, Plan, Historial, Ajustes) llega en F2.7.
struct RaizView: View {
    var body: some View {
        Paleta.fondo.color
            .ignoresSafeArea()
            #if os(macOS)
                .frame(minWidth: 640, minHeight: 420)
            #endif
    }
}

#Preview {
    RaizView()
}
