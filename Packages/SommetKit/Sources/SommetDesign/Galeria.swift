import SommetKit
import SwiftUI

/// Pantalla oculta con todos los componentes de marca, de día y de noche lado a lado.
/// Sirve de catálogo y de revisión visual (`make galeria`, `make galeria-png`).
public struct GaleriaView: View {
    let desplazable: Bool

    /// - Parameter desplazable: `false` para dibujarla fuera de pantalla (una `ScrollView` no se pinta ahí).
    public init(desplazable: Bool = true) {
        self.desplazable = desplazable
    }

    public var body: some View {
        if desplazable {
            ScrollView { columnas }.background(Paleta.fondo)
        } else {
            columnas
        }
    }

    private var columnas: some View {
        HStack(alignment: .top, spacing: 0) {
            ColumnaGaleria(titulo: "Día").environment(\.colorScheme, .light)
            ColumnaGaleria(titulo: "Noche").environment(\.colorScheme, .dark)
        }
    }
}

/// Filas de `porFila` elementos (sin carga perezosa, para poder dibujarla fuera de pantalla).
private struct Rejilla<Elemento, Celda: View>: View {
    let elementos: [Elemento]
    let porFila: Int
    let celda: (Elemento) -> Celda

    var body: some View {
        let filas = stride(from: 0, to: elementos.count, by: porFila).map {
            Array(elementos[$0..<min($0 + porFila, elementos.count)])
        }
        VStack(alignment: .leading, spacing: Espacio.e4) {
            ForEach(filas.indices, id: \.self) { f in
                HStack(alignment: .top, spacing: Espacio.e3) {
                    ForEach(filas[f].indices, id: \.self) { i in
                        celda(filas[f][i]).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(0..<(porFila - filas[f].count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
        }
    }
}

private struct ColumnaGaleria: View {
    let titulo: String

    private let perfilEntreno = PerfilBarras(
        tramos: [
            Tramo(longitud: 600, valor: 0.55), Tramo(longitud: 300, valor: 0.75),
            Tramo(longitud: 480, valor: 0.95), Tramo(longitud: 240, valor: 0.6),
            Tramo(longitud: 480, valor: 0.95), Tramo(longitud: 240, valor: 0.6),
            Tramo(longitud: 480, valor: 1.1), Tramo(longitud: 600, valor: 0.5),
        ],
        barras: 48, posicion: 1500)
    private let perfilPuerto = PerfilBarras(
        tramos: [
            Tramo(longitud: 1000, valor: 2), Tramo(longitud: 1500, valor: 5.5), Tramo(longitud: 800, valor: 8),
            Tramo(longitud: 500, valor: 3), Tramo(longitud: 1200, valor: 10.5), Tramo(longitud: 700, valor: 13),
            Tramo(longitud: 600, valor: -2),
        ],
        barras: 40, posicion: 3900)

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e8) {
            Text("SOMMET · Galería · \(titulo)").estilo(.titulo).foregroundStyle(Paleta.texto)

            seccion("Colores") {
                let tokens: [(String, TokenColor)] = [
                    ("Fondo", Paleta.fondo), ("Superficie", Paleta.superficie),
                    ("Superficie elevada", Paleta.superficieElevada), ("Filete", Paleta.filete),
                    ("Texto", Paleta.texto), ("Texto 2", Paleta.textoSecundario), ("Texto 3", Paleta.textoTerciario),
                    ("Gris 20", Paleta.gris20), ("Gris 40", Paleta.gris40), ("Gris 60", Paleta.gris60),
                    ("Gris 80", Paleta.gris80),
                ]
                Rejilla(elementos: tokens, porFila: 4) { Muestra(nombre: $0.0, token: $0.1) }
            }

            seccion("Señal por estación") {
                HStack(spacing: Espacio.e4) {
                    ForEach(Estacion.allCases, id: \.self) { estacion in
                        HStack(spacing: Espacio.e2) {
                            PixelAhora(lado: 12).environment(\.estacion, estacion)
                            Text(estacion.senal).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                        }
                    }
                }
            }

            seccion("Tipografía") {
                VStack(alignment: .leading, spacing: Espacio.e3) {
                    Text("Título · Geist Sans 500").estilo(.titulo).foregroundStyle(Paleta.texto)
                    Text("Texto · Geist Sans 400. Hoy toca un sweet spot de 2×20 minutos.")
                        .estilo(.texto).foregroundStyle(Paleta.texto)
                    Text("185 W · 92 rpm · 3,4 %").estilo(.dato).foregroundStyle(Paleta.texto)
                    Text("Etiqueta · potencia media").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                }
            }

            seccion("Cifra protagonista") {
                CifraProtagonista(Formato.potencia(185))
            }

            seccion("Datos") {
                HStack(spacing: Espacio.e8) {
                    DatoMono("Cadencia", Formato.cadencia(92))
                    DatoMono("Pulso", Formato.pulso(142))
                    DatoMono("Pendiente", Formato.pendiente(3.4))
                    DatoMono("Tiempo", Medida(valor: Formato.duracion(2723), unidad: ""))
                }
            }

            seccion("Perfil de etapa · entreno por zonas") {
                PerfilEtapa(perfilEntreno, coloreado: .zonasPotencia(limites: [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]))
                    .frame(height: 96)
            }

            seccion("Perfil de etapa · puerto por pendiente") {
                PerfilEtapa(perfilPuerto, coloreado: .pendiente).frame(height: 96)
            }

            seccion("Progreso") {
                HStack(spacing: Espacio.e6) {
                    OProgreso(0.25)
                    OProgreso(0.6)
                    OProgreso(1)
                    OProgreso(0.6, lado: 56)
                }
            }

            seccion("Filete y tarjeta") {
                VStack(alignment: .leading, spacing: Espacio.e4) {
                    Filete()
                    Tarjeta {
                        VStack(alignment: .leading, spacing: Espacio.e2) {
                            Text("Sweet spot 2×20").estilo(.titulo).foregroundStyle(Paleta.texto)
                            Text("65 min · TSS 72").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                        }
                    }
                }
            }

            seccion("Botones") {
                HStack(spacing: Espacio.e3) {
                    Button("Empezar") {}.buttonStyle(.primario)
                    Button("Saltar") {}.buttonStyle(.secundario)
                    Button("Desactivado") {}.buttonStyle(.primario).disabled(true)
                }
            }

            seccion("Dispositivos") {
                VStack(alignment: .leading, spacing: Espacio.e3) {
                    EstadoDispositivo(.trainer, estado: .connected, bateria: nil)
                    EstadoDispositivo(.controller, estado: .connected, bateria: 64)
                    EstadoDispositivo(.controller, estado: .searching, bateria: 12)
                    EstadoDispositivo(.heartRate, estado: .noControl, bateria: nil)
                }
            }

            seccion("Iconos") {
                Rejilla(elementos: Icono.allCases, porFila: 7) { icono in
                    VStack(spacing: Espacio.e2) {
                        IconoView(icono)
                        Text(icono.nombre).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    }
                    .foregroundStyle(Paleta.texto)
                }
            }
        }
        .padding(Espacio.e8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Paleta.fondo)
    }

    private func seccion(_ nombre: String, @ViewBuilder _ contenido: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            Text(nombre).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            contenido()
        }
    }
}

private struct Muestra: View {
    @Environment(\.colorScheme) private var esquema
    let nombre: String
    let token: TokenColor

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e1) {
            Rectangle()
                .fill(token)
                .frame(height: 40)
                .overlay(Rectangle().strokeBorder(Paleta.filete, lineWidth: Grosor.filete))
            Text(nombre).estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
            Text((esquema == .dark ? token.noche : token.dia).texto)
                .estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
        }
    }
}

#Preview {
    GaleriaView().frame(width: 1200, height: 900)
}
