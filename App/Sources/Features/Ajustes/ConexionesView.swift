import SommetConnectors
import SommetDesign
import SommetKit
import SwiftUI

/// Ajustes → intervals.icu, Strava y Garmin.
struct ConexionesView: View {
    @Environment(Entorno.self) private var entorno
    @State private var clave = ""
    @State private var comprobando = false
    @State private var mensaje: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e4) {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("intervals.icu").estilo(.titulo).font(EstiloTexto.titulo.font(tamano: 17)).foregroundStyle(
                    Paleta.texto)
                Text(
                    "Recibe siempre tus sesiones. La clave está en intervals.icu → Settings → Developer Settings; se guarda en el Llavero."
                )
                .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
                if entorno.intervalsConectado {
                    HStack(spacing: Espacio.e3) {
                        Text("Conectado").estilo(.etiqueta).foregroundStyle(Paleta.texto)
                        Button("Quitar la clave") {
                            entorno.desconectarIntervals()
                            mensaje = nil
                        }
                        .buttonStyle(.secundario)
                    }
                } else {
                    VStack(alignment: .leading, spacing: Espacio.e1) {
                        Text("Clave de API").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                        SecureField("", text: $clave)
                            .textFieldStyle(.plain)
                            .estilo(.dato).font(EstiloTexto.dato.font(tamano: 15))
                            .foregroundStyle(Paleta.texto)
                        Filete()
                    }
                    .frame(maxWidth: 420)
                    Button(comprobando ? "Comprobando…" : "Guardar y comprobar") { conectar() }
                        .buttonStyle(.primario)
                        .disabled(clave.trimmingCharacters(in: .whitespaces).isEmpty || comprobando)
                }
                if let mensaje { Aviso(mensaje) }
                if entorno.intervalsConectado {
                    FilaAjuste(
                        "Plan al calendario",
                        detalle:
                            "Pone los entrenos de los próximos 7 días en tu calendario de intervals.icu, con su .zwo, y los actualiza si cambian. Con «Upload planned workouts» activado allí, llegan a Garmin Connect y al Edge. Sustituye los que mandaba taylor-zwift para esos días."
                    ) {
                        Interruptor(
                            Binding(
                                get: { entorno.preferencias.planAlCalendario },
                                set: { entorno.cambiarPlanAlCalendario($0) }))
                    }
                    if entorno.preferencias.planAlCalendario {
                        if entorno.preferencias.inicioPlan == nil {
                            Aviso("Elige en Plan en qué semana estás para saber qué mandar.")
                        } else if let estado = entorno.estadoPlanCalendario {
                            Text(estado).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        }
                    }
                }
            }

            ForEach([ConectorDesactivado.strava, ConectorDesactivado.garmin], id: \.conector) { c in
                VStack(alignment: .leading, spacing: Espacio.e1) {
                    Text(c.conector.nombre).estilo(.titulo).font(EstiloTexto.titulo.font(tamano: 17))
                        .foregroundStyle(Paleta.textoSecundario)
                    Text(c.motivo).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func conectar() {
        comprobando = true
        Task {
            defer { comprobando = false }
            do {
                let nombre = try await entorno.conectarIntervals(clave: clave)
                clave = ""
                mensaje = "Conectado como \(nombre). Las sesiones pendientes se suben ahora."
            } catch let error as ErrorSubida {
                mensaje = error.mensaje(.intervals)
            } catch {
                mensaje = "No se pudo comprobar la clave. Revisa la conexión y prueba otra vez."
            }
        }
    }
}
