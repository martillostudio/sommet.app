import Foundation

/// Lo que ha pasado y cómo estás: lo que miran las reglas para ajustar la semana.
public struct SituacionPlan: Equatable, Sendable {
    public struct Hecha: Equatable, Sendable {
        public var fecha: Date
        public var workoutID: String?
        /// Esfuerzo percibido 1–10, si se dijo.
        public var esfuerzo: Int?

        public init(fecha: Date, workoutID: String?, esfuerzo: Int? = nil) {
            self.fecha = fecha
            self.workoutID = workoutID
            self.esfuerzo = esfuerzo
        }
    }

    public struct Salida: Equatable, Sendable {
        public var fecha: Date
        public var segundos: Double
        public var tss: Double

        public init(fecha: Date, segundos: Double, tss: Double) {
            self.fecha = fecha
            self.segundos = segundos
            self.tss = tss
        }
    }

    public var hoy: Date
    /// Equilibrio (TSB) de hoy.
    public var tsb: Double?
    /// Sesiones de la app ya hechas (las de esta semana y la última de cada entreno).
    public var hechas: [Hecha]
    /// Salidas de fuera (intervals.icu).
    public var salidas: [Salida]
    /// «¿Cómo vienes?» de hoy: cansado.
    public var vieneCansado: Bool
    /// Último test de FTP hecho (en la app o fuera).
    public var ultimoTest: Date?

    public init(
        hoy: Date, tsb: Double? = nil, hechas: [Hecha] = [], salidas: [Salida] = [], vieneCansado: Bool = false,
        ultimoTest: Date? = nil
    ) {
        self.hoy = hoy
        self.tsb = tsb
        self.hechas = hechas
        self.salidas = salidas
        self.vieneCansado = vieneCansado
        self.ultimoTest = ultimoTest
    }
}

extension SituacionPlan {
    /// La situación a partir de lo guardado: cada sesión se reconoce por su entreno (o, si no lo guardó,
    /// por el nombre del de la biblioteca), y el último test es la última sesión que fue un test de FTP.
    public static func desde(
        hoy: Date, tsb: Double?, sesiones: [(fecha: Date, nombre: String, entrenoID: String?, esfuerzo: Int?)],
        salidas: [Salida], vieneCansado: Bool = false
    ) -> SituacionPlan {
        let hechas = sesiones.map { s in
            Hecha(
                fecha: s.fecha, workoutID: Workout.idDeSesion(grabado: s.entrenoID, nombre: s.nombre),
                esfuerzo: s.esfuerzo)
        }
        let ultimoTest = hechas.filter {
            $0.workoutID.flatMap { id in Workout.library.first { $0.id == id }?.ftpTest } != nil
        }.map(\.fecha).max()
        return SituacionPlan(
            hoy: hoy, tsb: tsb, hechas: hechas, salidas: salidas, vieneCansado: vieneCansado, ultimoTest: ultimoTest)
    }
}

/// Un cambio en la semana.
public enum CambioPlan: Equatable, Sendable {
    /// Cambia el entreno de un día por otro.
    case cambiar(fecha: Date, de: String, a: String)
    /// Pasa una sesión a otro día.
    case mover(de: Date, a: Date, workoutID: String)
    /// Quita una sesión (no se acumula).
    case quitar(fecha: Date, workoutID: String)
    /// Propone otra sesión para hoy, sin cambiarla: decide el usuario.
    case ofrecer(fecha: Date, en: String, alternativa: String)
    /// Propone hacer un test de FTP.
    case revisarFTP
}

/// Un ajuste del plan con su porqué, para el registro que ve el usuario.
public struct AjustePlan: Equatable, Sendable {
    public var regla: String
    public var cambio: CambioPlan
    public var texto: String
}

/// Una regla del plan: condición, cambio y texto. Mira la semana y la situación y devuelve los ajustes.
public struct ReglaPlan: Sendable {
    public var id: String
    public var nombre: String
    let evaluar: @Sendable (SemanaPlanificada, SituacionPlan, Calendar) -> [AjustePlan]
}

/// Las reglas del plan (F4.3) y cómo se aplican: una detrás de otra, cada una sobre la semana que dejó la anterior.
public enum ReglasPlan {
    /// TSB por debajo de esto: fatiga alta.
    public static let tsbFatigaAlta = -30.0
    /// Una salida del fin de semana de 3 h o más (o 150 TSS) deja el lunes suave.
    public static let salidaLargaSegundos = 3.0 * 3600
    public static let salidaLargaTSS = 150.0
    /// Sin test de FTP en 6 semanas, toca hacerlo.
    public static let diasEntreTests = 42
    static let sustitutoSuave = "z2-60"
    static let sustitutoRecuperacion = "recuperacion-30"

    public static let todas: [ReglaPlan] = [
        salidaLargaFinde, sesionSaltada, fatigaAlta, vieneCansado, esfuerzoAlto, testPendiente,
    ]

    /// Aplica todas las reglas. Devuelve la semana ajustada y los ajustes, en orden.
    public static func ajustar(
        _ semana: SemanaPlanificada, situacion: SituacionPlan, calendario: Calendar = .current,
        reglas: [ReglaPlan] = todas
    ) -> (semana: SemanaPlanificada, ajustes: [AjustePlan]) {
        var s = semana
        var ajustes: [AjustePlan] = []
        for regla in reglas {
            let nuevos = regla.evaluar(s, situacion, calendario)
            for a in nuevos { s = aplicar(a.cambio, a: s) }
            ajustes += nuevos
        }
        return (s, ajustes)
    }

    static func aplicar(_ cambio: CambioPlan, a semana: SemanaPlanificada) -> SemanaPlanificada {
        var s = semana
        switch cambio {
        case .cambiar(let fecha, let de, let a):
            if let i = s.sesiones.firstIndex(where: { $0.fecha == fecha && $0.workoutID == de }) {
                s.sesiones[i].workoutID = a
            }
        case .mover(let de, let a, let id):
            if let i = s.sesiones.firstIndex(where: { $0.fecha == de && $0.workoutID == id }) {
                s.sesiones[i].fecha = a
                s.sesiones.sort { $0.fecha < $1.fecha }
            }
        case .quitar(let fecha, let id):
            s.sesiones.removeAll { $0.fecha == fecha && $0.workoutID == id }
        case .ofrecer, .revisarFTP:
            break
        }
        return s
    }

    // MARK: Las reglas

    /// Salida larga el fin de semana → el lunes, recuperación.
    public static let salidaLargaFinde = ReglaPlan(id: "salida-larga", nombre: "Salida larga el fin de semana") {
        semana, situacion, cal in
        guard let sabado = cal.date(byAdding: .day, value: -2, to: semana.inicio) else { return [] }
        let larga = situacion.salidas.first {
            $0.fecha >= sabado && $0.fecha < semana.inicio
                && ($0.segundos >= salidaLargaSegundos || $0.tss >= salidaLargaTSS)
        }
        guard let larga, let lunes = semana.sesiones.first(where: { cal.isDate($0.fecha, inSameDayAs: semana.inicio) }),
            lunes.workoutID != sustitutoRecuperacion,
            lunes.fecha >= cal.startOfDay(for: situacion.hoy)
        else { return [] }
        let dia = cal.isDate(larga.fecha, inSameDayAs: sabado) ? "el sábado" : "el domingo"
        return [
            AjustePlan(
                regla: "salida-larga",
                cambio: .cambiar(fecha: lunes.fecha, de: lunes.workoutID, a: sustitutoRecuperacion),
                texto:
                    "Lunes suave: \(Formato.duracion(larga.segundos)) y \(Int(larga.tss.rounded())) TSS \(dia). Recuperación activa en vez de \(nombre(lunes.workoutID))."
            )
        ]
    }

    /// Sesión de un día pasado sin hacer → a otro día libre de esta semana sin juntar dos duros, o se suelta.
    public static let sesionSaltada = ReglaPlan(id: "saltada", nombre: "Sesión saltada") { semana, situacion, cal in
        let hoy = cal.startOfDay(for: situacion.hoy)
        var semanaActual = semana
        var ajustes: [AjustePlan] = []
        for sesion in semana.sesiones where sesion.fecha < hoy {
            // Hecha ese día o, el mismo entreno, otro día de la semana después.
            let hecha = situacion.hechas.contains {
                cal.isDate($0.fecha, inSameDayAs: sesion.fecha)
                    || ($0.workoutID == sesion.workoutID && $0.fecha >= sesion.fecha && $0.fecha < hoy)
            }
            guard !hecha else { continue }
            // Huecos: de hoy al domingo, en días de entreno del plan, libres y sin un duro al lado si es dura.
            let candidatos = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: semana.inicio) }
                .filter { d in
                    d >= hoy && !semanaActual.sesiones.contains { cal.isDate($0.fecha, inSameDayAs: d) }
                        && esDiaDeEntreno(d, semana: semana, cal: cal)
                        && (sesion.intensidad < .dura
                            || !semanaActual.sesiones.contains {
                                $0.intensidad == .dura
                                    && abs(cal.dateComponents([.day], from: $0.fecha, to: d).day ?? 9) == 1
                            })
                }
            if let destino = candidatos.first {
                let cambio = CambioPlan.mover(de: sesion.fecha, a: destino, workoutID: sesion.workoutID)
                semanaActual = aplicar(cambio, a: semanaActual)
                ajustes.append(
                    AjustePlan(
                        regla: "saltada", cambio: cambio,
                        texto:
                            "\(nombre(sesion.workoutID)) pasa del \(diaSemana(sesion.fecha, cal)) al \(diaSemana(destino, cal)): no se hizo."
                    ))
            } else {
                let cambio = CambioPlan.quitar(fecha: sesion.fecha, workoutID: sesion.workoutID)
                semanaActual = aplicar(cambio, a: semanaActual)
                ajustes.append(
                    AjustePlan(
                        regla: "saltada", cambio: cambio,
                        texto:
                            "Suelto \(nombre(sesion.workoutID)) del \(diaSemana(sesion.fecha, cal)): no hay hueco esta semana sin juntar dos días duros. No se acumula."
                    ))
            }
        }
        return ajustes
    }

    /// TSB muy negativo → las sesiones duras de hoy y mañana pasan a Z2.
    public static let fatigaAlta = ReglaPlan(id: "fatiga", nombre: "Fatiga alta") { semana, situacion, cal in
        guard let tsb = situacion.tsb, tsb < tsbFatigaAlta else { return [] }
        let hoy = cal.startOfDay(for: situacion.hoy)
        guard let pasado = cal.date(byAdding: .day, value: 2, to: hoy) else { return [] }
        return semana.sesiones.filter { $0.fecha >= hoy && $0.fecha < pasado && $0.intensidad == .dura }.map {
            AjustePlan(
                regla: "fatiga", cambio: .cambiar(fecha: $0.fecha, de: $0.workoutID, a: sustitutoSuave),
                texto:
                    "Bajo la intensidad del \(diaSemana($0.fecha, cal)): fatiga alta (equilibrio \(Formato.entero(tsb))). Z2 60' en vez de \(nombre($0.workoutID))."
            )
        }
    }

    /// «Cansado» antes de empezar → ofrecer la versión suave de la sesión dura de hoy (decide el usuario).
    public static let vieneCansado = ReglaPlan(id: "cansado", nombre: "Vienes cansado") { semana, situacion, cal in
        guard situacion.vieneCansado,
            let hoy = semana.sesiones.first(where: { cal.isDate($0.fecha, inSameDayAs: situacion.hoy) }),
            hoy.intensidad > .suave
        else { return [] }
        return [
            AjustePlan(
                regla: "cansado", cambio: .ofrecer(fecha: hoy.fecha, en: hoy.workoutID, alternativa: sustitutoSuave),
                texto: textoCansado(hoy.workoutID))
        ]
    }

    /// Lo que se ofrece al contestar «Cansado» antes de empezar un entreno de la biblioteca que no es suave.
    /// Decide el usuario: hacer la alternativa o seguir con lo que tenía.
    public static func ofertaSiCansado(_ workoutID: String) -> OfertaCansado? {
        guard Workout.library.contains(where: { $0.id == workoutID }), IntensidadPlan.de(workoutID) > .suave else {
            return nil
        }
        return OfertaCansado(alternativa: sustitutoSuave, texto: textoCansado(workoutID))
    }

    static func textoCansado(_ workoutID: String) -> String {
        "Dijiste que venías cansado: te propongo Z2 60' en vez de \(nombre(workoutID))."
    }

    /// Esfuerzo 9–10 en una sesión suave o moderada → revisar el FTP.
    public static let esfuerzoAlto = ReglaPlan(id: "esfuerzo", nombre: "Esfuerzo alto en una sesión moderada") {
        semana, situacion, cal in
        guard let ultima = situacion.hechas.max(by: { $0.fecha < $1.fecha }), let id = ultima.workoutID,
            let esfuerzo = ultima.esfuerzo, esfuerzo >= 9, IntensidadPlan.de(id) < .dura
        else { return [] }
        return [
            AjustePlan(
                regla: "esfuerzo", cambio: .revisarFTP,
                texto:
                    "Esfuerzo \(esfuerzo) en \(nombre(id)): puede que tu FTP esté alto. Haz un test de FTP cuando estés descansado."
            )
        ]
    }

    /// Sin test de FTP en 6 semanas → la próxima sesión dura de esta semana es un test (salvo en descarga).
    public static let testPendiente = ReglaPlan(id: "test", nombre: "Test de FTP pendiente") { semana, situacion, cal in
        guard !semana.descarga, !semana.sesiones.contains(where: { $0.workout?.ftpTest != nil }) else { return [] }
        let hoy = cal.startOfDay(for: situacion.hoy)
        let dias = situacion.ultimoTest.map {
            cal.dateComponents([.day], from: cal.startOfDay(for: $0), to: hoy).day ?? 0
        }
        guard dias.map({ $0 >= diasEntreTests }) ?? true,
            let sesion = semana.sesiones.first(where: { $0.fecha >= hoy && $0.intensidad == .dura })
        else { return [] }
        let porque = dias.map { "el último fue hace \($0 / 7) semanas" } ?? "aún no hay ninguno"
        return [
            AjustePlan(
                regla: "test", cambio: .cambiar(fecha: sesion.fecha, de: sesion.workoutID, a: "test-rampa"),
                texto:
                    "Toca test de FTP (\(porque)): el \(diaSemana(sesion.fecha, cal)), rampa en vez de \(nombre(sesion.workoutID))."
            )
        ]
    }

    // MARK: Ayudas

    static func nombre(_ id: String) -> String {
        Workout.library.first { $0.id == id }.map { Workout.shortNames[$0.id] ?? $0.name } ?? id
    }

    static func diaSemana(_ fecha: Date, _ cal: Calendar) -> String {
        ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"][
            cal.component(.weekday, from: fecha) - 1]
    }

    /// Si el día es de entreno según la configuración del plan.
    static func esDiaDeEntreno(_ d: Date, semana: SemanaPlanificada, cal: Calendar) -> Bool {
        semana.diasEntreno.contains(cal.component(.weekday, from: d))
    }
}

/// La versión suave que se ofrece a quien viene cansado (ver `ReglasPlan.ofertaSiCansado`).
public struct OfertaCansado: Equatable, Sendable {
    public let alternativa: String
    public let texto: String

    public init(alternativa: String, texto: String) {
        self.alternativa = alternativa
        self.texto = texto
    }
}
