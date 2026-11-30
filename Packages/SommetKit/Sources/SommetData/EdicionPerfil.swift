import Foundation
import Observation
import SommetKit
import SwiftData

/// Estado del formulario del perfil (primera configuración y Ajustes): los textos que escribe
/// el usuario, los errores y el guardado. Lee y valida con `DatosPerfil.leer` (SommetKit).
@MainActor
@Observable
public final class EdicionPerfil {
    public var nombre = ""
    public var peso = ""
    public var ftp = ""
    public var fcMax = ""
    public var fcReposo = ""
    public private(set) var errores: [String] = []
    public private(set) var guardado = false

    public init() {}

    public func cargar(_ perfil: Perfil) {
        nombre = perfil.nombre
        peso = Formato.decimal(perfil.pesoKg, cifras: 1)
        ftp = String(perfil.ftp)
        fcMax = perfil.fcMax.map(String.init) ?? ""
        fcReposo = perfil.fcReposo.map(String.init) ?? ""
        errores = []
        guardado = false
    }

    /// Guarda si todo es correcto. Devuelve `true` si se guardó.
    @discardableResult
    public func guardar(en context: ModelContext) -> Bool {
        switch DatosPerfil.leer(nombre: nombre, peso: peso, ftp: ftp, fcMax: fcMax, fcReposo: fcReposo) {
        case .failure(let e):
            errores = e.errores.map(\.mensaje)
            guardado = false
            return false
        case .success(let datos):
            do {
                let repo = RepositorioPerfil(context: context)
                let perfil = try repo.perfil()
                perfil.nombre = datos.nombre
                perfil.pesoKg = datos.pesoKg
                perfil.ftp = datos.ftp
                perfil.fcMax = datos.fcMax
                perfil.fcReposo = datos.fcReposo
                try repo.guardar()
                errores = []
                guardado = true
                return true
            } catch {
                errores = [
                    "No se pudo guardar el perfil. Cierra la app y vuelve a abrirla; si sigue, revisa el espacio libre."
                ]
                guardado = false
                return false
            }
        }
    }
}
