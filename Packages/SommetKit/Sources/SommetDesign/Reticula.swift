import CoreGraphics

/// Espaciados de la retícula: múltiplos de 4 pt. El nombre dice cuántos pasos de 4 son.
/// (Pendiente de contrastar con el manual: ver `docs/decisiones.md`.)
public enum Espacio {
    public static let paso: CGFloat = 4
    public static let e1: CGFloat = 4
    public static let e2: CGFloat = 8
    public static let e3: CGFloat = 12
    public static let e4: CGFloat = 16
    public static let e6: CGFloat = 24
    public static let e8: CGFloat = 32
    public static let e12: CGFloat = 48
    public static let e16: CGFloat = 64
}

/// Radios de esquina: casi rectos. Los píxeles, siempre cuadrados.
public enum Radio {
    public static let ninguno: CGFloat = 0
    public static let pequeno: CGFloat = 2
    public static let medio: CGFloat = 4
}

/// Grosor de los filetes.
public enum Grosor {
    public static let filete: CGFloat = 1
    /// Trazo de los iconos en la retícula de 24.
    public static let icono: CGFloat = 1.5
}
