import SwiftUI

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// Un color sRGB escrito como en el manual (`0x3874AE`).
public struct ColorHex: Equatable, Sendable {
    public let rojo: Double
    public let verde: Double
    public let azul: Double

    public init(_ hex: UInt32) {
        rojo = Double((hex >> 16) & 0xFF) / 255
        verde = Double((hex >> 8) & 0xFF) / 255
        azul = Double(hex & 0xFF) / 255
    }
}

/// Un token de color con su valor de día y de noche. Las vistas usan `.color`.
public struct TokenColor: Sendable {
    public let dia: ColorHex
    public let noche: ColorHex

    public init(dia: UInt32, noche: UInt32) {
        self.dia = ColorHex(dia)
        self.noche = ColorHex(noche)
    }

    /// Color de SwiftUI que cambia solo entre día y noche según la apariencia del sistema.
    public var color: Color {
        let dia = self.dia
        let noche = self.noche
        #if os(macOS)
            return Color(
                nsColor: NSColor(name: nil) { apariencia in
                    let esNoche = apariencia.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                    let c = esNoche ? noche : dia
                    return NSColor(srgbRed: c.rojo, green: c.verde, blue: c.azul, alpha: 1)
                })
        #else
            return Color(
                uiColor: UIColor { rasgos in
                    let c = rasgos.userInterfaceStyle == .dark ? noche : dia
                    return UIColor(red: c.rojo, green: c.verde, blue: c.azul, alpha: 1)
                })
        #endif
    }
}

/// Paleta de marca SOMMET. Ningún color se escribe fuera de aquí.
/// F2.0 solo trae lo necesario para la ventana vacía; el resto de tokens llega en F2.5.
public enum Paleta {
    /// Papel de día, fondo de noche.
    public static let fondo = TokenColor(dia: 0xFFFFFF, noche: 0x0F0F0E)
    /// Negro de día, texto principal de noche.
    public static let texto = TokenColor(dia: 0x141414, noche: 0xE8E7E3)
}
