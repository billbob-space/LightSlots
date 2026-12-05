import Testing
import TC421Simulator
@testable import TC421Kit

@Suite struct ControllerClientTests {
    @Test func discoversOnceDespiteTwoBroadcasts() async throws {
        let bench = Bench()
        #expect(try await bench.client.discover() == [bench.controller])
        #expect(await bench.simulator.received.count == 2)
    }

    @Test func discoverySurvivesARefusedFirstBroadcast() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.failSends = 1
        #expect(try await Bench(behavior).client.discover().count == 1)
    }

    @Test func discoveryReportsWhenNothingCouldBeSent() async {
        var behavior = SimulatedController.Behavior()
        behavior.failSends = 2
        await #expect(throws: ClientError.broadcastFailed(.sendFailed(errno: 65))) {
            try await Bench(behavior).client.discover()
        }
    }

    @Test func discoveryIgnoresRepliesOutsideItsWindow() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.ackDelay = .milliseconds(400)
        let bench = Bench(behavior)
        #expect(try await bench.client.discover().isEmpty)
    }

    @Test func retriesUntilAcknowledged() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrames = [0, 1]
        let bench = Bench(behavior)
        try await bench.client.clearPrograms(on: bench.controller)
        #expect(await bench.simulator.received.count == 3)
    }

    @Test func givesUpAfterThreeAttempts() async {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 0
        let bench = Bench(behavior)
        await #expect(throws: ClientError.noAcknowledgement(.clearPrograms)) {
            try await bench.client.clearPrograms(on: bench.controller)
        }
        #expect(await bench.simulator.received.count == 3)
    }

    @Test func rejectsAnotherDevicesAcknowledgement() async {
        var behavior = SimulatedController.Behavior()
        behavior.ackIdentity = try! DeviceID("001122334455")
        let bench = Bench(behavior)
        await #expect(throws: ClientError.noAcknowledgement(.timeSync)) {
            try await bench.client.syncTime(
                ClockTime(year: 2026, month: 12, day: 1, hour: 0, minute: 0, second: 0), on: bench.controller)
        }
    }

    @Test func rejectsAnotherCommandsAcknowledgement() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 0
        let bench = Bench(behavior)
        let task = Task { try await bench.client.clearPrograms(on: bench.controller) }
        try await Task.sleep(for: .milliseconds(20))
        await bench.simulator.inject(await bench.simulator.ack(code: 0x85, identity: bench.device))
        await #expect(throws: ClientError.noAcknowledgement(.clearPrograms)) { try await task.value }
    }

    @Test func anAcknowledgementReceivedBeforeSendingDoesNotCount() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 1
        let bench = Bench(behavior)
        try await bench.client.clearPrograms(on: bench.controller)
        await bench.simulator.inject(await bench.simulator.ack(code: 0x82, identity: bench.device))
        try await Task.sleep(for: .milliseconds(30))
        await #expect(throws: ClientError.noAcknowledgement(.clearPrograms)) {
            try await bench.client.clearPrograms(on: bench.controller)
        }
    }

    @Test func reportsUnreachableWhenEverySendFails() async {
        var behavior = SimulatedController.Behavior()
        behavior.failSends = 3
        let bench = Bench(behavior)
        await #expect(throws: ClientError.unreachable(.clearPrograms, .sendFailed(errno: 65))) {
            try await bench.client.clearPrograms(on: bench.controller)
        }
    }

    @Test func refusesTwoOperationsAtOnce() async throws {
        let bench = Bench()
        async let search = bench.client.discover()
        try await Task.sleep(for: .milliseconds(30))
        await #expect(throws: ClientError.busy) { try await bench.client.clearPrograms(on: bench.controller) }
        _ = try await search
    }

    @Test func cancellationStopsTheWaitPromptly() async {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 0
        let bench = Bench(behavior)
        let task = Task { try await bench.client.clearPrograms(on: bench.controller) }
        try? await Task.sleep(for: .milliseconds(20))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await bench.simulator.received.count == 1)
    }
}
