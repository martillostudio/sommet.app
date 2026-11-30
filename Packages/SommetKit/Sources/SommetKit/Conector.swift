/// Servicios a los que se sube una sesión.
public enum Conector: String, Codable, Sendable, CaseIterable {
    case intervals
    case strava
    case garmin
}
