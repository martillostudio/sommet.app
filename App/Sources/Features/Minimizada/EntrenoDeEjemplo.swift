import Foundation
import Observation
import SommetKit

/// Entreno de ejemplo para probar las vistas minimizadas (F2.8). En modo demo manda los
/// objetivos ERG al rodillo simulado al cambiar de tramo. El de verdad llega en la Fase 3.
@MainActor
@Observable
final class EntrenoDeEjemplo {
    let tramos = Ejemplos.entreno
    let ftp: Int
    private(set) var inicio: Double?
    private(set) var posicion = PosicionEnTramos(tramos: Ejemplos.entreno, transcurrido: 0)

    @ObservationIgnored private let reloj: any AppClock
    @ObservationIgnored private let aplicar: @MainActor (TrainerTarget) -> Void
    @ObservationIgnored private var tic: (any ScheduledTask)?

    init(ftp: Int, reloj: any AppClock, aplicar: @escaping @MainActor (TrainerTarget) -> Void) {
        self.ftp = ftp
        self.reloj = reloj
        self.aplicar = aplicar
    }

    var enMarcha: Bool { inicio != nil }

    func empezar() {
        guard inicio == nil else { return }
        inicio = reloj.now
        actualizar(mandar: true)
        programar()
    }

    func parar() {
        tic?.cancel()
        tic = nil
        inicio = nil
        posicion = PosicionEnTramos(tramos: tramos, transcurrido: 0)
    }

    /// Objetivo del tramo actual en vatios.
    var objetivo: Int? {
        posicion.indice.map { Int((tramos[$0].valor * Double(ftp)).rounded()) }
    }

    var barras: PerfilBarras {
        PerfilBarras(tramos: tramos, barras: 48, posicion: enMarcha ? posicion.transcurrido : nil)
    }

    private func programar() {
        tic = reloj.schedule(after: 1) { [weak self] in
            guard let self, self.inicio != nil else { return }
            self.actualizar(mandar: false)
            self.programar()
        }
    }

    private func actualizar(mandar: Bool) {
        guard let inicio else { return }
        let anterior = posicion.indice
        posicion = PosicionEnTramos(tramos: tramos, transcurrido: reloj.now - inicio)
        if mandar || posicion.indice != anterior, let objetivo {
            aplicar(.targetPower(watts: objetivo))
        }
    }
}
