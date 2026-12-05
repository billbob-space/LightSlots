import Foundation
import Testing
import TC421Kit
import TC421Simulator
@testable import LightSlotsCore

final class MemorySecrets: SecretStore, @unchecked Sendable {
    var value: String?
    func load() -> String? { value }
    func save(_ secret: String?) { value = secret }
}

@MainActor @Suite struct AppModelTests {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/library.json")
    let secrets = MemorySecrets()
    let device = try! DeviceID("AABBCCDDEEFF")

    func simulator(_ configure: (inout SimulatedController.Behavior) -> Void = { _ in }) -> SimulatedController {
        var behavior = SimulatedController.Behavior()
        configure(&behavior)
        return SimulatedController(identity: device, behavior: behavior)
    }

    func model(
        _ transport: any Transport, hasNetwork: Bool = true, makeTransport: (@Sendable () throws -> any Transport)? = nil
    ) -> AppModel {
        var timing = Timing()
        timing.ackTimeout = .milliseconds(60)
        timing.slotPause = .milliseconds(1)
        timing.repeatInterval = .milliseconds(10)
        timing.discoveryWindow = .milliseconds(80)
        timing.previewHold = .milliseconds(5)
        timing.previewStep = .milliseconds(5)
        timing.liveStep = .milliseconds(1)
        return AppModel(
            store: LibraryStore(file: file), secrets: secrets, timing: timing,
            hasNetwork: { hasNetwork }, makeTransport: makeTransport ?? { transport })
    }

    // MARK: Search

    @Test func searchFindsAndSelectsTheDevice() async {
        let model = model(simulator())
        await model.search()
        #expect(model.search == .done)
        #expect(model.devices.map(\.id) == [device])
        #expect(model.selectedDevice?.id == device)
        #expect(model.profile(of: device).name == "AABBCCDDEEFF")
    }

    @Test func searchExplainsItsFailures() async {
        let offline = model(simulator(), hasNetwork: false)
        await offline.search()
        #expect(offline.search == .failed(.noNetwork))
        let busyPort = model(simulator(), makeTransport: { throw TransportError.portInUse(5000) })
        await busyPort.search()
        #expect(busyPort.search == .failed(.portInUse))
        let denied = model(simulator { $0.failSends = 2 })
        await denied.search()
        #expect(denied.search == .failed(.denied))
        await denied.search()
        #expect(denied.search == .done)
    }

    @Test func aDeviceKeepsItsNameAndIcon() async {
        let first = model(simulator())
        first.rename(device, to: "Salon")
        first.setIcon(3, of: device)
        let second = model(simulator())
        #expect(second.profile(of: device) == DeviceProfile(name: "Salon", icon: 3))
    }

    @Test func aTooLongOrEmptyDeviceNameIsRefused() {
        let model = model(simulator())
        model.rename(device, to: "Salon")
        model.rename(device, to: "Salon d'été 2")
        model.rename(device, to: "  ")
        #expect(model.profile(of: device).name == "Salon")
    }

    // MARK: Device operations

    @Test func setsTheClock() async {
        let simulator = simulator()
        let model = model(simulator)
        await model.search()
        await model.syncClock()
        guard case .success = model.results[.clock] else {
            Issue.record("\(String(describing: model.results[.clock]))")
            return
        }
        #expect(await simulator.received.last?[2] == 0x02)
        #expect(model.running == nil)
    }

    @Test func reportsNoAnswer() async {
        let model = model(simulator { $0.silentFrom = 2 })
        await model.search()
        await model.syncClock()
        #expect(model.results[.clock] == .failure(.noAnswer(.timeSync)))
        #expect(!model.isUnreachable)
    }

    @Test func reportsAnUnreachableDeviceUntilTheNextSearch() async {
        let transport = FlakyTransport(base: simulator())
        let model = model(transport)
        await model.search()
        await transport.set(failing: true)
        await model.syncClock()
        #expect(model.results[.clock] == .failure(.unreachable))
        #expect(model.isUnreachable)
        await transport.set(failing: false)
        await model.search()
        #expect(!model.isUnreachable && model.results.isEmpty)
    }

    @Test func clearsTheDeviceAndKeepsTheLibrary() async {
        let simulator = simulator()
        let model = model(simulator)
        model.addProgram(named: "Récif")
        await model.search()
        await model.clearDevice()
        #expect(await simulator.received.last?[2] == 0x05)
        #expect(model.library.programs.count == 1)
    }

    @Test func uploadsEveryProgramAndReportsProgress() async {
        let simulator = simulator()
        let model = model(simulator)
        model.addProgram(named: "A")
        model.addProgram(named: "B")
        await model.search()
        await model.upload()
        guard case .success = model.results[.upload] else {
            Issue.record("upload failed")
            return
        }
        #expect(await simulator.received.count == 2 + 2 * 50 + 1)
        #expect(model.uploadProgress?.slotsDone == 48)
    }

    @Test func aFailedUploadSaysWhere() async {
        let model = model(simulator { $0.silentFrom = 2 + 10 })
        model.addProgram(named: "A")
        await model.search()
        await model.upload()
        #expect(model.results[.upload] == .failure(.noAnswer(.slot(program: 0, index: 9))))
    }

    @Test func wifiIsRememberedOnlyWhenItSucceeds() async throws {
        let ssid = try WiFiText(" Maison "), password = try WiFiText("correct horse")
        let configuration = WiFiConfiguration.protected(ssid: ssid, password: password, security: .wpa2PSK, cipher: .aes)
        let failing = model(simulator { $0.silentFrom = 2 })
        await failing.search()
        await failing.join(configuration, remembersPassword: true)
        #expect(failing.library.wifi == nil && secrets.value == nil)
        let working = model(simulator())
        await working.search()
        await working.join(configuration, remembersPassword: true)
        #expect(working.library.wifi?.ssid == " Maison ")
        #expect(secrets.value == "correct horse")
        await working.join(configuration, remembersPassword: false)
        #expect(secrets.value == nil)
    }

    @Test func liveControlSendsTheLevelsAndHandsBack() async throws {
        let simulator = simulator()
        let model = model(simulator)
        await model.search()
        model.setLive(channel: 2, to: 40)
        let live = Task { await model.startLive() }
        while await !simulator.received.contains(where: { $0[2] == 0x06 && $0[3] == 0x02 }) {
            try await Task.sleep(for: .milliseconds(1))
        }
        model.setLive(channel: 0, to: 75)
        try await Task.sleep(for: .milliseconds(150))
        model.stopLive()
        await live.value
        #expect(model.running == nil)
        #expect(model.liveLevels == [75, 0, 40, 0, 0])
        let received = await simulator.received
        let levels = received.filter { $0[2] == 0x06 && $0[3] == 0x02 }.map { Array($0[6..<11]) }
        #expect(levels.first == [0, 0, 40, 0, 0])
        #expect(levels.last == [75, 0, 40, 0, 0])
        #expect(received.last?[2] == 0x03)
        #expect(model.results[.live] == nil)
    }

    @Test func previewFollowsTheSlotsAndStops() async throws {
        let simulator = simulator()
        let model = model(simulator)
        model.addProgram(named: "A")
        await model.search()
        let play = Task { await model.preview() }
        while model.previewSlot == nil { try await Task.sleep(for: .milliseconds(1)) }
        #expect(model.isEditingLocked)
        model.edit { $0.type("5") }
        #expect(model.editor?.entry == nil)
        model.stopPreview()
        await play.value
        #expect(model.previewSlot == nil && model.running == nil)
        #expect(await simulator.received.last?[2] == 0x03)
        #expect(model.results[.preview] == nil)
    }

    @Test func anUnconfirmedPreviewEndIsReported() async throws {
        let model = model(simulator { $0.silentFrom = 2 })
        model.addProgram(named: "A")
        await model.search()
        await model.preview()
        #expect(model.results[.preview] == .failure(.previewNotClosed))
    }

    // MARK: Programs

    @Test func editsAreSavedAndUndone() throws {
        let model = model(simulator())
        model.addProgram(named: "Récif")
        model.edit { $0.type("4"); $0.type("2"); $0.move(rows: 1) }
        #expect(try LibraryStore(file: file).load().library.programs[0].slots[0].levels[0] == 42)
        #expect(model.canUndo && !model.canRedo)
        model.undo()
        #expect(model.library.programs[0].slots[0].levels[0] == 0)
        #expect(model.editor?.slots[0].levels[0] == 0)
        model.redo()
        #expect(model.library.programs[0].slots[0].levels[0] == 42)
    }

    @Test func undoReturnsToTheProgramItChanges() {
        let model = model(simulator())
        model.addProgram(named: "A")
        model.edit { $0.set(10, row: 0, column: 0) }
        let first = model.selectedProgramID
        model.addProgram(named: "B")
        model.undo()
        #expect(model.selectedProgramID == first)
        #expect(model.library.programs[0].slots[0].levels[0] == 0)
    }

    @Test func twentyProgramsAtMost() {
        let model = model(simulator())
        for _ in 0..<25 { model.addProgram(named: "New") }
        #expect(model.library.programs.count == 20)
        #expect(!model.canAddProgram)
        model.duplicate(model.library.programs[0].id)
        #expect(model.library.programs.count == 20)
        #expect(Set(model.library.programs.map(\.name.description)).count == 20)
    }

    @Test func movesAProgramWithinBoundsAndKeepsTheSelection() {
        let model = model(simulator())
        for name in ["A", "B", "C"] { model.addProgram(named: name) }
        let names = { model.library.programs.map(\.name.description) }
        let first = model.library.programs[0].id
        model.move(program: first, by: 1)
        #expect(names() == ["B", "A", "C"])
        #expect(model.selectedProgram?.name.description == "C")
        model.move(program: first, by: -1)
        model.move(program: first, by: -1)
        #expect(names() == ["A", "B", "C"])
        model.move(program: first, by: 5)
        #expect(names() == ["A", "B", "C"])
    }

    @Test func deletingSelectsANeighbourAndForgetsItsHistory() {
        let model = model(simulator())
        model.addProgram(named: "A")
        model.addProgram(named: "B")
        model.edit { $0.set(10, row: 0, column: 0) }
        model.delete(model.library.programs[1].id)
        #expect(model.selectedProgram?.name.description == "A")
        #expect(!model.canUndo)
        model.delete(model.library.programs[0].id)
        #expect(model.selectedProgramID == nil && model.editor == nil)
    }

    @Test func importAddsAndNeverExceedsTheLimit() throws {
        let model = model(simulator())
        for _ in 0..<19 { model.addProgram(named: "New") }
        let two = [try Program(name: "X", slots: Array(repeating: Slot([0, 0, 0, 0, 0]), count: 48)),
            try Program(name: "Y", slots: Array(repeating: Slot([0, 0, 0, 0, 0]), count: 48))]
        #expect(throws: ImportError.tooMany(free: 1)) { try model.importPrograms(ProgramFile.encode(two)) }
        #expect(model.library.programs.count == 19)
        try model.importPrograms(ProgramFile.encode([two[0]]))
        #expect(model.selectedProgram?.name.description == "X")
    }
}

actor FlakyTransport: Transport {
    nonisolated let incoming: AsyncStream<Datagram>
    private let base: SimulatedController
    private var failing = false

    init(base: SimulatedController) {
        self.base = base
        incoming = base.incoming
    }

    func set(failing: Bool) { self.failing = failing }

    func send(_ bytes: [UInt8], to endpoint: Endpoint) async throws(TransportError) {
        if failing { throw .sendFailed(errno: 65) }
        try await base.send(bytes, to: endpoint)
    }

    func broadcast(_ bytes: [UInt8]) async throws(TransportError) { try await base.broadcast(bytes) }
    func close() async {}
}
