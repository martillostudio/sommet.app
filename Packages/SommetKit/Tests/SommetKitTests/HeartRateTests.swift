import Testing

@testable import SommetKit

@Suite("Pulsómetro (Heart Rate Measurement 0x2A37)")
struct HeartRateTests {
    private func medida(_ hex: String) throws -> HeartRateMeasurement {
        try HeartRateMeasurement(parsing: try #require([UInt8](hex: hex)))
    }

    @Test("Pulso en 8 bits, sin sensor de contacto")
    func ochoBits() throws {
        let m = try medida("00 48")
        #expect(m.bpm == 72)
        #expect(m.skinContact == nil)
        #expect(m.rrIntervals.isEmpty)
        #expect(m.energyExpendedKJ == nil)
    }

    @Test("Pulso en 16 bits")
    func dieciseisBits() throws {
        #expect(try medida("01 2C 01").bpm == 300)
        #expect(try medida("01 8C 00").bpm == 140)
    }

    @Test("Contacto con la piel: soportado y detectado, soportado y sin contacto")
    func contacto() throws {
        #expect(try medida("06 48").skinContact == true)
        #expect(try medida("04 00").skinContact == false)
        // Bit 1 sin el bit 2 (soportado) no significa nada.
        #expect(try medida("02 48").skinContact == nil)
    }

    @Test("Un intervalo RR en 1/1024 s (como manda una banda de pecho)")
    func unRR() throws {
        let m = try medida("16 4B 2F 03")
        #expect(m.bpm == 75)
        #expect(m.skinContact == true)
        #expect(m.rrIntervals.count == 1)
        #expect(abs(m.rrIntervals[0] - 815.0 / 1024) < 1e-9)
    }

    @Test("Varios RR y energía gastada")
    func variosRRyEnergia() throws {
        // flags 0x18: energía (bit 3) + RR (bit 4); 120 ppm; 25 kJ; RR 512 y 520
        let m = try medida("18 78 19 00 00 02 08 02")
        #expect(m.bpm == 120)
        #expect(m.energyExpendedKJ == 25)
        #expect(m.rrIntervals == [0.5, 520.0 / 1024])
    }

    @Test("Un RR de 0 no es un latido: se descarta")
    func rrCero() throws {
        #expect(try medida("16 4B 00 00 2F 03").rrIntervals == [815.0 / 1024])
    }

    @Test("Un byte suelto al final de los RR se ignora")
    func rrIncompleto() throws {
        #expect(try medida("10 4B 2F 03 01").rrIntervals == [815.0 / 1024])
    }

    @Test("Lectura válida: con pulso y sin «sin contacto»")
    func valida() throws {
        #expect(try medida("06 48").reading == 72)
        #expect(try medida("00 48").reading == 72)
        #expect(try medida("04 48").reading == nil)  // banda sin contacto
        #expect(try medida("06 00").reading == nil)  // 0 ppm
    }

    @Test("Mensajes vacíos o cortados dan error")
    func errores() {
        #expect(throws: ParseError.empty) { try HeartRateMeasurement(parsing: []) }
        #expect(throws: ParseError.truncated(needed: 1, offset: 1)) { try HeartRateMeasurement(parsing: [0x00]) }
        #expect(throws: ParseError.truncated(needed: 2, offset: 1)) { try HeartRateMeasurement(parsing: [0x01, 0x48]) }
    }
}
