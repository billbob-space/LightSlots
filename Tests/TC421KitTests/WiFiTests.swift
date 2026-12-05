import Testing
import TC421Simulator
@testable import TC421Kit

@Suite struct WiFiTests {
    let protected = WiFiConfiguration.protected(
        ssid: try! WiFiText("Home"), password: try! WiFiText("secret"), security: .wpa2PSK, cipher: .aes)

    @Test func protectedNetworkSendsSSIDThenPassword() async throws {
        let bench = Bench()
        try await bench.client.join(protected, on: bench.controller)
        #expect(await bench.simulator.received.map { $0[6] } == [1, 2])
    }

    @Test func openNetworkSendsOneFrameWithoutSecurity() async throws {
        let bench = Bench()
        try await bench.client.join(.open(ssid: WiFiText("Cafe")), on: bench.controller)
        let frames = await bench.simulator.received
        #expect(frames.map { $0[6] } == [3])
        #expect(Array(frames[0][39...40]) == [0, 0])
    }

    @Test func passwordIsNotSentWhenTheSSIDIsNotAcknowledged() async {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 0
        let bench = Bench(behavior)
        await #expect(throws: ClientError.noAcknowledgement(.wifiSSID)) {
            try await bench.client.join(protected, on: bench.controller)
        }
        #expect(await bench.simulator.received.allSatisfy { $0[6] == 1 })
    }
}
