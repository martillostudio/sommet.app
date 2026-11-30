import Testing

@testable import SommetKit

@Suite("Clasificar dispositivos")
struct DeviceKindTests {
    @Test("Por servicio anunciado")
    func porServicio() {
        #expect(DeviceKind(name: nil, advertisedServices: ["1826"]) == .trainer)
        #expect(DeviceKind(name: nil, advertisedServices: ["FC82"]) == .controller)
        #expect(DeviceKind(name: nil, advertisedServices: ["180D"]) == .heartRate)
    }

    @Test("Ignora mayúsculas en los servicios")
    func minusculas() {
        #expect(DeviceKind(name: nil, advertisedServices: ["fc82"]) == .controller)
    }

    @Test("Por nombre si no anuncia servicios")
    func porNombre() {
        #expect(DeviceKind(name: "KICKR CORE 7A53", advertisedServices: []) == .trainer)
        #expect(DeviceKind(name: "Zwift Click", advertisedServices: []) == .controller)
        #expect(DeviceKind(name: "Zwift Ride", advertisedServices: []) == .controller)
    }

    @Test("Lo demás es «otro»")
    func otro() {
        #expect(DeviceKind(name: "AirPods", advertisedServices: ["180F"]) == .other)
        #expect(DeviceKind(name: nil, advertisedServices: []) == .other)
    }
}
