import Testing

@testable import SommetKit

@Suite("Bytes en hexadecimal")
struct BytesTests {
    @Test("Lee bytes separados por espacios, como salen en el log")
    func conEspacios() {
        #expect([UInt8](hex: "19 10 64") == [0x19, 0x10, 0x64])
    }

    @Test("Lee bytes juntos y en minúsculas")
    func juntos() {
        #expect([UInt8](hex: "ff0a") == [0xFF, 0x0A])
    }

    @Test("Cadena vacía = sin bytes")
    func vacia() {
        #expect([UInt8](hex: "") == [])
    }

    @Test("Rechaza texto que no es hexadecimal o cifras sueltas")
    func invalida() {
        #expect([UInt8](hex: "1G") == nil)
        #expect([UInt8](hex: "123") == nil)
    }

    @Test("Ida y vuelta con hexString")
    func idaYVuelta() {
        let bytes: [UInt8] = [0x00, 0x7F, 0x80, 0xFF]
        #expect([UInt8](hex: bytes.hexString) == bytes)
        #expect(bytes.hexString == "00 7F 80 FF")
    }
}
