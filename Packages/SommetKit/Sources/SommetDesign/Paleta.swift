import SommetKit
import SwiftUI

/// Un color sRGB escrito como en el manual (`0x3874AE`).
public struct ColorHex: Equatable, Hashable, Sendable {
    public let rojo: Double
    public let verde: Double
    public let azul: Double

    public init(_ hex: UInt32) {
        rojo = Double((hex >> 16) & 0xFF) / 255
        verde = Double((hex >> 8) & 0xFF) / 255
        azul = Double(hex & 0xFF) / 255
    }

    var color: Color { Color(.sRGB, red: rojo, green: verde, blue: azul) }

    /// «#3874AE», para la galería.
    public var texto: String {
        let v = [rojo, verde, azul].map { Int(($0 * 255).rounded()) }
        return "#" + v.map { String(format: "%02X", $0) }.joined()
    }
}

/// Un color de marca con su valor de día y de noche. Se usa como estilo de SwiftUI
/// (`.foregroundStyle(Paleta.texto)`, `.background(Paleta.fondo)`) y se resuelve solo según el
/// modo del entorno; en un `Canvas`, con `color(_:)`.
public struct TokenColor: ShapeStyle, Equatable, Hashable, Sendable {
    public let dia: ColorHex
    public let noche: ColorHex

    public init(dia: UInt32, noche: UInt32) {
        self.dia = ColorHex(dia)
        self.noche = ColorHex(noche)
    }

    public func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        let c = environment.colorScheme == .dark ? noche : dia
        return Color.Resolved(colorSpace: .sRGB, red: Float(c.rojo), green: Float(c.verde), blue: Float(c.azul))
    }

    public func color(_ esquema: ColorScheme) -> Color {
        (esquema == .dark ? noche : dia).color
    }
}

/// Paleta de marca SOMMET. Ningún color se escribe fuera de aquí.
public enum Paleta {
    /// Papel de día, fondo de noche.
    public static let fondo = TokenColor(dia: 0xFFFFFF, noche: 0x0F0F0E)
    /// Tarjetas y paneles. De día es papel: lo separa el filete.
    public static let superficie = TokenColor(dia: 0xFFFFFF, noche: 0x181817)
    /// Lo que va encima de una superficie (menús, hojas).
    public static let superficieElevada = TokenColor(dia: 0xFFFFFF, noche: 0x232322)
    public static let filete = TokenColor(dia: 0xD9D9D6, noche: 0x2E2E2C)
    public static let texto = TokenColor(dia: 0x141414, noche: 0xE8E7E3)
    public static let textoSecundario = TokenColor(dia: 0x6E6E6B, noche: 0xA8A8A5)
    public static let textoTerciario = TokenColor(dia: 0xA8A8A5, noche: 0x6E6E6B)
    /// Fondo del botón principal y texto que va encima.
    public static let relleno = TokenColor(dia: 0x141414, noche: 0xE8E7E3)
    public static let sobreRelleno = TokenColor(dia: 0xFFFFFF, noche: 0x0F0F0E)

    /// Grises 20/40/60/80 del manual (de noche, invertidos dentro de la paleta de noche).
    public static let gris20 = TokenColor(dia: 0xC2C2BF, noche: 0x3C3C3A)
    public static let gris40 = TokenColor(dia: 0xA8A8A5, noche: 0x6E6E6B)
    public static let gris60 = TokenColor(dia: 0x6E6E6B, noche: 0xA8A8A5)
    public static let gris80 = TokenColor(dia: 0x3C3C3A, noche: 0xC2C2BF)
    public static let grises = [gris20, gris40, gris60, gris80]

    /// Escala de cinco grises para colorear zonas o pendientes sin gastar la señal:
    /// del 1 (suave) al 5 (duro); fuera de rango se recorta.
    public static func escala(_ paso: Int) -> TokenColor {
        let pasos = grises + [texto]
        return pasos[min(max(paso, 1), pasos.count) - 1]
    }

    public static let todos: [TokenColor] =
        [fondo, superficie, superficieElevada, filete, texto, textoSecundario, textoTerciario, relleno, sobreRelleno]
        + grises
}

/// La señal: un solo color por estación que marca «ahora» y ocupa como mucho el 2 % de la
/// pantalla (un píxel cuadrado, una cápsula o una barra).
public enum Senal {
    public static func color(_ estacion: Estacion) -> TokenColor {
        switch estacion {
        case .invierno: TokenColor(dia: 0x3874AE, noche: 0x5E97D1)  // Hielo
        case .primavera: TokenColor(dia: 0x5E9E3A, noche: 0x7DB956)  // Brote
        case .verano: TokenColor(dia: 0xE3AE2B, noche: 0xE3AE2B)  // Sol
        case .otono: TokenColor(dia: 0xBF5129, noche: 0xDB6A40)  // Teja
        }
    }
}

private struct EstacionKey: EnvironmentKey {
    static var defaultValue: Estacion { Estacion(fecha: .now) }
}

extension EnvironmentValues {
    /// Estación que decide el color de la señal. Por defecto, la de hoy; Ajustes puede fijarla.
    public var estacion: Estacion {
        get { self[EstacionKey.self] }
        set { self[EstacionKey.self] = newValue }
    }
}
