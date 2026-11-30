import SommetDesign

/// Secciones de la app.
enum Seccion: String, CaseIterable, Identifiable {
    case hoy, entrenar, plan, historial, ajustes

    var id: String { rawValue }

    var nombre: String {
        switch self {
        case .hoy: "Hoy"
        case .entrenar: "Entrenar"
        case .plan: "Plan"
        case .historial: "Historial"
        case .ajustes: "Ajustes"
        }
    }

    var icono: Icono {
        switch self {
        case .hoy: .hoy
        case .entrenar: .entrenar
        case .plan: .plan
        case .historial: .historial
        case .ajustes: .ajustes
        }
    }
}
