import SommetDesign
import SommetKit
import SwiftUI

/// ¿Voy bien hacia la primavera? Hasta la Fase 4, el plan fijo de invierno (el de taylor-zwift).
struct PlanView: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let plan = TrainingPlan.winter
        let actual = entorno.semanaDelPlan
        Pantalla("Plan") {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text(plan.name).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Medida(valor: actual.map { "\($0)" } ?? "—", unidad: "de \(plan.weeks.count)"))
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Calendario")
                HStack(spacing: Espacio.e1) {
                    ForEach(plan.weeks) { semana in
                        if semana.number == actual {
                            PixelAhora(lado: 16)
                        } else {
                            Rectangle()
                                .fill(semana.number < (actual ?? 0) ? Paleta.texto : Paleta.gris20)
                                .frame(width: 16, height: 16)
                        }
                    }
                }
                HStack(spacing: Espacio.e3) {
                    Text("Estoy en la semana").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                    Button("−") { entorno.elegirSemanaDelPlan((actual ?? 2) - 1) }.buttonStyle(.secundario)
                        .disabled((actual ?? 1) <= 1)
                    Button("+") { entorno.elegirSemanaDelPlan((actual ?? 0) + 1) }.buttonStyle(.secundario)
                        .disabled((actual ?? 0) >= plan.weeks.count)
                }
            }

            if let n = actual, let semana = plan.week(n, moved: entorno.preferencias.sesionesMovidas) {
                VStack(alignment: .leading, spacing: Espacio.e3) {
                    EncabezadoSeccion("Semana \(n) · \(semana.block)")
                    Text(semana.focus).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                    ForEach(semana.sessions) { s in
                        HStack(alignment: .firstTextBaseline, spacing: Espacio.e4) {
                            Text(s.day.uppercased()).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                                .frame(width: 40, alignment: .leading)
                            Text(s.workout?.name ?? "Exterior").estilo(.texto).foregroundStyle(Paleta.texto)
                            Spacer()
                            if let w = s.workout {
                                Text("\(w.durationSeconds / 60) min").estilo(.dato)
                                    .foregroundStyle(Paleta.textoSecundario)
                            }
                        }
                    }
                    Text("TSS previsto \(semana.plannedTSS)").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
                }
            }

            Text("El plan adaptativo llega en la Fase 4.").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
        }
    }
}
