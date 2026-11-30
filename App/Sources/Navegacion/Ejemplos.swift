import SommetKit

/// Datos de ejemplo para las pantallas que aún no tienen los suyos (llegan en las fases 3 y 4).
enum Ejemplos {
    static let entreno: [Tramo] = [
        Tramo(longitud: 600, valor: 0.55), Tramo(longitud: 300, valor: 0.75),
        Tramo(longitud: 1200, valor: 0.9), Tramo(longitud: 300, valor: 0.55),
        Tramo(longitud: 1200, valor: 0.9), Tramo(longitud: 300, valor: 0.5),
    ]
    static let limitesZonas = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
}
