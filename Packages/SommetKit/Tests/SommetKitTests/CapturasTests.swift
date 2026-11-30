import Testing

@testable import SommetKit

/// Mensajes **reales** capturados con el hardware del usuario (Kickr Core 2 y dos Zwift Click V2).
/// Los bytes se copian tal cual del log (`make captura`). Si un cambio rompe uno de estos tests,
/// la app dejaría de entender al aparato de verdad.
@Suite("Capturas reales")
struct CapturasTests {
    private func bytes(_ hex: String) throws -> [UInt8] {
        try #require([UInt8](hex: hex))
    }

    // MARK: Zwift Click V2 — 19-nov (laboratorio taylor-zwift)

    @Test("Click: batería al 100 % (19-nov)")
    func clickBateria() throws {
        #expect(try ZwiftClickMessage(parsing: bytes("19 10 64")) == .battery(percent: 100))
    }

    @Test("Click: mensaje 0xFF de estado interno, que no es protobuf (19-nov)")
    func clickEstadoInterno() throws {
        let raw = try bytes("FF 03 00 0A 21 03 33 A6")
        #expect(try ZwiftClickMessage(parsing: raw) == .other(opcode: 0xFF, payload: Array(raw.dropFirst())))
    }

    // MARK: Banda de pecho Magene «63507-1» — 30-nov

    @Test("Banda Magene sin contacto con la piel: 0 ppm, sin lectura y RR vacío (30-nov)")
    func mageneSinContacto() throws {
        // flags 0x14: pulso en 8 bits, sensor de contacto sin contacto, trae RR; RR = 0 (no es un latido).
        let m = try HeartRateMeasurement(parsing: bytes("14 00 00 00"))
        #expect(m.bpm == 0)
        #expect(m.skinContact == false)
        #expect(m.reading == nil)
        #expect(m.rrIntervals.isEmpty)
    }

    @Test("Click izquierdo: A y ← en el mismo mensaje, mapa 0xFFFFFFEE (19-nov)")
    func clickDosBotones() {
        var agg = ZwiftButtonAggregator<Int>()
        let pressed = ZwiftButton(rawValue: ~UInt32(0xFFFF_FFEE) & ZwiftButton.all.rawValue)
        #expect(pressed == [.a, .left])
        #expect(agg.update(source: 1, pressed: pressed, at: 0) == [.a, .left])
    }
}
