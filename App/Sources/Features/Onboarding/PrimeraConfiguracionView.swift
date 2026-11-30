import SommetData
import SommetDesign
import SommetKit
import SwiftData
import SwiftUI

/// Primera configuración: perfil, bici y emparejar dispositivos. Todo se puede cambiar luego en Ajustes.
struct PrimeraConfiguracionView: View {
    @Environment(Entorno.self) private var entorno
    @Environment(\.modelContext) private var context
    @Environment(\.desplazable) private var desplazable
    @Query private var perfiles: [Perfil]
    @Query(sort: \Bici.creada) private var bicis: [Bici]

    @State var paso = 0
    @State private var perfil = EdicionPerfil()
    @State private var nombreBici = "Carretera"
    @State private var desarrollo = DrivetrainPreset.default.id

    private let pasos = 3

    var body: some View {
        let cuerpo = VStack(alignment: .leading, spacing: Espacio.e8) {
            HStack(spacing: Espacio.e3) {
                OProgreso(Double(paso + 1) / Double(pasos))
                Text("Primera configuración · \(paso + 1) de \(pasos)")
                    .estilo(.etiqueta).foregroundStyle(Paleta.textoSecundario)
            }

            switch paso {
            case 0:
                encabezado(
                    "Tu perfil",
                    "Con el FTP y el pulso se calculan tus zonas. Si no sabes tu FTP, deja 185 W: el test llegará más adelante."
                )
                FormularioPerfil(modelo: perfil)
            case 1:
                encabezado("Tu bici", "Las marchas virtuales imitan las de tu bici real.")
                CampoTexto("Nombre", texto: $nombreBici)
                SelectorDesarrollo(seleccion: $desarrollo)
            default:
                encabezado(
                    "Tus dispositivos",
                    "Enciende el rodillo, despierta los mandos pulsando un botón y ponte la banda. Puedes hacerlo más tarde en Ajustes."
                )
                DispositivosAjustes()
            }

            HStack(spacing: Espacio.e3) {
                if paso > 0 {
                    Button("Atrás") { paso -= 1 }.buttonStyle(.secundario)
                }
                Spacer()
                Button(paso < pasos - 1 ? "Seguir" : "Empezar a usar SOMMET") { seguir() }
                    .buttonStyle(.primario)
            }
        }
        .padding(Espacio.e12)
        .frame(maxWidth: 720, alignment: .topLeading)
        .frame(maxWidth: .infinity)

        Group {
            if desplazable { ScrollView { cuerpo } } else { cuerpo }
        }
        .background(Paleta.fondo)
        .onAppear {
            if let p = perfiles.first { perfil.cargar(p) }
            if let b = bicis.first(where: \.activa) ?? bicis.first {
                nombreBici = b.nombre
                desarrollo = b.desarrollo?.predefinido ?? DrivetrainPreset.default.id
            }
        }
    }

    private func encabezado(_ titulo: String, _ texto: String) -> some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            Text(titulo).estilo(.titulo).foregroundStyle(Paleta.texto)
            Text(texto).estilo(.texto).foregroundStyle(Paleta.textoSecundario)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func seguir() {
        switch paso {
        case 0:
            if perfil.guardar(en: context) { paso = 1 }
        case 1:
            guardarBici()
            paso = 2
        default:
            entorno.hub.stopScan()
            entorno.preferencias.primeraConfiguracionHecha = true
        }
    }

    private func guardarBici() {
        let repo = RepositorioBicis(context: context)
        guard let bici = bicis.first(where: \.activa) ?? bicis.first else { return }
        let nombre = nombreBici.trimmingCharacters(in: .whitespaces)
        bici.nombre = nombre.isEmpty ? "Bici" : nombre
        if bici.desarrollo?.predefinido != desarrollo,
            let preset = DrivetrainPreset.all.first(where: { $0.id == desarrollo })
        {
            try? repo.cambiarDesarrollo(bici, a: preset)
        } else {
            try? context.save()
        }
    }
}
