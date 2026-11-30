import Foundation
import Testing

/// CLAUDE.md, regla de oro: lo que traduce bytes, calcula o decide vive en SommetKit
/// y no importa CoreBluetooth, SwiftUI ni SwiftData.
@Suite("Regla de oro")
struct ReglaDeOroTests {
    static let prohibidos = ["CoreBluetooth", "SwiftUI", "SwiftData", "UIKit", "AppKit"]

    @Test("SommetKit no importa frameworks de UI, Bluetooth ni persistencia")
    func sinImportsProhibidos() throws {
        let fuentes = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // SommetKitTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // SommetKit (paquete)
            .appendingPathComponent("Sources/SommetKit")

        let enumerador = try #require(FileManager.default.enumerator(at: fuentes, includingPropertiesForKeys: nil))
        var revisados = 0
        var infracciones: [String] = []
        for case let archivo as URL in enumerador where archivo.pathExtension == "swift" {
            revisados += 1
            let texto = try String(contentsOf: archivo, encoding: .utf8)
            for linea in texto.split(separator: "\n") {
                let palabras = linea.trimmingCharacters(in: .whitespaces).split(separator: " ")
                guard let i = palabras.firstIndex(of: "import"), i + 1 < palabras.count else { continue }
                let modulo = palabras[i + 1].split(separator: ".").first.map(String.init) ?? ""
                if Self.prohibidos.contains(modulo) {
                    infracciones.append("\(archivo.lastPathComponent): \(linea)")
                }
            }
        }
        #expect(revisados > 0, "No se encontraron fuentes en \(fuentes.path)")
        #expect(infracciones.isEmpty, "Imports prohibidos en SommetKit: \(infracciones)")
    }
}
