import Testing
import TC421Simulator
@testable import TC421Kit

@Suite struct PreviewTests {
    static func program(_ level: (Int) -> Int) throws -> Program {
        try Program(name: "A", slots: (0..<48).map { try Slot([level($0), 0, 0, 0, 0]) })
    }

    @Test func constantProgramUsesOneFramePerSlot() throws {
        let frames = PreviewPlanner.frames(for: try Self.program { _ in 40 }.slots)
        #expect(frames.count == 48)
        #expect(frames.allSatisfy { $0.hold == .long })
    }

    @Test func eachChangeUsesOneHundredAndOneFrames() throws {
        let frames = PreviewPlanner.frames(for: try Self.program { $0 % 2 == 0 ? 0 : 100 }.slots)
        #expect(frames.count == 1 + 47 * 101)
        let rise = frames[1...101].map { $0.levels[0] }
        #expect(Array(rise) == (0...100).map(UInt8.init))
    }

    @Test func interpolationRoundsHalfUpBothWays() {
        #expect(PreviewPlanner.interpolate(from: 0, to: 1, step: 49) == 0)
        #expect(PreviewPlanner.interpolate(from: 0, to: 1, step: 50) == 1)
        #expect(PreviewPlanner.interpolate(from: 1, to: 0, step: 50) == 1)
        #expect(PreviewPlanner.interpolate(from: 1, to: 0, step: 51) == 0)
        #expect(PreviewPlanner.interpolate(from: 100, to: 0, step: 100) == 0)
    }

    @Test func opensTwiceThenPlaysThenCloses() async throws {
        let bench = Bench()
        try await bench.client.preview(Self.program { _ in 10 }, on: bench.controller)
        let kinds = await bench.simulator.received.map { [$0[2], $0[3]] }
        #expect(kinds == [[0x06, 0x01], [0x06, 0x01]] + Array(repeating: [0x06, 0x02], count: 48) + [[0x03, 0x08]])
    }

    @Test func cancellingStillClosesThePreview() async throws {
        let bench = Bench()
        let program = try Self.program { $0 % 2 == 0 ? 0 : 100 }
        let task = Task { try await bench.client.preview(program, on: bench.controller) }
        try await Task.sleep(for: .milliseconds(80))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        let received = await bench.simulator.received
        #expect(received.last.map { [$0[2], $0[3]] } == [0x03, 0x08])
        #expect(received.count < 1000)
    }

    @Test func aMissingClosingAcknowledgementIsReported() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 0
        let bench = Bench(behavior)
        await #expect(throws: ClientError.noAcknowledgement(.endPreview)) {
            try await bench.client.preview(Self.program { _ in 10 }, on: bench.controller)
        }
    }
}
