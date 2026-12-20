import Foundation
import Testing

@testable import SommetKit

/// La semana se pone al día sola: lo que no se hizo sigue desde hoy, lo adelantado cuenta como hecho.
@Suite("Plan al día")
struct PuestaAlDiaTests {
    typealias Pieza = PuestaAlDia.Pieza

    /// Semana tipo del invierno (la 5), con el lunes 7-dic: martes SS, miércoles Z2 cadencias, viernes Z2
    /// con fuerza y domingo la larga.
    static let semana: [Pieza] = [
        Pieza(fecha: diaPlan(1), workoutID: "ss-2x20"), Pieza(fecha: diaPlan(2), workoutID: "z2-cadencias-60"),
        Pieza(fecha: diaPlan(4), workoutID: "z2-fuerza-75"), Pieza(fecha: diaPlan(6), workoutID: "z2-120-cadencias"),
    ]

    func calcular(
        _ piezas: [Pieza] = semana, hoy: Date, hechas: [(Int, String?)] = [], salidas: [Int] = [],
        dias: Set<Int>? = nil
    ) -> [PuestaAlDia.Resultado] {
        let situacion = SituacionPlan(
            hoy: hoy, hechas: hechas.map { .init(fecha: diaPlan($0.0, hora: 18), workoutID: $0.1) },
            salidas: salidas.map {
                .init(fecha: diaPlan($0, hora: 18).addingTimeInterval(120), segundos: 3600, tss: 40)
            })
        return PuestaAlDia.calcular(
            piezas, lunes: diaPlan(), hoy: hoy, situacion: situacion, dias: dias, calendario: calendarioPlan)
    }

    func textos(_ r: [PuestaAlDia.Resultado], piezas: [Pieza] = semana, hoy: Date) -> [String] {
        PuestaAlDia.ajustes(piezas, r, hoy: hoy, calendario: calendarioPlan).map(\.texto)
    }

    static func pendiente(_ d: Int) -> PuestaAlDia.Resultado { .init(fecha: diaPlan(d), estado: .pendiente) }
    static func hecha(_ prevista: Int, el d: Int) -> PuestaAlDia.Resultado {
        .init(fecha: diaPlan(d, hora: 18), estado: .hecha(diaPlan(d, hora: 18)))
    }

    @Test("Todo a su día: no cambia nada")
    func alDia() {
        let r = calcular(hoy: diaPlan(1, hora: 8))
        #expect(r == [1, 2, 4, 6].map(Self.pendiente))
        #expect(textos(r, hoy: diaPlan(1, hora: 8)).isEmpty)
    }

    @Test("Ayer no se hizo: hoy toca lo de ayer y lo de hoy pasa a mañana, en el mismo orden")
    func ayerNo() {
        let hoy = diaPlan(2, hora: 8)
        let r = calcular(hoy: hoy)
        #expect(r == [2, 3, 4, 6].map(Self.pendiente))
        #expect(
            textos(r, hoy: hoy) == [
                "SS 2×20' pasa del martes al miércoles: no se hizo.",
                "Z2 60' cadencias pasa del miércoles al jueves: va detrás de SS 2×20', que quedó pendiente.",
            ])
    }

    @Test("Lo atrasado hecho hoy: lo de hoy pasa a mañana (un entreno por día)")
    func atrasadoHechoHoy() {
        let r = calcular(hoy: diaPlan(2, hora: 20), hechas: [(2, "ss-2x20")])
        #expect(r == [Self.hecha(1, el: 2), Self.pendiente(3), Self.pendiente(4), Self.pendiente(6)])
    }

    @Test("Adelantar: el del viernes hecho el jueves cuenta como hecho y el viernes queda libre")
    func adelantar() {
        let hoy = diaPlan(3, hora: 20)
        let r = calcular(hoy: hoy, hechas: [(1, "ss-2x20"), (2, "z2-cadencias-60"), (3, "z2-fuerza-75")])
        #expect(r == [Self.hecha(1, el: 1), Self.hecha(2, el: 2), Self.hecha(4, el: 3), Self.pendiente(6)])
        #expect(textos(r, hoy: hoy) == ["Z2 75' con 6×3' de fuerza adelantado: hecho el jueves (tocaba el viernes)."])
    }

    @Test("Adelantar la larga del domingo al sábado sin haber hecho la del viernes: el viernes sigue pendiente")
    func adelantarSaltando() {
        let r = calcular(
            hoy: diaPlan(5, hora: 20), hechas: [(1, "ss-2x20"), (2, "z2-cadencias-60"), (5, "z2-120-cadencias")])
        // El viernes no se hizo y el sábado ya se entrenó: pasa al domingo.
        #expect(r == [Self.hecha(1, el: 1), Self.hecha(2, el: 2), Self.pendiente(6), Self.hecha(6, el: 5)])
    }

    @Test("Nunca dos días duros seguidos: el duro de detrás se corre un día más")
    func dosDuros() {
        let piezas = [
            Pieza(fecha: diaPlan(1), workoutID: "ss-3x15"), Pieza(fecha: diaPlan(2), workoutID: "z2-cambios-60"),
            Pieza(fecha: diaPlan(4), workoutID: "vo2-30-30"), Pieza(fecha: diaPlan(6), workoutID: "z2-120"),
        ]
        // Martes sin hacer, miércoles hecho: el SS va al jueves y el VO2 del viernes, al sábado.
        let r = calcular(piezas, hoy: diaPlan(3, hora: 8), hechas: [(2, "z2-cambios-60")])
        #expect(r == [Self.pendiente(3), Self.hecha(2, el: 2), Self.pendiente(5), Self.pendiente(6)])
    }

    @Test("Si no cabe antes del domingo, se suelta lo más suave (y lo más corto); no se acumula")
    func noCabe() {
        let hoy = diaPlan(5, hora: 8)
        let r = calcular(hoy: hoy)
        #expect(
            r == [
                Self.pendiente(5), .init(fecha: diaPlan(2), estado: .soltada), Self.pendiente(6),
                .init(fecha: diaPlan(6), estado: .soltada),
            ])
        #expect(
            textos(r, hoy: hoy).contains("Suelto Z2 60' cadencias del miércoles: no cabe esta semana. No se acumula."))
    }

    @Test("Con el motor, solo en los días elegidos: de lunes a viernes")
    func diasElegidos() {
        let piezas = [
            Pieza(fecha: diaPlan(0), workoutID: "z2-60"), Pieza(fecha: diaPlan(1), workoutID: "ss-2x20"),
            Pieza(fecha: diaPlan(2), workoutID: "z2-60"), Pieza(fecha: diaPlan(3), workoutID: "tempo-3x10"),
        ]
        let entreSemana: Set<Int> = [2, 3, 4, 5, 6]
        let r = calcular(piezas, hoy: diaPlan(2, hora: 8), hechas: [(0, "z2-60")], dias: entreSemana)
        #expect(r == [Self.hecha(0, el: 0), Self.pendiente(2), Self.pendiente(3), Self.pendiente(4)])
        // El jueves también sin hacer: viernes el tempo; el Z2 no cabe y se suelta (sábado no vale).
        let tarde = calcular(
            piezas, hoy: diaPlan(4, hora: 8), hechas: [(0, "z2-60"), (1, "ss-2x20")], dias: entreSemana)
        #expect(
            tarde == [
                Self.hecha(0, el: 0), Self.hecha(1, el: 1), .init(fecha: diaPlan(2), estado: .soltada),
                Self.pendiente(4),
            ])
    }

    @Test("Otra cosa el día que tocaba (rodaje libre, salida fuera) cuenta por lo que tocaba")
    func otraCosa() {
        let r = calcular(hoy: diaPlan(2, hora: 20), hechas: [(2, nil)])
        // El SS del martes era lo que tocaba hoy: cuenta. El Z2 de hoy pasa a mañana.
        #expect(r == [Self.hecha(1, el: 2), Self.pendiente(3), Self.pendiente(4), Self.pendiente(6)])
        let fuera = calcular(
            hoy: diaPlan(6, hora: 20), hechas: [(1, "ss-2x20"), (2, "z2-cadencias-60"), (4, "z2-fuerza-75")],
            salidas: [6])
        #expect(fuera.last?.estado == .hecha(diaPlan(6, hora: 18).addingTimeInterval(120)))
    }

    @Test("El duplicado de Garmin (salida a la vez que una sesión de la app) no cuenta dos veces")
    func duplicado() {
        let r = calcular(hoy: diaPlan(2, hora: 8), hechas: [(1, "ss-2x20")], salidas: [1])
        #expect(r == [Self.hecha(1, el: 1), Self.pendiente(2), Self.pendiente(4), Self.pendiente(6)])
    }

    @Test("Una semana que ya pasó no se recoloca; una que no ha empezado, tampoco")
    func fueraDeLaSemana() {
        let pasada = calcular(hoy: diaPlan(9, hora: 8), hechas: [(1, "ss-2x20")])
        #expect(pasada == [Self.hecha(1, el: 1), Self.pendiente(2), Self.pendiente(4), Self.pendiente(6)])
        #expect(calcular(hoy: diaPlan(-2)) == [1, 2, 4, 6].map(Self.pendiente))
    }
}

@Suite("Plan activo al día")
struct PlanActivoAlDiaTests {
    static let cal = PlanActivoTests.cal
    static func fecha(_ m: Int, _ d: Int, _ h: Int = 0) -> Date { PlanActivoTests.fecha(2026, m, d, h) }

    /// La semana 5 de verdad: SS hecho el martes 15-dic, el Z2 con cadencias movido al jueves 17 y sin hacer.
    static func plan(hoy: Date, hechas: [SituacionPlan.Hecha]) -> PlanActivo? {
        PlanActivo.elegir(
            inicioInvierno: PlanActivoTests.inicio, movidas: ["s5-Mié-z2-cadencias-60": "Jue"], inicioMotor: nil,
            hoy: hoy, situacion: SituacionPlan(hoy: hoy, hechas: hechas), calendario: cal)
    }

    @Test("Invierno: lo de ayer pasa a hoy y el resto se corre; Hoy, el calendario y la clave lo saben")
    func invierno() throws {
        let hoy = Self.fecha(12, 18, 9)
        let p = try #require(Self.plan(hoy: hoy, hechas: [.init(fecha: Self.fecha(12, 15, 18), workoutID: "ss-2x20")]))
        let s = try #require(p.semana(en: hoy))
        #expect(s.sesiones.map(\.workoutID) == ["ss-2x20", "z2-cadencias-60", "z2-fuerza-75", "z2-120-cadencias"])
        #expect(
            s.sesiones.map(\.fecha) == [
                Self.fecha(12, 15, 18), Self.fecha(12, 18), Self.fecha(12, 19), Self.fecha(12, 20),
            ])
        #expect(s.sesiones.map(\.estaHecha) == [true, false, false, false])
        #expect(s.sesiones[1].clave == "s5-Mié-z2-cadencias-60")
        #expect(s.sesiones[1].prevista == Self.fecha(12, 17))
        #expect(p.sesion(en: hoy)?.workoutID == "z2-cadencias-60")
        #expect(s.ajustes.map(\.texto).first == "Z2 60' cadencias pasa del jueves al viernes: no se hizo.")
        let eventos = p.eventos(desde: hoy, dias: 3)
        #expect(eventos.map(\.fecha) == [Self.fecha(12, 18), Self.fecha(12, 19), Self.fecha(12, 20)])
        #expect(eventos.first?.idExterno == "sommet-invierno-16-s5-Mié-z2-cadencias-60")
    }

    @Test("Hoy descansas: la siguiente de la semana se puede adelantar; hecha, ya no se ofrece")
    func adelantar() throws {
        let hechas: [SituacionPlan.Hecha] = [
            .init(fecha: Self.fecha(12, 15, 18), workoutID: "ss-2x20"),
            .init(fecha: Self.fecha(12, 17, 18), workoutID: "z2-cadencias-60"),
        ]
        // Sábado sin nada: el domingo toca la larga… pero el viernes no se hizo, así que hoy toca esa.
        let sabado = try #require(Self.plan(hoy: Self.fecha(12, 19, 9), hechas: hechas))
        #expect(sabado.sesion(en: Self.fecha(12, 19))?.workoutID == "z2-fuerza-75")
        #expect(sabado.adelantable(hoy: Self.fecha(12, 19, 9)) == nil)
        // Jueves después del Z2: el viernes se puede adelantar a hoy.
        let jueves = try #require(Self.plan(hoy: Self.fecha(12, 17, 20), hechas: hechas))
        #expect(jueves.sesion(en: Self.fecha(12, 17))?.estaHecha == true)
        #expect(jueves.adelantable(hoy: Self.fecha(12, 17, 20))?.workoutID == "z2-fuerza-75")
        // Hecho el viernes ese mismo jueves: cuenta y el siguiente ya es el domingo.
        let hecho = try #require(
            Self.plan(
                hoy: Self.fecha(12, 17, 21),
                hechas: hechas + [.init(fecha: Self.fecha(12, 17, 20), workoutID: "z2-fuerza-75")]))
        #expect(hecho.siguiente(despuesDe: Self.fecha(12, 17, 21))?.workoutID == "z2-120-cadencias")
        #expect(hecho.sesion(en: Self.fecha(12, 18)) == nil)
    }

    @Test("Días para mover a mano: de hoy al domingo, sin el que ya tiene")
    func diasParaMover() throws {
        let hoy = Self.fecha(12, 18, 9)
        let p = try #require(Self.plan(hoy: hoy, hechas: [.init(fecha: Self.fecha(12, 15, 18), workoutID: "ss-2x20")]))
        let larga = try #require(p.semana(en: hoy)?.sesiones.last)
        #expect(p.diasParaMover(larga, hoy: hoy) == [Self.fecha(12, 18), Self.fecha(12, 19)])
    }
}
