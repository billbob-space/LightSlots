import Testing
import TC421Simulator
@testable import TC421Kit

@Suite struct LiveControlTests {
    static func timing(refresh: Duration) -> Timing {
        var timing = Timing.fast
        timing.liveRefresh = refresh
        return timing
    }

    static func levelFrames(_ received: [[UInt8]]) -> [[UInt8]] {
        received.filter { $0[2] == 0x06 && $0[3] == 0x02 }.map { Array($0[6..<11]) }
    }

    @Test func sendsEachLevelThenHandsBackToTheProgram() async throws {
        let bench = Bench(timing: Self.timing(refresh: .seconds(10)))
        let (levels, input) = AsyncStream.makeStream(of: Slot.self)
        input.yield(try Slot([10, 20, 30, 40, 50]))
        input.yield(try Slot([0, 0, 0, 0, 100]))
        input.finish()
        try await bench.client.hold(levels, on: bench.controller)
        let received = await bench.simulator.received
        #expect(received.map { [$0[2], $0[3]] } == [[0x06, 0x01], [0x06, 0x01], [0x06, 0x02], [0x06, 0x02], [0x03, 0x08]])
        #expect(Self.levelFrames(received) == [[10, 20, 30, 40, 50], [0, 0, 0, 0, 100]])
    }

    @Test func repeatsTheLevelsWhileHeld() async throws {
        let bench = Bench(timing: Self.timing(refresh: .milliseconds(30)))
        let (levels, input) = AsyncStream.makeStream(of: Slot.self)
        input.yield(try Slot([5, 5, 5, 5, 5]))
        let task = Task { try await bench.client.hold(levels, on: bench.controller) }
        try await Task.sleep(for: .milliseconds(200))
        input.finish()
        try await task.value
        let frames = Self.levelFrames(await bench.simulator.received)
        #expect(frames.count >= 3)
        #expect(Set(frames) == [[5, 5, 5, 5, 5]])
    }

    @Test func cancellingStillHandsBackToTheProgram() async throws {
        let bench = Bench(timing: Self.timing(refresh: .milliseconds(30)))
        let (levels, input) = AsyncStream.makeStream(of: Slot.self)
        input.yield(try Slot([1, 2, 3, 4, 5]))
        let task = Task { try await bench.client.hold(levels, on: bench.controller) }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        let received = await bench.simulator.received
        #expect(received.last.map { [$0[2], $0[3]] } == [0x03, 0x08])
    }

    @Test func blocksOtherOperationsWhileHeld() async throws {
        let bench = Bench(timing: Self.timing(refresh: .milliseconds(30)))
        let (levels, input) = AsyncStream.makeStream(of: Slot.self)
        input.yield(try Slot([1, 2, 3, 4, 5]))
        let task = Task { try await bench.client.hold(levels, on: bench.controller) }
        try await Task.sleep(for: .milliseconds(60))
        await #expect(throws: ClientError.busy) { try await bench.client.clearPrograms(on: bench.controller) }
        input.finish()
        try await task.value
    }
}
