import SommetDesign
import SommetKit
import SwiftUI

/// ¿Voy bien hacia la primavera? El plan de invierno mientras dura y, después (o antes, si se elige),
/// el plan de SOMMET: bloques que se repiten y reglas que ajustan la semana con su porqué (F4.4).
/// Versión sobria: el lienzo no tiene esta pantalla diseñada.
struct PlanView: View {
    @Environment(Entorno.self) private var entorno

    var body: some View {
        let hoy = Date.now
        let plan = entorno.planActivo
        Pantalla("Plan") {
            if let plan, plan.fuente == .motor {
                Motor(plan: plan, hoy: hoy)
            } else {
                Invierno(plan: plan, hoy: hoy)
            }
            if let plan, let semana = plan.semana(en: hoy) {
                SemanaVista(plan: plan, semana: semana, hoy: hoy)
            }
            if let siguiente = Calendar.current.date(byAdding: .day, value: 7, to: hoy).flatMap({ plan?.semana(en: $0) }
            ) {
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    EncabezadoSeccion("La que viene")
                    Text("Semana \(siguiente.numero) · \(siguiente.titulo)").estilo(.texto).foregroundStyle(
                        Paleta.texto)
                    Text("\(siguiente.sesiones.count) sesiones · TSS previsto \(siguiente.tssPrevisto)").estilo(
                        .etiqueta
                    )
                    .foregroundStyle(Paleta.textoSecundario)
                }
            }
        }
    }
}

/// El plan de invierno: calendario de píxeles, elegir semana y pasar al plan de SOMMET.
private struct Invierno: View {
    @Environment(Entorno.self) private var entorno
    let plan: PlanActivo?
    let hoy: Date

    var body: some View {
        let semanas = TrainingPlan.winter.weeks
        let actual = entorno.semanaDelPlan
        VStack(alignment: .leading, spacing: Espacio.e2) {
            Text(TrainingPlan.winter.name).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            CifraProtagonista(Medida(valor: actual.map { "\($0)" } ?? "—", unidad: "de \(semanas.count)"))
        }
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion("Calendario")
            HStack(spacing: Espacio.e1) {
                ForEach(semanas) { semana in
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
                    .disabled((actual ?? 0) >= semanas.count)
            }
        }
        if let fin = plan?.finInvierno {
            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Después")
                Text(
                    "Al acabar el invierno (el \(fin.formatted(.dateTime.day().month(.wide)))) sigue el plan de SOMMET: bloques de base, umbral, fuerza y VO2max que se repiten, con una semana de descarga cada cuatro, y reglas que ajustan la semana según cómo vas."
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
                Button("Pasar ya al plan de SOMMET") { entorno.pasarAlMotor() }.buttonStyle(.secundario)
            }
        }
    }
}

/// El plan de SOMMET: bloque y semana, y volver al invierno si aún no ha terminado.
private struct Motor: View {
    @Environment(Entorno.self) private var entorno
    let plan: PlanActivo
    let hoy: Date

    var body: some View {
        let semana = plan.semana(en: hoy)
        VStack(alignment: .leading, spacing: Espacio.e2) {
            Text("Plan de SOMMET").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            CifraProtagonista(Medida(valor: semana.map { "\($0.numero)" } ?? "—", unidad: "semana"))
            if let semana {
                Text(semana.foco).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
        }
        if let fin = plan.finInvierno, hoy < fin, entorno.preferencias.inicioMotor != nil {
            HStack(spacing: Espacio.e3) {
                Text("El plan de invierno aún no ha terminado.").estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                Button("Volver al plan de invierno") { entorno.volverAlInvierno() }.buttonStyle(.secundario)
            }
        }
    }
}

/// Las sesiones de la semana, con hoy marcado, lo hecho y lo movido, y los ajustes con su porqué.
/// Cada sesión por hacer se puede mover a mano a otro día de la semana.
private struct SemanaVista: View {
    @Environment(Entorno.self) private var entorno
    let plan: PlanActivo
    let semana: SemanaDelPlan
    let hoy: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e3) {
            EncabezadoSeccion("Semana \(semana.numero) · \(semana.titulo)")
            if semana.fuente == .invierno {
                Text(semana.foco).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
            }
            ForEach(semana.sesiones) { s in
                HStack(alignment: .firstTextBaseline, spacing: Espacio.e4) {
                    HStack(spacing: Espacio.e2) {
                        Text(TrainingPlan.day(of: s.fecha).uppercased()).estilo(.etiqueta)
                            .foregroundStyle(Paleta.textoTerciario)
                        // Una sola señal por pantalla: con el invierno ya la lleva el calendario.
                        if semana.fuente == .motor, Calendar.current.isDate(s.fecha, inSameDayAs: hoy) {
                            PixelAhora(lado: 6)
                        }
                    }
                    .frame(width: 56, alignment: .leading)
                    Text(s.workout?.name ?? "Exterior").estilo(.texto)
                        .foregroundStyle(s.estaHecha ? Paleta.textoSecundario : Paleta.texto)
                    Spacer()
                    if let estado = Self.estado(s) {
                        Text(estado).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    }
                    if let w = s.workout {
                        Text("\(w.durationSeconds / 60) min").estilo(.dato).foregroundStyle(Paleta.textoSecundario)
                    }
                    if !s.estaHecha {
                        mover(s)
                    }
                }
            }
            Text("TSS previsto \(semana.tssPrevisto)").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
            Text(
                "Si un día no entrenas, lo que tocaba pasa al día siguiente y lo demás se corre, sin juntar dos días duros. Lo que hagas antes de su día cuenta como hecho."
            )
            .estilo(.texto).foregroundStyle(Paleta.textoTerciario)
            .fixedSize(horizontal: false, vertical: true)
            if !semana.ajustes.isEmpty {
                VStack(alignment: .leading, spacing: Espacio.e2) {
                    Text("Ajustes de esta semana").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                    ForEach(Array(semana.ajustes.enumerated()), id: \.offset) { _, a in
                        Text(a.texto).estilo(.texto).foregroundStyle(Paleta.texto)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// «HECHA» o, si ya no está en su día, de qué día viene («ERA EL MIÉ»).
    static func estado(_ s: SesionDelDia) -> String? {
        if s.estaHecha { return "HECHA" }
        let dia = TrainingPlan.day(of: s.fecha)
        return dia == s.diaOriginal ? nil : "ERA EL \(s.diaOriginal.uppercased())"
    }

    /// Mover a mano a otro día de la semana (de hoy al domingo) o devolverla a su día.
    private func mover(_ s: SesionDelDia) -> some View {
        let dias = plan.diasParaMover(s, hoy: hoy)
        let movida = entorno.preferencias.sesionesMovidas[s.clave] != nil
        return Menu {
            ForEach(dias, id: \.self) { dia in
                Button(Self.nombreDia(dia, hoy: hoy)) { entorno.moverSesion(s, a: dia) }
            }
            if movida {
                Divider()
                Button("Devolver al \(Self.diaLargo(s.diaOriginal))") { entorno.devolverSesion(s) }
            }
        } label: {
            Text("Mover").estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(dias.isEmpty && !movida)
    }

    static func nombreDia(_ dia: Date, hoy: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(dia, inSameDayAs: hoy) { return "Hoy" }
        if let manana = cal.date(byAdding: .day, value: 1, to: hoy), cal.isDate(dia, inSameDayAs: manana) {
            return "Mañana"
        }
        let nombre = dia.formatted(.dateTime.weekday(.wide))
        return nombre.prefix(1).uppercased() + nombre.dropFirst()
    }

    static func diaLargo(_ corto: String) -> String {
        [
            "Lun": "lunes", "Mar": "martes", "Mié": "miércoles", "Jue": "jueves", "Vie": "viernes", "Sáb": "sábado",
            "Dom": "domingo",
        ][corto] ?? corto
    }
}
