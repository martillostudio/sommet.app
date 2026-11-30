import SommetKit
import SwiftUI

extension Tema {
    /// `nil` = el del sistema.
    public var esquema: ColorScheme? {
        switch self {
        case .auto: nil
        case .dia: .light
        case .noche: .dark
        }
    }
}

/// Título de una sección: etiqueta en mono y filete.
public struct EncabezadoSeccion: View {
    let titulo: String

    public init(_ titulo: String) {
        self.titulo = titulo
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            Text(titulo).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            Filete()
        }
    }
}

/// Campo de texto de marca: etiqueta arriba, texto en mono y filete debajo.
public struct CampoTexto: View {
    let etiqueta: String
    @Binding var texto: String
    let unidad: String?
    let ayuda: String?

    public init(_ etiqueta: String, texto: Binding<String>, unidad: String? = nil, ayuda: String? = nil) {
        self.etiqueta = etiqueta
        _texto = texto
        self.unidad = unidad
        self.ayuda = ayuda
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e1) {
            Text(etiqueta).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e1) {
                TextField("", text: $texto, prompt: ayuda.map { Text($0).foregroundStyle(Paleta.textoTerciario) })
                    .textFieldStyle(.plain)
                    .estilo(.dato)
                    .foregroundStyle(Paleta.texto)
                if let unidad {
                    Text(unidad).estilo(.unidad).foregroundStyle(Paleta.textoSecundario)
                }
            }
            Filete()
        }
    }
}

/// Elegir una opción entre pocas: cajas con filete; la elegida, rellena.
public struct SelectorOpciones<Valor: Hashable>: View {
    let opciones: [(Valor, String)]
    @Binding var seleccion: Valor

    public init(_ opciones: [(Valor, String)], seleccion: Binding<Valor>) {
        self.opciones = opciones
        _seleccion = seleccion
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(opciones.indices, id: \.self) { i in
                let (valor, nombre) = opciones[i]
                let elegida = valor == seleccion
                Button {
                    seleccion = valor
                } label: {
                    Text(nombre)
                        .estilo(.etiqueta)
                        .padding(.horizontal, Espacio.e3)
                        .padding(.vertical, Espacio.e2)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(elegida ? Paleta.sobreRelleno : Paleta.texto)
                        .background(elegida ? AnyShapeStyle(Paleta.relleno) : AnyShapeStyle(Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(elegida ? .isSelected : [])
                if i < opciones.count - 1 { Filete(vertical: true) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(Rectangle().strokeBorder(Paleta.texto, lineWidth: Grosor.filete))
    }
}

/// Fila de ajuste: nombre a la izquierda, control a la derecha.
public struct FilaAjuste<Control: View>: View {
    let nombre: String
    let detalle: String?
    let control: Control

    public init(_ nombre: String, detalle: String? = nil, @ViewBuilder control: () -> Control) {
        self.nombre = nombre
        self.detalle = detalle
        self.control = control()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: Espacio.e4) {
            VStack(alignment: .leading, spacing: Espacio.e1) {
                Text(nombre).estilo(.texto).foregroundStyle(Paleta.texto)
                if let detalle {
                    Text(detalle).estilo(.texto).font(EstiloTexto.texto.font(tamano: 13))
                        .foregroundStyle(Paleta.textoSecundario)
                }
            }
            Spacer(minLength: Espacio.e4)
            control
        }
        .padding(.vertical, Espacio.e2)
    }
}

/// Interruptor de marca: una caja que se rellena (cuadrada, nada de cápsulas).
public struct Interruptor: View {
    @Binding var activo: Bool

    public init(_ activo: Binding<Bool>) {
        _activo = activo
    }

    public var body: some View {
        Button {
            activo.toggle()
        } label: {
            HStack(spacing: 0) {
                Rectangle().fill(activo ? AnyShapeStyle(Color.clear) : AnyShapeStyle(Paleta.texto))
                Rectangle().fill(activo ? AnyShapeStyle(Paleta.texto) : AnyShapeStyle(Color.clear))
            }
            .padding(3)
            .frame(width: 40, height: 20)
            .overlay(Rectangle().strokeBorder(Paleta.texto, lineWidth: Grosor.filete))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(activo ? "Activado" : "Desactivado"))
    }
}

/// Aviso para el usuario (qué pasa y qué hacer), con filete a la izquierda.
public struct Aviso: View {
    let texto: String

    public init(_ texto: String) {
        self.texto = texto
    }

    public var body: some View {
        HStack(spacing: Espacio.e3) {
            Rectangle().fill(Paleta.texto).frame(width: 2)
            Text(texto).estilo(.texto).foregroundStyle(Paleta.texto)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
