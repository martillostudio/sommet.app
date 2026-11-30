import Testing

@testable import SommetKit

private let concedido = ControlPointResponse(requestOpcode: 0x00, result: .success)
private let rechazado = ControlPointResponse(requestOpcode: 0x00, result: .controlNotPermitted)

@Suite("Control del rodillo")
struct FTMSControllerTests {
    @Test("Al conectar pide control y, concedido, pone el rodillo en llano")
    func primeraConexion() {
        var c = FTMSController()
        #expect(c.controlPointReady() == [.requestControl])
        #expect(c.state == .requestingControl)

        let r = c.receive(concedido)
        #expect(r.commands == [TrainerTarget.flat.command])
        #expect(r.notice == .controlGranted)
        #expect(c.state == .inControl)
        #expect(c.target == .flat)
    }

    @Test("Con control, un objetivo nuevo se manda directamente")
    func conControl() {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        #expect(c.apply(.targetPower(watts: 150)) == [.setTargetPower(watts: 150)])
        #expect(c.target == .targetPower(watts: 150))
    }

    @Test("No repite un objetivo que daría los mismos bytes")
    func sinRepetir() {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        _ = c.apply(.simulation(.init(gradePercent: 2)))
        #expect(c.apply(.simulation(.init(gradePercent: 2.001))) == [])
    }

    @Test("Sin control, un objetivo pide antes el control y espera")
    func sinControl() {
        var c = FTMSController()
        #expect(c.apply(.targetPower(watts: 200)) == [.requestControl])
        // Mientras espera, otro objetivo sustituye al pendiente sin pedir control otra vez.
        #expect(c.apply(.targetPower(watts: 210)) == [])
        #expect(c.receive(concedido).commands == [.setTargetPower(watts: 210)])
    }

    @Test("Si otra app tiene el control, lo dice con un mensaje claro")
    func otraApp() {
        var c = FTMSController()
        _ = c.controlPointReady()
        let r = c.receive(rechazado)
        #expect(r.commands.isEmpty)
        #expect(r.notice == .anotherAppHasControl)
        #expect(c.state == .rejected)
        #expect(FTMSController.Notice.anotherAppHasControl.message.contains("Zwift"))
    }

    @Test("Al reconectar recupera el último objetivo")
    func reconexion() {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        _ = c.apply(.targetPower(watts: 180))
        c.disconnected()
        #expect(c.state == .noControl)
        #expect(c.controlPointReady() == [.requestControl])
        #expect(c.receive(concedido).commands == [.setTargetPower(watts: 180)])
    }

    @Test("Olvidar el objetivo hace que la próxima conexión empiece en llano")
    func olvidar() {
        var c = FTMSController()
        _ = c.apply(.targetPower(watts: 180))
        c.disconnected()
        c.forgetTarget()
        _ = c.controlPointReady()
        #expect(c.receive(concedido).commands == [TrainerTarget.flat.command])
    }

    @Test("Perder el control (estado 0xFF) obliga a pedirlo de nuevo")
    func controlPerdidoPorEstado() {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        #expect(c.receive(MachineStatus.controlPermissionLost) == .controlLost)
        #expect(c.apply(.targetPower(watts: 100)) == [.requestControl])
    }

    @Test("Un comando rechazado por falta de permiso también pierde el control")
    func controlPerdidoPorRespuesta() throws {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        let r = c.receive(try ControlPointResponse(parsing: [0x80, 0x05, 0x05]))
        #expect(r.notice == .controlLost)
        #expect(c.state == .noControl)
    }

    @Test("Otros rechazos se avisan pero se conserva el control")
    func otroRechazo() throws {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        let r = c.receive(try ControlPointResponse(parsing: [0x80, 0x11, 0x03]))
        #expect(r.notice == .commandRejected(opcode: 0x11, result: .invalidParameter))
        #expect(c.state == .inControl)
    }

    @Test("Las respuestas OK a comandos normales no cambian nada")
    func okNormal() throws {
        var c = FTMSController()
        _ = c.controlPointReady()
        _ = c.receive(concedido)
        let r = c.receive(try ControlPointResponse(parsing: [0x80, 0x11, 0x01]))
        #expect(r.commands.isEmpty)
        #expect(r.notice == nil)
    }
}
