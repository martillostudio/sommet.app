import Testing
@testable import SommetKit

@Suite struct DemoRiderTests {
    private func ride(_ rider: inout DemoRider, _ target: TrainerTarget?, seconds: Int) {
        for _ in 0..<(seconds * 2) { rider.step(target: target, dt: 0.5) }
    }

    @Test func ergFollowsTarget() {
        var r = DemoRider(ftp: 185)
        ride(&r, .targetPower(watts: 150), seconds: 20)
        #expect(abs(r.powerWatts - 150) < 6)
        #expect(r.cadenceRpm > 84 && r.cadenceRpm < 92)
        let d = r.bikeData
        #expect(abs((d.speedKmh ?? 0) - (d.cadenceRpm ?? 0) * 0.356) < 0.1)
    }

    @Test func moreResistanceLowersCadenceInSim() {
        // Una marcha más dura equivale a más resistencia del rodillo con la misma pendiente.
        let easy = SimulationParameters(gradePercent: 0)
        let hard = SimulationParameters(gradePercent: 0, crr: 0.008, windResistanceKgPerM: 0.8)
        var a = DemoRider(ftp: 185)
        var b = DemoRider(ftp: 185)
        ride(&a, .simulation(easy), seconds: 30)
        ride(&b, .simulation(hard), seconds: 30)
        #expect(b.cadenceRpm < a.cadenceRpm - 5)
        #expect(b.cadenceRpm > 45)
    }

    @Test func coastsOnSteepDescent() {
        var r = DemoRider(ftp: 185)
        ride(&r, .simulation(SimulationParameters(gradePercent: -9)), seconds: 20)
        #expect(r.cadenceRpm == 0)
        #expect(r.powerWatts == 0)
    }

    @Test func pushesMoreUphill() {
        let r = DemoRider(ftp: 200, effort: 0.6)
        #expect(r.simPower(gradePercent: 6) > r.simPower(gradePercent: 0))
        #expect(r.simPower(gradePercent: -10) >= 50)
    }

    @Test func heartRateLagsAndRises() {
        var r = DemoRider(ftp: 185)
        ride(&r, .targetPower(watts: 120), seconds: 5)
        let early = r.heartRate
        ride(&r, .targetPower(watts: 120), seconds: 300)
        #expect(r.heartRate > early + 30)
        #expect(r.heartRate > 110 && r.heartRate < 140)
    }

    /// En una rampa (+6 % del FTP por minuto) se rinde hacia el 130 % y no vuelve mientras siga alta.
    @Test func givesUpOnARampAndStaysDown() {
        var r = DemoRider(ftp: 185)
        var stoppedFor = 0
        var best = 0.0
        for second in 0..<(40 * 60) {
            let target = Int(185 * (0.4 + 0.06 * Double(second / 60)))
            r.step(target: .targetPower(watts: target), dt: 0.5)
            r.step(target: .targetPower(watts: target), dt: 0.5)
            best = max(best, r.powerWatts)
            stoppedFor = r.powerWatts == 0 ? stoppedFor + 1 : 0
        }
        #expect(stoppedFor > 60)
        #expect(best > 185 * 1.2 && best < 185 * 1.45)
    }

    @Test func recoversAfterExhaustion() {
        var r = DemoRider(ftp: 185)
        ride(&r, .targetPower(watts: 400), seconds: 120)
        ride(&r, .targetPower(watts: 100), seconds: 30)
        #expect(r.exhaustedSeconds == 0)
        #expect(r.powerWatts > 80)
    }
}
