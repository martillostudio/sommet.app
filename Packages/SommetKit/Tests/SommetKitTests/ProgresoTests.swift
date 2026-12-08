import Foundation
import Testing

@testable import SommetKit

@Suite("Progreso: comparar sesiones y evolución del FTP")
struct ProgresoTests {
    static func dia(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_796_000_000 + Double(n) * 86_400) }

    static func sesion(
        _ id: String, _ nombre: String, dia: Int, np: Double? = 150, fc: Double? = 130, cadencia: Double? = 88,
        tss: Double? = 50, duracion: Double = 3600, entreno: String? = nil
    ) -> DatosSesion {
        DatosSesion(
            id: id, fecha: Self.dia(dia), nombre: nombre, duracion: duracion, tss: tss, potenciaNormalizada: np,
            fcMedia: fc, cadenciaMedia: cadencia, entrenoID: entreno)
    }

    @Test("Con id de entreno, la anterior es la del mismo entreno aunque se llame distinto")
    func anteriorPorEntreno() {
        let todas = [
            Self.sesion("a", "Mi Z2", dia: 1, entreno: "guardado-1"),
            Self.sesion("b", "Z2 60'", dia: 2, entreno: "z2-60"),
            Self.sesion("c", "Z2 casero", dia: 3, entreno: "guardado-1"),
            Self.sesion("d", "Mi Z2", dia: 4, entreno: "guardado-2"),
        ]
        #expect(Progreso.anterior(a: todas[2], entre: todas)?.id == "a")
        // Mismo nombre, otro entreno: no se compara.
        #expect(Progreso.anterior(a: todas[3], entre: todas) == nil)
    }

    @Test("Una sesión sin id (antigua, ruta) se compara por nombre con las que tampoco tienen id")
    func anteriorSinId() {
        let todas = [
            Self.sesion("a", "Angliru", dia: 1),
            Self.sesion("b", "Angliru", dia: 2, entreno: "guardado-9"),
            Self.sesion("c", "Angliru", dia: 3),
            Self.sesion("d", "Z2 60'", dia: 4),
            Self.sesion("e", "Z2 60'", dia: 5, entreno: "z2-60"),
        ]
        #expect(Progreso.anterior(a: todas[2], entre: todas)?.id == "a")
        // Con id, una de antes sin id y el mismo nombre también vale (sesiones de antes de guardar el id).
        #expect(Progreso.anterior(a: todas[4], entre: todas)?.id == "d")
    }

    @Test("El entreno de una sesión: el de su archivo y, si no lo tiene, el de la biblioteca con ese nombre")
    func entrenoDeSesion() throws {
        let tempo = try #require(Workout.library.first { $0.id == "tempo-3x10" })
        #expect(Workout.idDeSesion(grabado: "guardado-5", nombre: tempo.name) == "guardado-5")
        #expect(Workout.idDeSesion(grabado: nil, nombre: tempo.name) == "tempo-3x10")
        #expect(Workout.idDeSesion(grabado: nil, nombre: "Angliru") == nil)
        #expect(Workout.idDeSesion(grabado: "", nombre: "Rodaje libre") == nil)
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
