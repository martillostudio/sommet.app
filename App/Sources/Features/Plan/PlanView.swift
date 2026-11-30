import SommetDesign
import SommetKit
import SwiftUI

/// ¿Voy bien hacia la primavera?
struct PlanView: View {
    private let semanas = 16
    private let actual = 2

    var body: some View {
        Pantalla("Plan") {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("Semanas que faltan · ejemplo").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Medida(valor: "\(semanas - actual)", unidad: "semanas"))
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Calendario")
                HStack(spacing: Espacio.e1) {
                    ForEach(0..<semanas, id: \.self) { i in
                        if i == actual {
                            PixelAhora(lado: 16)
                        } else {
                            Rectangle()
                                .fill(i < actual ? Paleta.texto : Paleta.gris20)
                                .frame(width: 16, height: 16)
                        }
                    }
                }
                HStack(spacing: Espacio.e6) {
                    Text("Base").estilo(.etiqueta)
                    Text("Construcción").estilo(.etiqueta)
                    Text("Pico").estilo(.etiqueta)
                }
                .foregroundStyle(Paleta.textoSecundario)
            }

            Text("El plan por fases llega en la Fase 4.").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }
}
