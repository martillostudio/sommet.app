import SommetKit
import SwiftData
import Testing

@testable import SommetData

@MainActor
@Suite("Edición del perfil (primera configuración y Ajustes)")
struct EdicionPerfilTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try Almacen.contenedor(enMemoria: true)
    }

    @Test("Carga el perfil con coma decimal")
    func carga() throws {
        let perfil = try RepositorioPerfil(context: context).perfil()
        perfil.pesoKg = 71.5
        perfil.fcMax = 186
        let edicion = EdicionPerfil()
        edicion.cargar(perfil)
        #expect(edicion.peso == "71,5")
        #expect(edicion.ftp == "185")
        #expect(edicion.fcMax == "186")
        #expect(edicion.fcReposo == "")
    }

    @Test("Guardar escribe el perfil en el almacén")
    func guarda() throws {
        let edicion = EdicionPerfil()
        edicion.nombre = "Aitor"
        edicion.peso = "70,5"
        edicion.ftp = "201"
        edicion.fcMax = "188"
        #expect(edicion.guardar(en: context))
        #expect(edicion.guardado)
        #expect(edicion.errores.isEmpty)

        let perfil = try RepositorioPerfil(context: context).perfil()
        #expect(perfil.nombre == "Aitor")
        #expect(perfil.pesoKg == 70.5)
        #expect(perfil.ftp == 201)
        #expect(perfil.fcMax == 188)
        #expect(perfil.fcReposo == nil)
    }

    @Test("Con errores no guarda y dice qué hacer")
    func errores() throws {
        let edicion = EdicionPerfil()
        edicion.peso = "70"
        edicion.ftp = "9000"
        #expect(!edicion.guardar(en: context))
        #expect(edicion.errores == [ErrorPerfil.ftp.mensaje])
        #expect(try RepositorioPerfil(context: context).perfil().ftp == 185)
    }
}
