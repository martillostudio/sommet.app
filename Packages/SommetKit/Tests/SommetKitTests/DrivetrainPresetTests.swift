import Testing

@testable import SommetKit

@Suite("Desarrollos predefinidos")
struct DrivetrainPresetTests {
    @Test("Por defecto: carretera 2×12, 50/34 con 11-34")
    func porDefecto() {
        let d = DrivetrainPreset.default
        #expect(d.chainrings == [50, 34])
        #expect(d.cogs.first == 11)
        #expect(d.cogs.last == 34)
        #expect(d.cogs.count == 12)
    }

    @Test("Incluye el gravel GRX 1×12 de 40 con 10-51")
    func grx() throws {
        let d = try #require(DrivetrainPreset.all.first { $0.id == "grx-1x12" })
        #expect(d.chainrings == [40])
        #expect(d.cogs.count == 12)
        #expect(d.cogs.first == 10)
        #expect(d.cogs.last == 51)
    }

    @Test("Ids únicos; piñones de menor a mayor; platos de mayor a menor")
    func coherentes() {
        let ids = DrivetrainPreset.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for d in DrivetrainPreset.all {
            #expect(d.cogs == d.cogs.sorted(), "\(d.id)")
            #expect(d.chainrings == d.chainrings.sorted(by: >), "\(d.id)")
        }
    }
}
