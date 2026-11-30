import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

/// ¿Qué he hecho y estoy mejorando?
struct HistorialView: View {
    @Query private var perfiles: [Perfil]
    @Query(sort: \Sesion.fecha, order: .reverse) private var sesiones: [Sesion]

    var body: some View {
        Pantalla("Historial") {
            VStack(alignment: .leading, spacing: Espacio.e2) {
                Text("FTP actual").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                CifraProtagonista(Formato.potencia(perfiles.first?.ftp))
            }

            VStack(alignment: .leading, spacing: Espacio.e3) {
                EncabezadoSeccion("Sesiones")
                if sesiones.isEmpty {
                    Text("Aún no hay sesiones. Cuando ruedes, aparecerán aquí.")
                        .estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                }
                ForEach(sesiones.prefix(30)) { s in
                    HStack {
                        Text(s.fecha.formatted(date: .abbreviated, time: .shortened))
                            .estilo(.texto).foregroundStyle(Paleta.texto)
                        Spacer()
                        Text(Formato.duracion(s.duracionSegundos)).estilo(.dato).foregroundStyle(Paleta.texto)
                    }
                    Filete()
                }
            }
        }
    }
}
