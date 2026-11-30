import Testing

@testable import SommetKit

@Suite("Datos del perfil")
struct PerfilValidacionTests {
    let valido = DatosPerfil(nombre: "", pesoKg: 72, ftp: 185, fcMax: 185, fcReposo: 50)

    @Test("Un perfil normal no tiene errores")
    func valido_() {
        #expect(valido.errores.isEmpty)
    }

    @Test("FTP, peso y pulso fuera de lo razonable dan un error que dice qué hacer")
    func fueraDeRango() {
        var d = valido
        d.ftp = 20
        d.pesoKg = 400
        d.fcMax = 300
        #expect(Set(d.errores) == [.ftp, .peso, .fcMax])
        #expect(ErrorPerfil.ftp.mensaje.contains("50") && ErrorPerfil.ftp.mensaje.contains("600"))
    }

    @Test("El pulso en reposo tiene que ser menor que el máximo")
    func reposo() {
        var d = valido
        d.fcMax = 120
        d.fcReposo = 125
        #expect(d.errores.contains(.reposoMayorQueMax))
    }

    @Test("Pulso máximo y en reposo son opcionales")
    func opcionales() {
        var d = valido
        d.fcMax = nil
        d.fcReposo = nil
        #expect(d.errores.isEmpty)
    }
}

@Suite("Leer cifras escritas por el usuario")
struct LeerCifrasTests {
    @Test("Acepta coma o punto decimal y espacios")
    func decimal() {
        #expect(Formato.leerDecimal("71,5") == 71.5)
        #expect(Formato.leerDecimal(" 71.5 ") == 71.5)
        #expect(Formato.leerDecimal("185") == 185)
        #expect(Formato.leerDecimal("") == nil)
        #expect(Formato.leerDecimal("abc") == nil)
        #expect(Formato.leerDecimal("7,1,5") == nil)
    }

    @Test("Enteros: redondea lo que tenga decimales")
    func entero() {
        #expect(Formato.leerEntero("185") == 185)
        #expect(Formato.leerEntero("184,6") == 185)
        #expect(Formato.leerEntero("x") == nil)
    }
}

@Suite("Leer el formulario del perfil")
struct LeerPerfilTests {
    @Test("Textos correctos → datos")
    func correcto() throws {
        let r = DatosPerfil.leer(nombre: " Aitor ", peso: "71,5", ftp: "190", fcMax: "186", fcReposo: "")
        let d = try r.get()
        #expect(d == DatosPerfil(nombre: "Aitor", pesoKg: 71.5, ftp: 190, fcMax: 186, fcReposo: nil))
    }

    @Test("Lo que no es un número cuenta como error de ese campo")
    func incorrecto() {
        let r = DatosPerfil.leer(nombre: "", peso: "setenta", ftp: "", fcMax: "x", fcReposo: "50")
        guard case .failure(let e) = r else {
            Issue.record("debería fallar")
            return
        }
        #expect(Set(e.errores) == [.peso, .ftp, .fcMax])
    }

    @Test("Números fuera de rango también fallan")
    func fueraDeRango() {
        guard case .failure(let e) = DatosPerfil.leer(nombre: "", peso: "70", ftp: "900", fcMax: "", fcReposo: "")
        else {
            Issue.record("debería fallar")
            return
        }
        #expect(e.errores == [.ftp])
    }
}
