import Foundation
import Testing

@testable import SommetKit

/// Las reglas del plan en tabla: situación → cambio esperado → explicación.
@Suite("Motor de plan: reglas")
struct ReglasPlanTests {
    /// Semana de umbral de ejemplo: lunes Z2, martes SS, miércoles Z2, jueves tempo.
    func semana(
        descarga: Bool = false,
        _ sesiones: [(Int, String)] = [
            (0, "z2-cadencias-60"), (1, "ss-2x20"), (2, "z2-60"), (3, "tempo-3x10"),
        ]
    ) -> SemanaPlanificada {
        SemanaPlanificada(
            numero: 5, inicio: diaPlan(), bloque: .umbral, semanaEnBloque: descarga ? 3 : 1,
            sesiones: sesiones.map { SesionPlan(fecha: diaPlan($0.0), workoutID: $0.1) })
    }

    struct Caso: CustomTestStringConvertible, Sendable {
        var nombre: String
        var semana: SemanaPlanificada
        var situacion: SituacionPlan
        var cambios: [CambioPlan]
        var texto: String?
        var testDescription: String { nombre }
    }

    static let base = ReglasPlanTests()
    static let casos: [Caso] = [
        Caso(
            nombre: "Sin nada especial: no cambia nada",
            semana: base.semana(),
            situacion: SituacionPlan(hoy: diaPlan(0, hora: 8), tsb: -12, ultimoTest: diaPlan(-20)),
            cambios: []),
        Caso(
            nombre: "Salida larga el sábado → lunes de recuperación",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(0, hora: 8), salidas: [.init(fecha: diaPlan(-2, hora: 9), segundos: 4 * 3600, tss: 180)],
                ultimoTest: diaPlan(-20)),
            cambios: [.cambiar(fecha: diaPlan(0), de: "z2-cadencias-60", a: "recuperacion-30")],
            texto: "Lunes suave: 4:00:00 y 180 TSS el sábado. Recuperación activa en vez de Z2 60' cadencias."),
        Caso(
            nombre: "Salida corta el domingo: el lunes no cambia",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(0, hora: 8), salidas: [.init(fecha: diaPlan(-1, hora: 9), segundos: 5400, tss: 70)],
                ultimoTest: diaPlan(-20)),
            cambios: []),
        Caso(
            nombre: "Martes saltado (hoy miércoles) → al viernes; el miércoles ya tiene sesión",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(2, hora: 8), hechas: [.init(fecha: diaPlan(0, hora: 18), workoutID: "z2-cadencias-60")],
                ultimoTest: diaPlan(-20)),
            cambios: [.mover(de: diaPlan(1), a: diaPlan(4), workoutID: "ss-2x20")],
            texto: "SS 2×20' pasa del martes al viernes: no se hizo."),
        Caso(
            nombre: "El Z2 del lunes hecho el martes no cuenta como saltado",
            semana: base.semana([(0, "z2-cadencias-60"), (2, "ss-2x20"), (4, "z2-60")]),
            situacion: SituacionPlan(
                hoy: diaPlan(2, hora: 8), hechas: [.init(fecha: diaPlan(1, hora: 18), workoutID: "z2-cadencias-60")],
                ultimoTest: diaPlan(-20)),
            cambios: []),
        Caso(
            nombre: "Duro saltado sin hueco que no junte dos duros → se suelta, no se acumula",
            semana: base.semana([(0, "z2-60"), (1, "ss-2x20"), (2, "z2-60"), (3, "umbral-3x12"), (4, "z2-90")]),
            situacion: SituacionPlan(
                hoy: diaPlan(2, hora: 8), hechas: [.init(fecha: diaPlan(0, hora: 18), workoutID: "z2-60")],
                ultimoTest: diaPlan(-20)),
            cambios: [.quitar(fecha: diaPlan(1), workoutID: "ss-2x20")],
            texto: "Suelto SS 2×20' del martes: no hay hueco esta semana sin juntar dos días duros. No se acumula."),
        Caso(
            nombre: "Fatiga alta (TSB −34) → la sesión dura de mañana pasa a Z2",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(0, hora: 8), tsb: -34, ultimoTest: diaPlan(-20)),
            cambios: [.cambiar(fecha: diaPlan(1), de: "ss-2x20", a: "z2-60")],
            texto: "Bajo la intensidad del martes: fatiga alta (equilibrio −34). Z2 60' en vez de SS 2×20'."),
        Caso(
            nombre: "Cansado antes de una sesión dura → se ofrece Z2, sin cambiarla",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(1, hora: 18), hechas: [.init(fecha: diaPlan(0, hora: 18), workoutID: "z2-cadencias-60")],
                vieneCansado: true, ultimoTest: diaPlan(-20)),
            cambios: [.ofrecer(fecha: diaPlan(1), en: "ss-2x20", alternativa: "z2-60")],
            texto: "Dijiste que venías cansado: te propongo Z2 60' en vez de SS 2×20'."),
        Caso(
            nombre: "Cansado en un día suave: nada que ofrecer",
            semana: base.semana(),
            situacion: SituacionPlan(hoy: diaPlan(0, hora: 18), vieneCansado: true, ultimoTest: diaPlan(-20)),
            cambios: []),
        Caso(
            nombre: "Esfuerzo 9 en un Z2 → revisar el FTP",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(1, hora: 8),
                hechas: [.init(fecha: diaPlan(0, hora: 18), workoutID: "z2-cadencias-60", esfuerzo: 9)],
                ultimoTest: diaPlan(-20)),
            cambios: [.revisarFTP],
            texto:
                "Esfuerzo 9 en Z2 60' cadencias: puede que tu FTP esté alto. Haz un test de FTP cuando estés descansado."
        ),
        Caso(
            nombre: "Esfuerzo 9 en unas series duras: es lo esperado",
            semana: base.semana(),
            situacion: SituacionPlan(
                hoy: diaPlan(2, hora: 8),
                hechas: [
                    .init(fecha: diaPlan(0, hora: 18), workoutID: "z2-cadencias-60"),
                    .init(fecha: diaPlan(1, hora: 18), workoutID: "ss-2x20", esfuerzo: 9),
                ], ultimoTest: diaPlan(-20)),
            cambios: []),
        Caso(
            nombre: "Sin test en 7 semanas → la próxima sesión dura es un test de rampa",
            semana: base.semana(),
            situacion: SituacionPlan(hoy: diaPlan(0, hora: 8), ultimoTest: diaPlan(-49)),
            cambios: [.cambiar(fecha: diaPlan(1), de: "ss-2x20", a: "test-rampa")],
            texto: "Toca test de FTP (el último fue hace 7 semanas): el martes, rampa en vez de SS 2×20'."),
        Caso(
            nombre: "Sin test pero en semana de descarga: espera",
            semana: base.semana(descarga: true, [(0, "z2-60"), (2, "recuperacion-30"), (4, "z2-60")]),
            situacion: SituacionPlan(hoy: diaPlan(0, hora: 8), ultimoTest: diaPlan(-49)),
            cambios: []),
    ]

    @Test("Cada regla, en su situación", arguments: casos)
    func regla(_ caso: Caso) {
        let (_, ajustes) = ReglasPlan.ajustar(caso.semana, situacion: caso.situacion, calendario: calendarioPlan)
        #expect(ajustes.map(\.cambio) == caso.cambios)
        if let texto = caso.texto { #expect(ajustes.first?.texto == texto) }
    }

    @Test("Las reglas se encadenan: fatiga alta y luego test, sobre la semana ya cambiada")
    func encadenadas() {
        let (s, ajustes) = ReglasPlan.ajustar(
            semana(), situacion: SituacionPlan(hoy: diaPlan(0, hora: 8), tsb: -34, ultimoTest: diaPlan(-49)),
            calendario: calendarioPlan)
        // El martes pasa a Z2 por la fatiga; el test cae en la siguiente dura (jueves no es dura: no hay test).
        #expect(ajustes.map(\.regla) == ["fatiga"])
        #expect(s.sesiones.map(\.workoutID) == ["z2-cadencias-60", "z2-60", "z2-60", "tempo-3x10"])
    }
}

/// «Cansado» al contestar «¿Cómo vienes?»: qué se ofrece en ese momento.
@Suite("Motor de plan: vienes cansado")
struct OfertaCansadoTests {
    @Test("Sesión dura de la biblioteca → Z2 60', con el mismo texto que la regla")
    func dura() {
        let oferta = ReglasPlan.ofertaSiCansado("ss-2x20")
        #expect(
            oferta
                == OfertaCansado(
                    alternativa: "z2-60", texto: "Dijiste que venías cansado: te propongo Z2 60' en vez de SS 2×20'."))
    }

    @Test("Moderada también se ofrece")
    func moderada() {
        #expect(ReglasPlan.ofertaSiCansado("tempo-3x10")?.alternativa == "z2-60")
    }

    @Test(
        "Suave, o un entreno que no es de la biblioteca: nada que ofrecer",
        arguments: ["z2-60", "recuperacion-30", "importado-xyz"])
    func nada(_ id: String) {
        #expect(ReglasPlan.ofertaSiCansado(id) == nil)
    }
}
