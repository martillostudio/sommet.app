import SommetKit
import SwiftUI

// MARK: Cifras

/// La única cifra protagonista de una pantalla, en Geist Pixel Square (56 pt como mínimo).
public struct CifraProtagonista: View {
    nonisolated public static let tamanoMinimo: CGFloat = 56

    let medida: Medida
    let tamano: CGFloat

    public init(_ medida: Medida, tamano: CGFloat = 96) {
        self.medida = medida
        self.tamano = max(tamano, Self.tamanoMinimo)
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Espacio.e2) {
            Text(medida.valor)
                .font(EstiloTexto.cifraProtagonista.font(tamano: tamano))
                .monospacedDigit()
                .foregroundStyle(Paleta.texto)
            if !medida.unidad.isEmpty {
                Text(medida.unidad)
                    .estilo(.unidad)
                    .foregroundStyle(Paleta.textoSecundario)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Etiqueta y dato en mono: «POTENCIA / 185 W».
public struct DatoMono: View {
    let etiqueta: String
    let medida: Medida

    public init(_ etiqueta: String, _ medida: Medida) {
        self.etiqueta = etiqueta
        self.medida = medida
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e1) {
            Text(etiqueta)
                .estilo(.etiqueta)
                .foregroundStyle(Paleta.textoTerciario)
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e1) {
                Text(medida.valor)
                    .estilo(.dato)
                    .foregroundStyle(Paleta.texto)
                Text(medida.unidad)
                    .estilo(.unidad)
                    .foregroundStyle(Paleta.textoSecundario)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Un dato del rodaje en grande: lo que llevas, lo ideal del tramo y si vas por encima o por debajo.
/// Con `protagonista`, el valor va en Geist Pixel Square (solo uno por pantalla); si no, en mono grande.
public struct DatoRodaje: View {
    let etiqueta: String
    let lectura: PanelRodaje.Lectura
    let protagonista: Bool
    let tamano: CGFloat
    let alto: CGFloat?

    /// `alto`: alto fijo de la fila del valor, para que «Ideal» quede a la misma altura en varias columnas.
    public init(
        _ etiqueta: String, _ lectura: PanelRodaje.Lectura, protagonista: Bool = false, tamano: CGFloat = 72,
        alto: CGFloat? = nil
    ) {
        self.etiqueta = etiqueta
        self.lectura = lectura
        self.protagonista = protagonista
        self.tamano = protagonista ? max(tamano, CifraProtagonista.tamanoMinimo) : tamano
        self.alto = alto
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            HStack(spacing: Espacio.e2) {
                Text(etiqueta).estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Spacer(minLength: Espacio.e2)
                if let estado = lectura.estado.texto {
                    Text(estado).estilo(.etiqueta)
                        .foregroundStyle(lectura.estado == .enZona ? Paleta.textoTerciario : Paleta.texto)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e2) {
                Text(lectura.valor)
                    .font((protagonista ? EstiloTexto.cifraProtagonista : .dato).font(tamano: tamano))
                    .monospacedDigit()
                    .foregroundStyle(Paleta.texto)
                    .lineLimit(1)
                    .fixedSize()
                Text(lectura.unidad).estilo(.unidad).foregroundStyle(Paleta.textoSecundario)
                if let detalle = lectura.detalle {
                    Text(detalle).font(EstiloTexto.dato.font(tamano: 28)).foregroundStyle(Paleta.texto)
                }
            }
            .frame(height: alto, alignment: .bottomLeading)
            HStack(alignment: .firstTextBaseline, spacing: Espacio.e2) {
                Text("Ideal").estilo(.etiqueta).foregroundStyle(Paleta.textoTerciario)
                Text(lectura.ideal ?? "—")
                    .font(EstiloTexto.dato.font(tamano: 28))
                    .monospacedDigit()
                    .foregroundStyle(lectura.ideal == nil ? Paleta.textoTerciario : Paleta.textoSecundario)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Señal

/// El píxel cuadrado de la señal: marca «ahora» con el color de la estación.
public struct PixelAhora: View {
    @Environment(\.estacion) private var estacion
    let lado: CGFloat

    public init(lado: CGFloat = 8) {
        self.lado = lado
    }

    public var body: some View {
        Rectangle()
            .fill(Senal.color(estacion))
            .frame(width: lado, height: lado)
            .accessibilityHidden(true)
    }
}

// MARK: Perfil de etapa

/// Cómo se colorean las barras del perfil (en grises: la señal solo marca «ESTÁS AQUÍ»).
public enum ColoreadoPerfil: Sendable {
    case neutro
    /// Valores en fracción del FTP; límites de zona del perfil.
    case zonasPotencia(limites: [Double])
    /// Valores en fracción de la FC máxima; límites inferiores de Z2…Z5.
    case zonasPulso(limites: [Double])
    /// Valores en % de pendiente.
    case pendiente
}

/// El gráfico principal: perfil en barras con «ESTÁS AQUÍ» en la señal.
public struct PerfilEtapa: View {
    @Environment(\.estacion) private var estacion
    @Environment(\.colorScheme) private var esquema

    let perfil: PerfilBarras
    let coloreado: ColoreadoPerfil
    let etiquetaAqui: String
    let compacto: Bool

    /// - Parameter compacto: sin la etiqueta «ESTÁS AQUÍ» (vistas minimizadas): la señal basta.
    public init(
        _ perfil: PerfilBarras, coloreado: ColoreadoPerfil = .neutro, etiquetaAqui: String = "Estás aquí",
        compacto: Bool = false
    ) {
        self.perfil = perfil
        self.coloreado = coloreado
        self.etiquetaAqui = etiquetaAqui
        self.compacto = compacto
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Espacio.e2) {
            GeometryReader { geo in
                let n = perfil.valores.count
                let hueco: CGFloat = n > 60 ? 1 : 2
                let ancho = n > 0 ? max((geo.size.width - hueco * CGFloat(n - 1)) / CGFloat(n), 1) : 0
                let bajo = min(perfil.minimo, 0)
                let alto = max(perfil.maximo, bajo + 0.0001)
                Canvas { context, size in
                    for (i, valor) in perfil.valores.enumerated() {
                        let h = max((valor - bajo) / (alto - bajo) * size.height, 2)
                        let rect = CGRect(x: CGFloat(i) * (ancho + hueco), y: size.height - h, width: ancho, height: h)
                        context.fill(Path(rect), with: .color(color(i, valor)))
                    }
                }
                if let i = perfil.indiceActual, !compacto {
                    let x = CGFloat(i) * (ancho + hueco) + ancho / 2
                    Text(etiquetaAqui)
                        .estilo(.etiqueta)
                        .foregroundStyle(Paleta.texto)
                        .fixedSize()
                        .position(x: min(max(x, 40), geo.size.width - 40), y: -Espacio.e3)
                }
            }
        }
        .padding(.top, perfil.indiceActual == nil || compacto ? 0 : Espacio.e6)
        .accessibilityElement()
        .accessibilityLabel(Text("Perfil"))
    }

    private func color(_ i: Int, _ valor: Double) -> Color {
        if i == perfil.indiceActual { return Senal.color(estacion).color(esquema) }
        let paso: Int
        switch coloreado {
        case .neutro: paso = 2
        case .zonasPotencia(let limites): paso = Zonas.potencia(fraccionFTP: valor, limites: limites) - 1
        case .zonasPulso(let limites): paso = Zonas.pulso(fraccionFCMax: valor, limites: limites) - 1
        case .pendiente: paso = Zonas.pendiente(valor)
        }
        return Paleta.escala(paso).color(esquema)
    }
}

// MARK: Progreso

/// La O de SOMMET que se completa con el progreso (320 ms, ease-out).
public struct OProgreso: View {
    let progreso: Double
    let lado: CGFloat

    public init(_ progreso: Double, lado: CGFloat = 32) {
        self.progreso = progreso
        self.lado = lado
    }

    public var body: some View {
        let grosor = max(lado / 12, 1.5)
        ZStack {
            Circle().stroke(Paleta.filete, lineWidth: grosor)
            Circle()
                .trim(from: 0, to: min(max(progreso, 0), 1))
                .stroke(Paleta.texto, style: StrokeStyle(lineWidth: grosor, lineCap: .butt))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.32), value: progreso)
        }
        .frame(width: lado, height: lado)
        .accessibilityValue(Text(Formato.porcentaje(progreso).texto))
    }
}

// MARK: Estructura

/// Línea fina de separación.
public struct Filete: View {
    let vertical: Bool

    public init(vertical: Bool = false) {
        self.vertical = vertical
    }

    public var body: some View {
        Rectangle()
            .fill(Paleta.filete)
            .frame(width: vertical ? Grosor.filete : nil, height: vertical ? nil : Grosor.filete)
    }
}

/// Bloque con filete alrededor.
public struct Tarjeta<Contenido: View>: View {
    let contenido: Contenido

    public init(@ViewBuilder contenido: () -> Contenido) {
        self.contenido = contenido()
    }

    public var body: some View {
        contenido
            .padding(Espacio.e4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Paleta.superficie, in: RoundedRectangle(cornerRadius: Radio.pequeno))
            .overlay(
                RoundedRectangle(cornerRadius: Radio.pequeno).strokeBorder(Paleta.filete, lineWidth: Grosor.filete))
    }
}

// MARK: Rejilla

/// Filas de `porFila` elementos (sin carga perezosa, para poder dibujarla fuera de pantalla).
public struct Rejilla<Elemento, Celda: View>: View {
    let elementos: [Elemento]
    let porFila: Int
    let celda: (Elemento) -> Celda

    public init(elementos: [Elemento], porFila: Int, @ViewBuilder celda: @escaping (Elemento) -> Celda) {
        self.elementos = elementos
        self.porFila = max(porFila, 1)
        self.celda = celda
    }

    public var body: some View {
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

// MARK: Botones

public struct BotonPrimario: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        BotonMarca(configuration: configuration, primario: true)
    }
}

public struct BotonSecundario: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        BotonMarca(configuration: configuration, primario: false)
    }
}

extension ButtonStyle where Self == BotonPrimario {
    public static var primario: BotonPrimario { BotonPrimario() }
}

extension ButtonStyle where Self == BotonSecundario {
    public static var secundario: BotonSecundario { BotonSecundario() }
}

private struct BotonMarca: View {
    let configuration: ButtonStyleConfiguration
    let primario: Bool
    @Environment(\.isEnabled) private var activo

    var body: some View {
        configuration.label
            .font(EstiloTexto.titulo.font(tamano: 15))
            .foregroundStyle(primario ? Paleta.sobreRelleno : Paleta.texto)
            .padding(.horizontal, Espacio.e4)
            .padding(.vertical, Espacio.e2 + 2)
            .background(primario ? AnyShapeStyle(Paleta.relleno) : AnyShapeStyle(Color.clear), in: Rectangle())
            .overlay {
                if !primario {
                    RoundedRectangle(cornerRadius: Radio.pequeno).strokeBorder(Paleta.texto, lineWidth: Grosor.filete)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radio.pequeno))
            .opacity(activo ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

// MARK: Dispositivos

/// Icono del dispositivo, estado y batería.
public struct EstadoDispositivo: View {
    let tipo: DeviceKind
    let estado: DeviceStatus
    let bateria: Int?

    public init(_ tipo: DeviceKind, estado: DeviceStatus, bateria: Int? = nil) {
        self.tipo = tipo
        self.estado = estado
        self.bateria = bateria
    }

    private var icono: Icono {
        switch tipo {
        case .trainer: .rodillo
        case .controller: .mando
        case .heartRate: .pulsometro
        case .other: .bluetooth
        }
    }

    public var body: some View {
        let activo = estado == .connected
        HStack(spacing: Espacio.e2) {
            IconoView(icono, tamano: 20)
            Text(estado.displayName)
                .estilo(.etiqueta)
            if let bateria {
                IndicadorBateria(porcentaje: bateria)
                Text(Formato.porcentaje(Double(bateria) / 100).texto)
                    .estilo(.unidad)
            }
        }
        .foregroundStyle(activo ? Paleta.texto : Paleta.textoTerciario)
        .accessibilityElement(children: .combine)
    }
}

/// Batería con su nivel en cinco segmentos cuadrados.
struct IndicadorBateria: View {
    let porcentaje: Int

    var body: some View {
        ZStack(alignment: .leading) {
            IconoView(.bateria, tamano: 20)
            HStack(spacing: 1) {
                ForEach(0..<5, id: \.self) { i in
                    Rectangle()
                        .frame(width: 1.75, height: 4.5)
                        .opacity(porcentaje > i * 20 ? 1 : 0)
                }
            }
            .padding(.leading, 3.6)
        }
    }
}
