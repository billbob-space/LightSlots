import Synchronization
import Testing
import TC421Simulator
@testable import TC421Kit

@Suite struct UploadTests {
    static func program(_ name: String) throws -> Program {
        try Program(name: name, slots: (0..<48).map { try Slot([$0, 0, 0, 0, 100]) })
    }

    @Test func sendsFramesInOrder() async throws {
        let bench = Bench()
        try await bench.client.upload([Self.program("A"), Self.program("B")], to: bench.controller)
        let opcodes = await bench.simulator.received.map { [$0[2], $0[3]] }
        let one = [[UInt8(0x01), 0x01]] + Array(repeating: [0x01, 0x02], count: 48) + [[0x03, 0x08]]
        #expect(opcodes == one + one + [[0x04, 0x0A]])
        let begins = await bench.simulator.received.filter { $0[2] == 0x01 && $0[3] == 0x01 }
        #expect(begins.map { $0[6] } == [0, 1])
    }

    @Test func waitsAfterTheEndOfASessionBeforeTheNextOne() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.endAllLockout = .milliseconds(400)
        var timing = Timing.fast
        timing.endAllCooldown = .milliseconds(450)
        let bench = Bench(behavior, timing: timing)
        try await bench.client.upload([Self.program("A")], to: bench.controller)
        try await bench.client.upload([Self.program("B")], to: bench.controller)
        let begins = await bench.simulator.received.filter { $0[2] == 0x01 && $0[3] == 0x01 }
        #expect(begins.count == 2)
    }

    @Test(arguments: [
        (0, Step.beginProgram(0)), (1, .slot(program: 0, index: 0)), (20, .slot(program: 0, index: 19)),
        (49, .endProgram(0)), (50, .endAll),
    ])
    func stopsAtTheFirstMissingAcknowledgement(frame: Int, step: Step) async throws {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = frame
        let bench = Bench(behavior)
        await #expect(throws: ClientError.noAcknowledgement(step)) {
            try await bench.client.upload([Self.program("A")], to: bench.controller)
        }
        #expect(await bench.simulator.received.count == frame + 3)
    }

    @Test func aDuplicateAcknowledgementDoesNotValidateTheNextSlot() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.duplicateAcks = true
        behavior.silentFrames = [2]
        let bench = Bench(behavior)
        try await bench.client.upload([Self.program("A")], to: bench.controller)
        #expect(await bench.simulator.received.count == 52)
    }

    @Test func reportsEverySlot() async throws {
        let bench = Bench()
        let seen = Mutex<[Int]>([])
        try await bench.client.upload([Self.program("A")], to: bench.controller) { progress in
            seen.withLock { $0.append(progress.slotsDone) }
        }
        #expect(seen.withLock { $0 } == Array(1...48))
    }

    @Test func refusesNoneOrTooMany() async throws {
        let bench = Bench()
        await #expect(throws: ClientError.noPrograms) { try await bench.client.upload([], to: bench.controller) }
        let many = try (0..<21).map { try Self.program("P\($0)") }
        await #expect(throws: ClientError.tooManyPrograms(21)) {
            try await bench.client.upload(many, to: bench.controller)
        }
        #expect(await bench.simulator.received.isEmpty)
    }

    @Test func cancellationSendsNoClosingFrame() async throws {
        let bench = Bench()
        let program = try Self.program("A")
        let task = Task { try await bench.client.upload([program], to: bench.controller) }
        try await Task.sleep(for: .milliseconds(60))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        let received = await bench.simulator.received
        #expect(received.count < 51)
        #expect(!received.contains { $0[2] == 0x03 || $0[2] == 0x04 })
    }

    @Test func waitsAfterStartingAProgramSoTheFirstSlotIsNotLost() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.beginPause = .milliseconds(30)
        var timing = Timing.fast
        timing.programPause = .milliseconds(40)
        let bench = Bench(behavior, timing: timing)
        try await bench.client.upload([Self.program("A")], to: bench.controller)
        #expect(await bench.simulator.received.count == 51)
    }

    @Test func aRefusedNameStopsAtOnce() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.refuseNames = true
        let bench = Bench(behavior)
        await #expect(throws: ClientError.refused(.beginProgram(0))) {
            try await bench.client.upload([Self.program("A")], to: bench.controller)
        }
        #expect(await bench.simulator.received.count == 1)
    }

    @Test(arguments: [("ABCDEFGHIJ", 1), ("Récif", 1), ("Plantes 🌱", 1)])
    func refusesNamesTheControllerRejectsBeforeSending(name: String, index: Int) async throws {
        let bench = Bench()
        await #expect(throws: ClientError.nameNotAccepted(program: index)) {
            try await bench.client.upload([Self.program("A"), Self.program(name)], to: bench.controller)
        }
        #expect(await bench.simulator.received.isEmpty)
    }
}
