/// Un aviso durante el rodaje (decisión del 24-nov): uno a la vez, se va solo al volver a zona.
public struct AvisoRodaje: Equatable, Sendable {
    public enum Nivel: Int, Comparable, Sendable {
        case informacion, aviso, alerta
        public static func < (a: Nivel, b: Nivel) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Tipo: String, CaseIterable, Sendable {
        case potenciaBaja, potenciaAlta, cadenciaBaja, cadenciaAlta, pulsoAlto, pulsoBajo, pulsoMuyAlto

        public var nivel: Nivel {
            switch self {
            case .pulsoMuyAlto: .alerta
            case .potenciaBaja, .potenciaAlta, .pulsoAlto: .aviso
            case .cadenciaBaja, .cadenciaAlta, .pulsoBajo: .informacion
            }
        }
    }

    public var tipo: Tipo
    public var texto: String
    public var nivel: Nivel { tipo.nivel }
}

/// Lo que mira el motor de avisos cada segundo.
public struct LecturaAvisos: Equatable, Sendable {
    public var potencia: Int?
    public var cadencia: Int?
    public var pulso: Int?
    /// Vatios que pide el ERG ahora (`nil` en tramos libres).
    public var objetivo: Int?
    /// Cadencia que pide el tramo.
    public var rangoCadencia: ClosedRange<Int>?
    /// Segundos desde que empezó el tramo (para dar margen al cambiar).
    public var segundosEnTramo: Double
    /// Zona de pulso del tramo («Z3») y su rango; `nil` = no se mira el pulso en este tramo.
    public var zonaPulso: String?
    public var rangoPulso: ClosedRange<Int>?
    /// Tramo constante y largo (≥ 8'): solo en ellos se avisa de pulso por debajo de la zona.
    public var tramoEstable: Bool
    /// Segundos desde que empezó el bloque de la misma zona de pulso (`nil` = los del tramo).
    public var segundosEnBloquePulso: Double?

    public init(
        potencia: Int? = nil, cadencia: Int? = nil, pulso: Int? = nil, objetivo: Int? = nil,
        rangoCadencia: ClosedRange<Int>? = nil, segundosEnTramo: Double = 600, zonaPulso: String? = nil,
        rangoPulso: ClosedRange<Int>? = nil, tramoEstable: Bool = false
    ) {
        self.potencia = potencia
        self.cadencia = cadencia
        self.pulso = pulso
        self.objetivo = objetivo
        self.rangoCadencia = rangoCadencia
        self.segundosEnTramo = segundosEnTramo
        self.zonaPulso = zonaPulso
        self.rangoPulso = rangoPulso
        self.tramoEstable = tramoEstable
    }

    /// Tramo de fuerza: cadencia baja a propósito.
    var esFuerza: Bool { (rangoCadencia?.upperBound ?? 100) <= 70 }
}

/// Avisos durante el entreno, cada uno con lo que hay que hacer: pasarse o no llegar a los vatios,
/// cadencia fuera de lo que pide el tramo, pulso por encima o por debajo de su zona y pulso muy alto. Un aviso aparece cuando su condición
/// dura lo bastante, se va en cuanto deja de cumplirse y no vuelve hasta pasados 2 minutos. Si hay
/// varios, se ve el de más nivel. Sin reloj propio: quien lo usa le pasa los instantes.
public struct MotorAvisos: Sendable {
    public struct Ajustes: Equatable, Sendable {
        /// Por debajo del 90 % del objetivo durante 20 s.
        public var fraccionBaja = 0.90
        public var segundosBaja = 20.0
        /// Por encima del 110 % del objetivo durante 10 s.
        public var fraccionAlta = 1.10
        public var segundosAlta = 10.0
        public var segundosCadencia = 15.0
        public var segundosPulsoZona = 60.0
        /// Pulso por debajo de la zona durante 2' (solo en tramos estables).
        public var segundosPulsoBajo = 120.0
        /// Pulso ≥ 95 % de la FC máxima durante 5 s.
        public var fraccionPulsoMuyAlto = 0.95
        public var segundosPulsoMuyAlto = 5.0
        /// Margen tras un cambio de tramo (rampa del ERG, cambiar de cadencia).
        public var segundosGracia = 10.0
        public var segundosSinRepetir = 120.0
        public init() {}
    }

    public let ajustes: Ajustes
    public let fcMax: Int?
    public private(set) var actual: AvisoRodaje?
    /// Desde cuándo se cumple cada condición.
    private var desde: [AvisoRodaje.Tipo: Double] = [:]
    /// Cuándo se fue cada aviso por última vez.
    private var seFue: [AvisoRodaje.Tipo: Double] = [:]
    /// Segundos que se ha mostrado cada tipo (para el resumen).
    public private(set) var segundosPorTipo: [AvisoRodaje.Tipo: Double] = [:]
    private var ultimo: Double?

    public init(fcMax: Int?, ajustes: Ajustes = Ajustes()) {
        self.fcMax = fcMax
        self.ajustes = ajustes
    }

    /// Evalúa una lectura en el instante `t`. Devuelve el aviso si acaba de aparecer (para sonar).
    @discardableResult
    public mutating func evaluar(_ l: LecturaAvisos, en t: Double) -> AvisoRodaje? {
        if let a = actual, let u = ultimo { segundosPorTipo[a.tipo, default: 0] += t - u }
        ultimo = t

        var textos: [AvisoRodaje.Tipo: String] = [:]
        for tipo in AvisoRodaje.Tipo.allCases {
            if let texto = condicion(tipo, l) {
                if desde[tipo] == nil { desde[tipo] = t }
                textos[tipo] = texto
            } else {
                desde[tipo] = nil
            }
        }

        // El actual se va en cuanto deja de cumplirse.
        if let a = actual {
            if let texto = textos[a.tipo] {
                actual?.texto = texto
            } else {
                seFue[a.tipo] = t
                actual = nil
            }
        }

        // Candidatos: condición mantenida lo bastante y sin haberse ido hace poco.
        let candidatos = textos.keys.filter { tipo in
            guard let inicio = desde[tipo], t - inicio >= segundos(tipo) else { return false }
            if tipo.nivel < .alerta, let fue = seFue[tipo], t - fue < ajustes.segundosSinRepetir { return false }
            return true
        }
        // El de más nivel; a igual nivel, el primero de la lista de tipos.
        let orden = AvisoRodaje.Tipo.allCases
        guard
            let mejor = candidatos.max(by: { a, b in
                a.nivel != b.nivel
                    ? a.nivel < b.nivel : (orden.firstIndex(of: a) ?? 0) > (orden.firstIndex(of: b) ?? 0)
            }),
            let texto = textos[mejor]
        else { return nil }
        if let a = actual {
            // Solo lo quita uno de más nivel.
            guard mejor.nivel > a.nivel else { return nil }
            seFue[a.tipo] = t
        }
        actual = AvisoRodaje(tipo: mejor, texto: texto)
        return actual
    }

    /// En pausa o fuera de un tramo: se olvida lo que se estaba contando y se quita el aviso.
    public mutating func reiniciar(en t: Double) {
        if let a = actual {
            if let u = ultimo { segundosPorTipo[a.tipo, default: 0] += t - u }
            seFue[a.tipo] = t
        }
        actual = nil
        desde = [:]
        ultimo = nil
    }

    private func segundos(_ tipo: AvisoRodaje.Tipo) -> Double {
        switch tipo {
        case .potenciaBaja: ajustes.segundosBaja
        case .potenciaAlta: ajustes.segundosAlta
        case .cadenciaBaja, .cadenciaAlta: ajustes.segundosCadencia
        case .pulsoAlto: ajustes.segundosPulsoZona
        case .pulsoBajo: ajustes.segundosPulsoBajo
        case .pulsoMuyAlto: ajustes.segundosPulsoMuyAlto
        }
    }

    /// El texto del aviso (qué pasa y qué hacer) si su condición se cumple ahora.
    private func condicion(_ tipo: AvisoRodaje.Tipo, _ l: LecturaAvisos) -> String? {
        let enGracia = l.segundosEnTramo < ajustes.segundosGracia
        // El pulso tarda en llegar: no se mira al principio del tramo.
        let pulsoAsentado = (l.segundosEnBloquePulso ?? l.segundosEnTramo) >= GuiaTramo.segundosRetrasoPulso
        let rpm = l.rangoCadencia.map(CadenceGuide.text) ?? ""
        switch tipo {
        case .potenciaBaja:
            guard !enGracia, let o = l.objetivo, o > 0, let p = l.potencia,
                Double(p) < Double(o) * ajustes.fraccionBaja
            else { return nil }
            if let c = l.cadencia, let r = l.rangoCadencia, c > 0, c < r.lowerBound, !l.esFuerza {
                return
                    "No llegas: \(p) de \(o) W con la cadencia baja (\(c) rpm). Sube a \(rpm); si no puedes, baja un 5 % con −."
            }
            return "No llegas: \(p) de \(o) W. Si te cuesta mantenerlo, baja un 5 % con −."
        case .potenciaAlta:
            guard !enGracia, let o = l.objetivo, o > 0, let p = l.potencia,
                Double(p) > Double(o) * ajustes.fraccionAlta
            else { return nil }
            return "Te pasas: \(p) W para \(o) W. Afloja: deja de apretar y mantén \(rpm)."
        case .cadenciaBaja:
            guard !enGracia, let r = l.rangoCadencia, let c = l.cadencia, c > 0, c < r.lowerBound else { return nil }
            if l.objetivo != nil {
                return
                    "Cadencia baja (\(c) rpm): sube a \(rpm). En ERG los vatios no cambian; girando más rápido empujas menos y cuidas las rodillas."
            }
            return "Cadencia baja (\(c) rpm): sube a \(rpm) con una marcha más suave."
        case .cadenciaAlta:
            guard !enGracia, let r = l.rangoCadencia, let c = l.cadencia, c > r.upperBound else { return nil }
            if l.esFuerza {
                return
                    "Cadencia alta (\(c) rpm): baja a \(rpm). El rodillo mantiene los vatios y cada pedalada se hace más dura: esa es la fuerza que buscamos."
            }
            return "Cadencia alta (\(c) rpm): baja a \(rpm). Mismos vatios con menos pulso."
        case .pulsoAlto:
            guard pulsoAsentado, let r = l.rangoPulso, let z = l.zonaPulso, let p = l.pulso, p > r.upperBound
            else { return nil }
            return "Pulso alto: \(p) ppm, por encima de \(z) (hasta \(r.upperBound)). Afloja: baja un 5 % con −."
        case .pulsoBajo:
            guard pulsoAsentado, l.tramoEstable, l.objetivo != nil, let r = l.rangoPulso, r.lowerBound > 0,
                let z = l.zonaPulso, let p = l.pulso, p > 0, p < r.lowerBound
            else { return nil }
            return
                "Pulso bajo: \(p) ppm, por debajo de \(z) (\(r.lowerBound)–\(r.upperBound)). Si vas cómodo, sube un 5 % con +."
        case .pulsoMuyAlto:
            guard let fc = fcMax, let p = l.pulso, Double(p) >= Double(fc) * ajustes.fraccionPulsoMuyAlto
            else { return nil }
            return "Pulso muy alto: \(p) ppm. Para de apretar: baja con − o pausa con A y recupera."
        }
    }
}
