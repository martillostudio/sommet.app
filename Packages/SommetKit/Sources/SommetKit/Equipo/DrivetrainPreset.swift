/// Un desarrollo de bici real (platos y piñones) que se puede elegir al configurar una bici.
/// Las marchas virtuales que salen de él llegan en la Fase 3.
public struct DrivetrainPreset: Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case road
        case gravel
        case mtb
    }

    public let id: String
    public let name: String
    public let kind: Kind
    /// De mayor a menor.
    public let chainrings: [Int]
    /// De menor a mayor.
    public let cogs: [Int]

    /// Circunferencia de rueda 700×28c, en metros.
    public static let roadWheelCircumference = 2.105

    public init(id: String, name: String, kind: Kind, chainrings: [Int], cogs: [Int]) {
        self.id = id
        self.name = name
        self.kind = kind
        self.chainrings = chainrings
        self.cogs = cogs
    }

    /// El de la primera configuración: carretera Shimano 2×12, 50/34 con 11-34.
    public static let `default` = road2x12

    public static let road2x12 = DrivetrainPreset(
        id: "carretera-2x12", name: "Shimano 2×12 · 50/34 · 11-34", kind: .road,
        chainrings: [50, 34], cogs: [11, 12, 13, 14, 15, 17, 19, 21, 24, 27, 30, 34])
    public static let road52x36 = DrivetrainPreset(
        id: "carretera-52-36-11-30", name: "Shimano 2×12 · 52/36 · 11-30", kind: .road,
        chainrings: [52, 36], cogs: [11, 12, 13, 14, 15, 16, 17, 19, 21, 24, 27, 30])
    public static let sram48x35 = DrivetrainPreset(
        id: "sram-48-35-10-33", name: "SRAM AXS 2×12 · 48/35 · 10-33", kind: .road,
        chainrings: [48, 35], cogs: [10, 11, 12, 13, 14, 15, 17, 19, 21, 24, 28, 33])
    /// Gravel Shimano GRX 1×12, plato 40 con 10-51 (el de la Grizl del usuario; cassette por confirmar).
    public static let grx1x12 = DrivetrainPreset(
        id: "grx-1x12", name: "Shimano GRX 1×12 · 40 · 10-51", kind: .gravel,
        chainrings: [40], cogs: [10, 12, 14, 16, 18, 21, 24, 28, 33, 39, 45, 51])
    public static let xplr1x12 = DrivetrainPreset(
        id: "xplr-1x12", name: "SRAM XPLR 1×12 · 40 · 10-44", kind: .gravel,
        chainrings: [40], cogs: [10, 11, 13, 15, 17, 19, 21, 24, 28, 32, 38, 44])
    public static let eagle1x12 = DrivetrainPreset(
        id: "sram-eagle-1x12", name: "SRAM Eagle 1×12 · 32 · 10-50", kind: .mtb,
        chainrings: [32], cogs: [10, 12, 14, 16, 18, 21, 24, 28, 32, 36, 42, 50])

    public static let all: [DrivetrainPreset] = [road2x12, road52x36, sram48x35, grx1x12, xplr1x12, eagle1x12]
}
