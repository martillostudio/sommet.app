/// Pulsómetros Bluetooth estándar (servicio Heart Rate).
public enum HeartRateUUID {
    public static let service = "180D"
    /// Heart Rate Measurement (notify).
    public static let measurement = "2A37"
}

/// Una medida del pulsómetro (característica Heart Rate Measurement, 0x2A37).
///
/// El primer byte son «flags»:
/// - bit 0: pulso en 1 byte (0) o en 2 (1);
/// - bits 1–2: contacto con la piel (`11` hay contacto, `10` el sensor lo mide y no hay contacto);
/// - bit 3: viene la energía gastada (2 bytes, kJ);
/// - bit 4: vienen intervalos RR (2 bytes cada uno, en 1/1024 s) hasta el final del mensaje.
public struct HeartRateMeasurement: Equatable, Sendable {
    public var bpm: Int
    /// `nil` si el pulsómetro no sabe si está en contacto; `false` si dice que no lo está.
    public var skinContact: Bool?
    public var energyExpendedKJ: Int?
    /// Tiempo entre latidos, en segundos (para la variabilidad del pulso).
    public var rrIntervals: [Double]

    public init(bpm: Int, skinContact: Bool? = nil, energyExpendedKJ: Int? = nil, rrIntervals: [Double] = []) {
        self.bpm = bpm
        self.skinContact = skinContact
        self.energyExpendedKJ = energyExpendedKJ
        self.rrIntervals = rrIntervals
    }

    public init(parsing data: some Sequence<UInt8>) throws {
        var r = ByteReader(data)
        guard r.remaining > 0 else { throw ParseError.empty }
        let flags = try r.uint8()

        bpm = flags & 0x01 == 0 ? Int(try r.uint8()) : Int(try r.uint16())

        switch (flags >> 1) & 0b11 {
        case 0b11: skinContact = true
        case 0b10: skinContact = false
        default: skinContact = nil
        }

        energyExpendedKJ = flags & 0x08 != 0 ? Int(try r.uint16()) : nil

        var rr: [Double] = []
        if flags & 0x10 != 0 {
            // Un byte suelto al final no forma un intervalo: se ignora. Un RR de 0 tampoco es un latido
            // (lo manda la banda Magene cuando no toca la piel).
            while r.remaining >= 2 {
                let valor = try r.uint16()
                if valor > 0 { rr.append(Double(valor) / 1024) }
            }
        }
        rrIntervals = rr
    }

    /// Pulso que se puede mostrar: `nil` si es 0 o la banda dice que no toca la piel.
    public var reading: Int? {
        bpm > 0 && skinContact != false ? bpm : nil
    }
}
