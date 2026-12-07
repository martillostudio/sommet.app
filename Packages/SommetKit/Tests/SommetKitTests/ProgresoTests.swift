import Foundation
import Testing

@testable import SommetKit

@Suite("Progreso: comparar sesiones y evolución del FTP")
struct ProgresoTests {
    static func dia(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_796_000_000 + Double(n) * 86_400) }

    static func sesion(
        _ id: String, _ nombre: String, dia: Int, np: Double? = 150, fc: Double? = 130, cadencia: Double? = 88,
        tss: Double? = 50, duracion: Double = 3600
    ) -> DatosSesion {
        DatosSesion(
            id: id, fecha: Self.dia(dia), nombre: nombre, duracion: duracion, tss: tss, potenciaNormalizada: np,
            fcMedia: fc, cadenciaMedia: cadencia)
    }

    @Test("La anterior es la última de antes con el mismo nombre (sin mirar mayúsculas ni espacios)")
    func anterior() {
        let todas = [
            Self.sesion("a", "Z2 60'", dia: 1),
            Self.sesion("b", "Tempo 3×10'", dia: 2),
            Self.sesion("c", " z2 60' ", dia: 3),
            Self.sesion("d", "Z2 60'", dia: 5),
            Self.sesion("e", "Z2 60'", dia: 7),
        ]
        #expect(Progreso.anterior(a: todas[3], entre: todas)?.id == "c")
        #expect(Progreso.anterior(a: todas[0], entre: todas) == nil)
        #expect(Progreso.anterior(a: todas[1], entre: todas) == nil)
    }

    @Test("Los rodajes libres no se comparan entre sí")
    func rodajeLibre() {
        let todas = [Self.sesion("a", "Rodaje libre", dia: 1), Self.sesion("b", "Rodaje libre", dia: 2)]
        #expect(Progreso.anterior(a: todas[1], entre: todas) == nil)
    }

    @Test("Comparar: misma potencia con menos pulso es mejor; eficiencia NP/FC")
    func comparar() {
        let antes = Self.sesion("a", "Z2", dia: 1, np: 150, fc: 135, cadencia: 85, tss: 50)
        let ahora = Self.sesion("b", "Z2", dia: 8, np: 152, fc: 128, cadencia: 90, tss: 51)
        let filas = Progreso.comparar(ahora, con: antes)
        #expect(filas.map(\.etiqueta) == ["NP", "Pulso medio", "Eficiencia", "Cadencia", "TSS", "Tiempo"])

        let np = filas[0]
        #expect(np.ahora == "152\u{00A0}W")
        #expect(np.antes == "150\u{00A0}W")
        #expect(np.diferencia == "+2\u{00A0}W")
        #expect(np.mejora == true)

        let pulso = filas[1]
        #expect(pulso.diferencia == "\u{2212}7\u{00A0}ppm")
        #expect(pulso.mejora == true)

        let eficiencia = filas[2]
        #expect(eficiencia.ahora == "1,19\u{00A0}W/ppm")
        #expect(eficiencia.antes == "1,11\u{00A0}W/ppm")
        #expect(eficiencia.diferencia == "+0,08\u{00A0}W/ppm")
        #expect(eficiencia.mejora == true)

        #expect(filas[3].mejora == nil)  // la cadencia no es mejor ni peor
        #expect(filas[5].diferencia == "0:00")
    }

    @Test("Sin un dato en alguna de las dos, esa fila no sale; sin diferencia, ni mejor ni peor")
    func faltan() {
        let antes = Self.sesion("a", "Z2", dia: 1, np: 150, fc: nil)
        let ahora = Self.sesion("b", "Z2", dia: 8, np: 150, fc: 130)
        let filas = Progreso.comparar(ahora, con: antes)
        #expect(!filas.contains { $0.etiqueta == "Pulso medio" || $0.etiqueta == "Eficiencia" })
        #expect(filas.first { $0.etiqueta == "NP" }?.mejora == nil)
        #expect(filas.first { $0.etiqueta == "NP" }?.diferencia == "0\u{00A0}W")
    }

    @Test("Evolución del FTP: solo los cambios, en orden, con cuánto cambió")
    func evolucionFTP() {
        let puntos: [(fecha: Date, ftp: Int)] = [
            (Self.dia(10), 190), (Self.dia(1), 180), (Self.dia(3), 180), (Self.dia(20), 190), (Self.dia(30), 186),
        ]
        let cambios = Progreso.evolucionFTP(puntos)
        #expect(cambios.map(\.ftp) == [180, 190, 186])
        #expect(cambios.map(\.cambio) == [nil, 10, -4])
        #expect(cambios.map(\.fecha) == [Self.dia(1), Self.dia(10), Self.dia(30)])
        #expect(Progreso.evolucionFTP([]).isEmpty)
    }
}
