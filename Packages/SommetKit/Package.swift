// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SommetKit",
    defaultLocalization: "es",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        // Lógica pura: protocolos (bytes ↔ structs), física, entrenos, sesión, plan, formatos.
        // Regla de oro: sin CoreBluetooth, SwiftUI ni SwiftData (lo vigila un test).
        .library(name: "SommetKit", targets: ["SommetKit"]),
        // Capa fina de CoreBluetooth y dispositivos simulados.
        .library(name: "SommetBluetooth", targets: ["SommetBluetooth"]),
        // Modelos SwiftData y repositorios.
        .library(name: "SommetData", targets: ["SommetData"]),
        // Tokens de marca y componentes SwiftUI.
        .library(name: "SommetDesign", targets: ["SommetDesign"]),
        // intervals.icu, Strava, Garmin y cola de subidas.
        .library(name: "SommetConnectors", targets: ["SommetConnectors"]),
        // Codificador FIT propio (el SDK de Garmin tiene una licencia incompatible con la GPL).
        .library(name: "SommetFIT", targets: ["SommetFIT"]),
    ],
    targets: [
        .target(name: "SommetKit"),
        .target(name: "SommetBluetooth", dependencies: ["SommetKit"]),
        .target(name: "SommetData", dependencies: ["SommetKit"]),
        .target(name: "SommetDesign", dependencies: ["SommetKit"], resources: [.copy("Fuentes")]),
        .target(name: "SommetConnectors", dependencies: ["SommetKit", "SommetData", "SommetFIT"]),
        .target(name: "SommetFIT", dependencies: ["SommetKit"]),

        .testTarget(name: "SommetKitTests", dependencies: ["SommetKit"], resources: [.copy("Recursos")]),
        .testTarget(name: "SommetBluetoothTests", dependencies: ["SommetBluetooth", "SommetKit"]),
        .testTarget(name: "SommetDataTests", dependencies: ["SommetData", "SommetKit"]),
        .testTarget(name: "SommetDesignTests", dependencies: ["SommetDesign", "SommetKit"]),
        .testTarget(name: "SommetConnectorsTests", dependencies: ["SommetConnectors", "SommetKit", "SommetData"]),
        .testTarget(name: "SommetFITTests", dependencies: ["SommetFIT", "SommetKit"]),
    ]
)
