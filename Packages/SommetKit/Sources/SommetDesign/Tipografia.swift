import CoreText
import Foundation
import SwiftUI

/// Las fuentes Geist van dentro del paquete (licencia OFL en `Fuentes/OFL-Geist.txt`).
public enum Fuentes {
    static let nombres = [
        "Geist-Regular", "Geist-Medium", "GeistMono-Regular", "GeistMono-Medium", "GeistPixel-Square",
    ]

    /// Registra las fuentes para este proceso. Se puede llamar las veces que haga falta.
    public static func registrar() {
        _ = registradas
    }

    private static let registradas: Bool = {
        let log = Modulo.log
        for nombre in nombres {
            guard let url = Bundle.module.url(forResource: nombre, withExtension: "otf", subdirectory: "Fuentes") else {
                log.error("Falta la fuente \(nombre, privacy: .public) en el paquete")
                continue
            }
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                // Ya registrada (p. ej. en los tests) no es un problema.
                log.debug(
                    "No se registró \(nombre, privacy: .public): \(String(describing: error?.takeRetainedValue()), privacy: .public)"
                )
            }
        }
        return true
    }()
}

/// Estilos de texto del manual: Geist Sans 400/500 para hablar (nunca negrita ni cursiva),
/// Geist Mono en mayúsculas para etiquetas y datos, y Geist Pixel Square para la única cifra
/// protagonista de cada pantalla.
public enum EstiloTexto: CaseIterable, Sendable {
    case cifraProtagonista
    case titulo
    case texto
    case dato
    case etiqueta
    /// Unidad junto a un dato: mono pequeña y en minúsculas («rpm», «km/h»).
    case unidad

    var fuente: String {
        switch self {
        case .cifraProtagonista: "GeistPixel-Square"
        case .titulo: "Geist-Medium"
        case .texto: "Geist-Regular"
        case .dato: "GeistMono-Regular"
        case .etiqueta: "GeistMono-Medium"
        case .unidad: "GeistMono-Regular"
        }
    }

    var tamano: CGFloat {
        switch self {
        case .cifraProtagonista: 96
        case .titulo: 22
        case .texto: 15
        case .dato: 22
        case .etiqueta: 11
        case .unidad: 12
        }
    }

    var relativoA: Font.TextStyle {
        switch self {
        case .cifraProtagonista: .largeTitle
        case .titulo: .title2
        case .texto: .body
        case .dato: .title3
        case .etiqueta, .unidad: .caption
        }
    }

    /// Solo las etiquetas van en mayúsculas: los datos son cifras y las unidades se escriben
    /// como en el manual («92 rpm»).
    var mayusculas: Bool { self == .etiqueta }

    /// Espaciado entre letras (las etiquetas en mono respiran un poco más).
    var tracking: CGFloat { self == .etiqueta ? 0.6 : 0 }

    public var font: Font {
        Fuentes.registrar()
        return .custom(fuente, size: tamano, relativeTo: relativoA)
    }

    /// El estilo con otro tamaño (la fuente sigue siendo la de marca).
    public func font(tamano: CGFloat) -> Font {
        Fuentes.registrar()
        return .custom(fuente, size: tamano, relativeTo: relativoA)
    }
}

extension View {
    /// Aplica un estilo de texto de marca (fuente, mayúsculas, cifras tabulares).
    public func estilo(_ estilo: EstiloTexto) -> some View {
        font(estilo.font)
            .textCase(estilo.mayusculas ? .uppercase : nil)
            .tracking(estilo.tracking)
            .monospacedDigit()
    }
}
