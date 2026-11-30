import SommetKit

/// Datos de ejemplo para las pantallas que aún no tienen los suyos (el plan llega en la Fase 4).
enum Ejemplos {
    /// El entreno «de hoy» de ejemplo: el sweet spot 2×20 de la biblioteca.
    static let workout: Workout = Workout.library.first { $0.id == "ss-2x20" } ?? Workout.library[0]
    static let entreno: [Tramo] = workout.tramos
    static let limitesZonas = [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
}
