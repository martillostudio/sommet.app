import SommetDesign
import SwiftUI

/// ¿Qué puedo hacer ahora?
struct EntrenarView: View {
    @Environment(\.abrirRodaje) private var abrirRodaje

    private let tipos = ["Resistencia", "Tempo", "Umbral", "VO2max", "Fuerza", "Recuperación"]

    var body: some View {
        Pantalla("Entrenar") {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Rodaje libre")
                Text("Pendiente a mano o vatios fijos, sin plan.").estilo(.texto).foregroundStyle(
                    Paleta.textoSecundario)
                Button("Rodar") { abrirRodaje() }.buttonStyle(.secundario)
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Biblioteca")
                let filas = stride(from: 0, to: tipos.count, by: 3).map { Array(tipos[$0..<min($0 + 3, tipos.count)]) }
                ForEach(filas.indices, id: \.self) { f in
                    HStack(spacing: Espacio.e3) {
                        ForEach(filas[f], id: \.self) { tipo in
                            Tarjeta {
                                VStack(alignment: .leading, spacing: Espacio.e1) {
                                    Text(tipo).estilo(.titulo).foregroundStyle(Paleta.texto)
                                    Text("Fase 3").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                                }
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Rutas")
                Text("Puertos y recorridos con su pendiente real llegan en la Fase 5.")
                    .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Test de FTP")
                Text("Rampa o 20 minutos: llega en la Fase 4.").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
        }
    }
}
