import Foundation
import Security

/// Secretos (claves de API, tokens) en el Llavero del sistema: nunca en SwiftData ni en las preferencias.
public enum Llavero {
    static let servicio = "app.sommet"

    public static func guardar(_ valor: String, cuenta: String) {
        borrar(cuenta: cuenta)
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
            kSecValueData as String: Data(valor.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        SecItemAdd(consulta as CFDictionary, nil)
    }

    public static func leer(cuenta: String) -> String? {
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var resultado: AnyObject?
        guard SecItemCopyMatching(consulta as CFDictionary, &resultado) == errSecSuccess,
            let datos = resultado as? Data
        else { return nil }
        return String(data: datos, encoding: .utf8)
    }

    public static func borrar(cuenta: String) {
        let consulta: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicio,
            kSecAttrAccount as String: cuenta,
        ]
        SecItemDelete(consulta as CFDictionary)
    }
}
