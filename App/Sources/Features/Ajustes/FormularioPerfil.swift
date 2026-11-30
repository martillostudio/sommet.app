import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

struct FormularioPerfil: View {
    @Bindable var modelo: EdicionPerfil

    var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e6) {
            CampoTexto("Nombre", texto: $modelo.nombre, ayuda: "Opcional")
            HStack(alignment: .top, spacing: Espacio.e6) {
                CampoTexto("Peso", texto: $modelo.peso, unidad: "kg")
                CampoTexto("FTP", texto: $modelo.ftp, unidad: "W", ayuda: "185")
            }
            HStack(alignment: .top, spacing: Espacio.e6) {
                CampoTexto("Pulso máximo", texto: $modelo.fcMax, unidad: "ppm", ayuda: "Si lo sabes")
                CampoTexto("Pulso en reposo", texto: $modelo.fcReposo, unidad: "ppm", ayuda: "Si lo sabes")
            }
            ForEach(modelo.errores, id: \.self) { Aviso($0) }
        }
    }
}
