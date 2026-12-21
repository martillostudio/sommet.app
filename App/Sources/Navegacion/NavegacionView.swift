import SommetDesign
import SwiftUI

/// Mac e iPad ancho: barra lateral. iPhone (y iPad estrecho): pestañas.
struct NavegacionView: View {
    @Environment(Entorno.self) private var entorno
    @State private var rodajeAbierto = false
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var clase
    #endif

    var body: some View {
        Group {
            #if os(iOS)
                if clase == .compact {
                    pestanas
                } else {
                    dividida
                }
            #else
                dividida
            #endif
        }
        .environment(\.abrirRodaje, AbrirRodaje(abrirRodaje))
        .teclasDemo()
        #if os(iOS)
            .safeAreaInset(edge: .top, spacing: 0) {
                if entorno.rodajeEnBarra {
                    // Tocar la barra vuelve al rodaje; su botón de empezar o pausar va aparte.
                    MiniRodaje(formato: .barra).frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            entorno.rodajeEnBarra = false
                            rodajeAbierto = true
                        }
                        .overlay(alignment: .bottom) { Filete() }
                }
            }
        #endif
        #if os(iOS)
            .fullScreenCover(isPresented: $rodajeAbierto) { RodajeView() }
        #endif
    }

    private var seccion: Binding<Seccion> {
        Binding(get: { entorno.seccion }, set: { entorno.seccion = $0 })
    }

    private var dividida: some View {
        NavigationSplitView {
            BarraLateral(seleccion: seccion)
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } detail: {
            pantalla(entorno.seccion)
        }
    }

    private var pestanas: some View {
        TabView(selection: seccion) {
            ForEach(Seccion.allCases) { s in
                pantalla(s)
                    .tabItem { Text(s.nombre) }
                    .tag(s)
            }
        }
    }

    @ViewBuilder
    private func pantalla(_ s: Seccion) -> some View {
        switch s {
        case .hoy: HoyView()
        case .entrenar: EntrenarView()
        case .plan: PlanView()
        case .historial: HistorialView()
        case .ajustes: AjustesView()
        }
    }

    private func abrirRodaje() {
        #if os(macOS)
            entorno.ventana = .rodaje
        #else
            rodajeAbierto = true
        #endif
    }
}

/// Mac: la app tiene una sola ventana y esto dice qué enseña. El rodaje ocupa la ventana entera
/// y, minimizado, la misma ventana se encoge y se queda siempre encima.
enum ModoVentana: Equatable {
    case app
    case rodaje
    case mini(FormatoMini)
}

/// Barra lateral de marca (sin el material por defecto).
struct BarraLateral: View {
    @Binding var seleccion: Seccion

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e1) {
            Text("SOMMET")
                .estilo(.etiqueta)
                .foregroundStyle(Paleta.texto)
                .padding(.horizontal, Espacio.e3)
                .padding(.bottom, Espacio.e6)
            ForEach(Seccion.allCases) { s in
                let elegida = s == seleccion
                Button {
                    seleccion = s
                } label: {
                    HStack(spacing: Espacio.e3) {
                        Rectangle()
                            .fill(elegida ? AnyShapeStyle(Paleta.texto) : AnyShapeStyle(Color.clear))
                            .frame(width: 2, height: 20)
                        IconoView(s.icono, tamano: 20)
                        Text(s.nombre).estilo(.texto)
                        Spacer()
                    }
                    .foregroundStyle(elegida ? Paleta.texto : Paleta.textoSecundario)
                    .padding(.vertical, Espacio.e2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(elegida ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.vertical, Espacio.e6)
        .padding(.trailing, Espacio.e3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paleta.superficie)
    }
}

/// Acción para abrir el modo rodaje desde cualquier pantalla.
struct AbrirRodaje {
    let accion: @MainActor () -> Void
    init(_ accion: @escaping @MainActor () -> Void) { self.accion = accion }
    @MainActor func callAsFunction() { accion() }
}

extension EnvironmentValues {
    @Entry var abrirRodaje = AbrirRodaje {}
    /// `false` al dibujar pantallas fuera de la ventana (capturas): sin `ScrollView`.
    @Entry var desplazable = true
}
