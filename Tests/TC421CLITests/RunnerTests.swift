import Foundation
import Synchronization
import Testing
import TC421CLI
import TC421Kit
import TC421Simulator

final class Console: Sendable {
    private let lines = Mutex<[String]>([])
    var text: String { lines.withLock { $0.joined(separator: "\n") } }
    func write(_ line: String) { lines.withLock { $0.append(line) } }
}

@Suite struct RunnerTests {
    let mac = "AABBCCDDEEFF"
    let console = Console()
    let simulator = SimulatedController(identity: try! DeviceID("AABBCCDDEEFF"))

    func runner(
        answer: String? = nil, password: String? = nil,
        makeTransport: (@Sendable (Invocation) throws -> any Transport)? = nil
    ) -> Runner {
        var timing = Timing()
        timing.ackTimeout = .milliseconds(60)
        timing.slotPause = .milliseconds(1)
        timing.repeatInterval = .milliseconds(10)
        timing.discoveryWindow = .milliseconds(80)
        timing.previewHold = .milliseconds(5)
        timing.previewStep = .milliseconds(5)
        return Runner(
            output: { [console] in console.write($0) },
            readInput: { answer },
            readPassword: { password },
            now: { Date(timeIntervalSince1970: 1_796_160_615) },
            timing: timing,
            makeTransport: makeTransport ?? { [simulator] _ in simulator }
        )
    }

    func programFile(_ json: String? = nil) throws -> String {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        try (json.map { Data($0.utf8) } ?? JSONEncoder().encode(SamplePrograms.make())).write(to: url)
        return url.path(percentEncoded: false)
    }

    @Test func listsControllers() async throws {
        #expect(await runner().run(try .parse(["discover"])) == 0)
        #expect(console.text.contains("AABBCCDDEEFF  10.0.0.9"))
    }

    @Test func setsTheClockWithoutAsking() async throws {
        #expect(await runner().run(try .parse(["time", "--mac", mac])) == 0)
        #expect(await simulator.received.last?[2] == 0x02)
    }

    @Test func setsAChosenTimeOfDay() async throws {
        #expect(await runner().run(try .parse(["time", "--mac", mac, "--at", "23:45"])) == 0)
        #expect(await simulator.received.last?[10...12] == [23, 45, 0])
    }

    @Test func interruptingAPreviewStillSendsTheClosingFrame() async throws {
        let file = try programFile()
        let invocation = try Invocation.parse(["preview", "--mac", mac, "--host", "10.0.0.9", "--file", file])
        let operation = Task { await runner().run(invocation) }
        try await Task.sleep(for: .milliseconds(150))
        operation.cancel()
        #expect(await operation.value == 1)
        #expect(await simulator.received.last?[2] == 0x03)
        #expect(console.text.contains("interrupted"))
    }

    @Test func interruptingAnUploadStopsWithoutAClosingFrame() async throws {
        let file = try programFile()
        let invocation = try Invocation.parse(["upload", "--mac", mac, "--host", "10.0.0.9", "--file", file])
        let operation = Task { await runner(answer: mac).run(invocation) }
        while await simulator.received.count < 5 { try await Task.sleep(for: .milliseconds(1)) }
        operation.cancel()
        #expect(await operation.value == 1)
        let received = await simulator.received
        #expect(received.count < 50)
        #expect(!received.contains { $0[2] == 0x03 || $0[2] == 0x04 })
    }

    @Test func aBusyPortIsExplained() async throws {
        let runner = runner(makeTransport: { _ in throw TransportError.portInUse(5000) })
        #expect(await runner.run(try .parse(["discover"])) == 1)
        #expect(console.text.contains("UDP port 5000 is already in use"))
    }

    @Test func destructiveCommandsStopWithoutTheTypedIdentifier() async throws {
        let code = await runner(answer: "yes").run(try .parse(["clear", "--mac", mac, "--host", "10.0.0.9"]))
        #expect(code == 3)
        #expect(await simulator.received.isEmpty)
    }

    @Test func destructiveCommandsRunOnceTheIdentifierIsTyped() async throws {
        let code = await runner(answer: mac).run(try .parse(["clear", "--mac", mac, "--host", "10.0.0.9"]))
        #expect(code == 0)
        #expect(await simulator.received.map { $0[2] } == [0x05])
    }

    @Test func dryRunSendsNothing() async throws {
        let file = try programFile()
        #expect(await runner().run(try .parse(["upload", "--mac", mac, "--file", file, "--dry-run"])) == 0)
        #expect(await simulator.received.isEmpty)
        #expect(console.text.split(separator: "\n").count == 101)
    }

    @Test func anInvalidProgramFileIsRefusedBeforeAnySend() async throws {
        let file = try programFile(#"[{"name":"A","slots":[[0,0,0,0,0]]}]"#)
        #expect(await runner(answer: mac).run(try .parse(["upload", "--mac", mac, "--file", file])) == 1)
        #expect(await simulator.received.isEmpty)
    }

    @Test(arguments: [0, 21], [[], ["--dry-run"]])
    func aWrongNumberOfProgramsIsRefusedBeforeAnyPrompt(count: Int, options: [String]) async throws {
        let program = try SamplePrograms.make(count: 1)
        let programs = Array(repeating: program, count: count).flatMap { $0 }
        let file = try programFile(String(decoding: JSONEncoder().encode(programs), as: UTF8.self))
        let code = await runner(answer: mac).run(
            try .parse(["upload", "--mac", mac, "--file", file] + options))
        #expect(code == 1)
        #expect(!console.text.contains("Type its identifier"))
        #expect(await simulator.received.isEmpty)
    }

    @Test func anInterruptedPreviewSaysWhenItsClosingFrameIsNotAcknowledged() async throws {
        var behavior = SimulatedController.Behavior()
        behavior.silentFrom = 0
        let silent = SimulatedController(identity: try DeviceID(mac), behavior: behavior)
        let file = try programFile()
        let invocation = try Invocation.parse(["preview", "--mac", mac, "--host", "10.0.0.9", "--file", file])
        let operation = Task { await runner(makeTransport: { _ in silent }).run(invocation) }
        while await silent.received.count < 5 { try await Task.sleep(for: .milliseconds(1)) }
        operation.cancel()
        #expect(await operation.value == 1)
        #expect(console.text.contains("may still be in preview"))
    }

    @Test func anInterruptedUploadStopsWhereAsked() async throws {
        let file = try programFile()
        let code = await runner(answer: mac).run(
            try .parse(["upload", "--mac", mac, "--host", "10.0.0.9", "--file", file, "--abort-after", "5"]))
        #expect(code == 1)
        #expect(await simulator.received.count == 6)
        #expect(console.text.contains("interrupted"))
    }

    @Test func aTooLongPasswordIsRefusedBeforeTheSSIDIsSent() async throws {
        let code = await runner(answer: mac, password: String(repeating: "p", count: 33)).run(
            try .parse(["wifi", "--mac", mac, "--host", "10.0.0.9", "--ssid", "Home", "--reset-known"]))
        #expect(code == 1)
        #expect(console.text.contains("33 bytes, the limit is 32"))
        #expect(await simulator.received.isEmpty)
    }

    @Test func faultChangesExactlyOneByte() async throws {
        let command = ["fault", "checksum", "--mac", mac, "--host", "10.0.0.9"]
        #expect(await runner().run(try .parse(command)) == 0)
        let frame = try #require(await simulator.received.first)
        #expect(frame[61] == FrameCodec.checksum(frame) &+ 1)
    }

    @Test func anAbsentControllerIsReported() async throws {
        #expect(await runner().run(try .parse(["time", "--mac", "001122334455"])) == 2)
        #expect(console.text.contains("001122334455 did not answer"))
    }

    @Test func sampleNeverOverwritesAFile() async throws {
        let file = try programFile()
        #expect(await runner().run(try .parse(["sample", "--file", file])) == 1)
    }

    @Test func sampleWritesTheRequestedNumberOfPrograms() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        let path = file.path(percentEncoded: false)
        #expect(await runner().run(try .parse(["sample", "--file", path, "--count", "1"])) == 0)
        #expect(try JSONDecoder().decode([Program].self, from: Data(contentsOf: file)).map(\.name.description) == ["Steps"])
    }
}
