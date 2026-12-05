import Foundation
import Observation
import TC421Kit

public protocol SecretStore: Sendable {
    func load() -> String?
    func save(_ secret: String?)
}

public enum SearchFailure: Equatable, Sendable {
    case denied
    case portInUse
    case noNetwork
    case other(TransportError)
}

public enum SearchState: Equatable, Sendable {
    case idle
    case searching
    case done
    case failed(SearchFailure)
}

public enum Operation: Hashable, Sendable {
    case clock, clear, wifi, upload, preview, live
}

public enum OperationFailure: Equatable, Sendable {
    case noAnswer(Step)
    case unreachable
    case portInUse
    case previewNotClosed
    /// The program at this position has a name the controller refuses; nothing was sent.
    case nameNotAccepted(program: Int)
    /// The controller refused a frame.
    case refused(Step)
    case other(String)
}

public enum OperationResult: Equatable, Sendable {
    case success(Date)
    case failure(OperationFailure)
}

public enum ImportError: Error, Equatable, Sendable {
    case tooMany(free: Int)
}

@MainActor @Observable
public final class AppModel {
    // MARK: State

    public private(set) var library: Library
    /// Set when the previous library could not be read and was moved there.
    public private(set) var setAsideLibrary: URL?
    public private(set) var saveFailed = false

    public private(set) var search: SearchState = .idle
    public private(set) var devices: [Controller] = []
    public private(set) var selectedDeviceID: DeviceID?

    public private(set) var running: Operation?
    public private(set) var results: [Operation: OperationResult] = [:]
    public private(set) var isUnreachable = false
    public private(set) var uploadProgress: UploadProgress?
    public private(set) var previewSlot: Int?
    public private(set) var isStoppingPreview = false
    /// Levels of live control, kept between two sessions.
    public private(set) var liveLevels = Array(repeating: 0, count: Limits.channelCount)

    public private(set) var selectedProgramID: UUID?
    public private(set) var editor: SlotEditor?
    public var hiddenChannels: Set<Int> = []

    private struct Change {
        let program: UUID
        let before: [Slot]
        let after: [Slot]
    }

    private var undoStack: [Change] = []
    private var redoStack: [Change] = []

    @ObservationIgnored private let store: LibraryStore
    @ObservationIgnored private let secrets: any SecretStore
    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private let hasNetwork: @Sendable () -> Bool
    @ObservationIgnored private let makeTransport: @Sendable () throws -> any Transport
    @ObservationIgnored private var client: ControllerClient?
    @ObservationIgnored private var previewTask: Task<Void, any Error>?
    @ObservationIgnored private var liveInput: AsyncStream<Slot>.Continuation?
    @ObservationIgnored private var savedLibrary = true

    public init(
        store: LibraryStore,
        secrets: any SecretStore,
        timing: Timing = .standard,
        hasNetwork: @escaping @Sendable () -> Bool = { !InterfaceList.broadcastHosts().isEmpty },
        makeTransport: @escaping @Sendable () throws -> any Transport = { try UDPTransport() }
    ) {
        self.store = store
        self.secrets = secrets
        self.timing = timing
        self.hasNetwork = hasNetwork
        self.makeTransport = makeTransport
        do {
            let loaded = try store.load()
            library = loaded.library
            setAsideLibrary = loaded.setAside
        } catch {
            library = Library()
            saveFailed = true
            savedLibrary = false
        }
        select(program: library.programs.first?.id)
    }

    // MARK: Devices

    public var selectedDevice: Controller? { devices.first { $0.id == selectedDeviceID } }
    public var isBusy: Bool { running != nil || search == .searching }

    public func profile(of id: DeviceID) -> DeviceProfile {
        library.devices[id.description] ?? DeviceProfile(name: id.description, icon: 0)
    }

    /// Invalid names are ignored: the field has already said why.
    public func rename(_ id: DeviceID, to name: String) {
        guard let name = try? ProgramName(name) else { return }
        var profile = profile(of: id)
        profile.name = name.description
        update { $0.devices[id.description] = profile }
    }

    public func setIcon(_ icon: Int, of id: DeviceID) {
        var profile = profile(of: id)
        profile.icon = icon
        update { $0.devices[id.description] = profile }
    }

    public func select(device id: DeviceID) {
        guard running == nil, id != selectedDeviceID else { return }
        selectedDeviceID = id
        resetResults()
    }

    public func search() async {
        guard !isBusy else { return }
        devices = []
        resetResults()
        search = .searching
        guard hasNetwork() else {
            search = .failed(.noNetwork)
            return
        }
        do {
            let found = try await connectedClient().discover()
            devices = found
            if selectedDevice == nil { selectedDeviceID = found.first?.id }
            search = .done
        } catch ClientError.broadcastFailed(let cause) {
            // The socket may predate the permission or the network: start afresh next time.
            await disconnect()
            search = .failed(Self.searchFailure(cause))
        } catch let error as TransportError {
            search = .failed(Self.searchFailure(error))
        } catch {
            search = .failed(.other(.closed))
        }
    }

    private static func searchFailure(_ error: TransportError) -> SearchFailure {
        switch error {
        case .portInUse: .portInUse
        case .sendFailed(EHOSTUNREACH), .sendFailed(EPERM): .denied
        case .sendFailed(ENETUNREACH), .sendFailed(ENETDOWN): .noNetwork
        default: .other(error)
        }
    }

    // MARK: Operations on the selected device

    public func syncClock(now: Date = Date()) async {
        await run(.clock) { client, device in
            try await client.syncTime(ClockTime(date: now), on: device)
        }
    }

    public func clearDevice() async {
        await run(.clear) { client, device in try await client.clearPrograms(on: device) }
    }

    public func join(_ configuration: WiFiConfiguration, remembersPassword: Bool) async {
        await run(.wifi) { client, device in try await client.join(configuration, on: device) }
        guard case .success = results[.wifi] else { return }
        switch configuration {
        case .open(let ssid):
            update {
                $0.wifi = WiFiPreferences(
                    ssid: ssid.string, isOpen: true, security: $0.wifi?.security ?? WiFiSecurity.wpa2PSK.rawValue,
                    cipher: $0.wifi?.cipher ?? WiFiCipher.aes.rawValue, remembersPassword: remembersPassword)
            }
        case .protected(let ssid, let password, let security, let cipher):
            update {
                $0.wifi = WiFiPreferences(
                    ssid: ssid.string, isOpen: false, security: security.rawValue, cipher: cipher.rawValue,
                    remembersPassword: remembersPassword)
            }
            secrets.save(remembersPassword ? password.string : nil)
        }
    }

    public var rememberedPassword: String? { secrets.load() }

    public func upload() async {
        guard commitEntry() else { return }
        let programs = library.programs
        uploadProgress = nil
        await run(.upload) { client, device in
            try await client.upload(programs, to: device) { progress in
                Task { @MainActor in self.uploadProgress = progress }
            }
            // Let the last progress report land before the operation ends.
            await Task.yield()
        }
    }

    public func preview() async {
        guard commitEntry(), let program = selectedProgram else { return }
        await run(.preview) { client, device in
            let task = Task {
                try await client.preview(program, on: device) { slot in
                    Task { @MainActor in
                        if self.running == .preview { self.previewSlot = slot }
                    }
                }
            }
            self.previewTask = task
            try await task.value
        }
        previewTask = nil
        previewSlot = nil
        isStoppingPreview = false
    }

    public func stopPreview() {
        guard let previewTask, !isStoppingPreview else { return }
        isStoppingPreview = true
        previewTask.cancel()
    }

    /// Drives the lamps by hand until `stopLive()`, then the device goes back to its program.
    public func startLive() async {
        let (levels, input) = AsyncStream.makeStream(of: Slot.self, bufferingPolicy: .bufferingNewest(1))
        await run(.live) { client, device in
            self.liveInput = input
            input.yield(self.liveSlot)
            try await client.hold(levels, on: device)
        }
        liveInput = nil
        if case .success = results[.live] { results[.live] = nil }
    }

    public func setLive(channel: Int, to level: Int) {
        guard liveLevels.indices.contains(channel) else { return }
        liveLevels[channel] = min(max(level, 0), 100)
        liveInput?.yield(liveSlot)
    }

    public func setLiveAll(to level: Int) {
        liveLevels = Array(repeating: min(max(level, 0), 100), count: Limits.channelCount)
        liveInput?.yield(liveSlot)
    }

    public func stopLive() {
        liveInput?.finish()
    }

    private var liveSlot: Slot { try! Slot(liveLevels) }

    public func dismissResult(of operation: Operation) { results[operation] = nil }

    private func run(
        _ operation: Operation, _ body: @MainActor (ControllerClient, Controller) async throws -> Void
    ) async {
        guard !isBusy, let device = selectedDevice else { return }
        running = operation
        results[operation] = nil
        defer { running = nil }
        do {
            try await body(try connectedClient(), device)
            isUnreachable = false
            results[operation] = .success(Date())
        } catch is CancellationError {
            results[operation] = nil
        } catch {
            let failure = Self.operationFailure(error)
            isUnreachable = failure == .unreachable
            results[operation] = .failure(failure)
        }
    }

    private static func operationFailure(_ error: any Error) -> OperationFailure {
        switch error {
        case ClientError.noAcknowledgement(.endPreview), ClientError.unreachable(.endPreview, _): .previewNotClosed
        case ClientError.noAcknowledgement(let step): .noAnswer(step)
        case ClientError.nameNotAccepted(let program): .nameNotAccepted(program: program)
        case ClientError.refused(let step): .refused(step)
        case ClientError.unreachable: .unreachable
        case TransportError.portInUse: .portInUse
        default: .other("\(error)")
        }
    }

    private func resetResults() {
        results = [:]
        isUnreachable = false
        uploadProgress = nil
    }

    private func connectedClient() throws -> ControllerClient {
        if let client { return client }
        let client = ControllerClient(transport: try makeTransport(), timing: timing)
        self.client = client
        return client
    }

    private func disconnect() async {
        await client?.close()
        client = nil
    }

    // MARK: Programs

    public var selectedProgram: Program? { library.programs.first { $0.id == selectedProgramID } }
    public var canAddProgram: Bool { library.programs.count < Limits.maxPrograms && !isEditingLocked }
    public var isEditingLocked: Bool { running == .preview || running == .upload }

    public func select(program id: UUID?) {
        guard !isEditingLocked, commitEntry() else { return }
        selectedProgramID = id
        editor = selectedProgram.map { SlotEditor(slots: $0.slots) }
    }

    /// Numbers the name when it is already taken.
    public func addProgram(named name: String) {
        guard canAddProgram, commitEntry() else { return }
        let names = library.programs.map(\.name.description)
        let unique = names.contains(name) ? CopyName.next(for: name, existing: names) : name
        let slots = (0..<Limits.slotCount).compactMap { _ in try? Slot([0, 0, 0, 0, 0]) }
        guard let program = try? Program(name: unique, slots: slots) else { return }
        update { $0.programs.append(program) }
        select(program: program.id)
    }

    public func duplicate(_ id: UUID) {
        guard canAddProgram, commitEntry(),
            let index = library.programs.firstIndex(where: { $0.id == id }) else { return }
        let source = library.programs[index]
        let name = CopyName.next(for: source.name.description, existing: library.programs.map(\.name.description))
        guard let copy = try? Program(name: name, icon: source.icon, slots: source.slots) else { return }
        update { $0.programs.insert(copy, at: index + 1) }
        select(program: copy.id)
    }

    /// Programs are sent in this order.
    public func move(program id: UUID, by offset: Int) {
        guard !isEditingLocked, let index = library.programs.firstIndex(where: { $0.id == id }),
            library.programs.indices.contains(index + offset) else { return }
        update { $0.programs.insert($0.programs.remove(at: index), at: index + offset) }
    }

    public func rename(program id: UUID, to name: String) {
        replace(id) { try Program(id: $0.id, name: name, icon: $0.icon, slots: $0.slots) }
    }

    public func setIcon(_ icon: Int, ofProgram id: UUID) {
        replace(id) { try Program(id: $0.id, name: $0.name.description, icon: icon, slots: $0.slots) }
    }

    public func delete(_ id: UUID) {
        guard !isEditingLocked, let index = library.programs.firstIndex(where: { $0.id == id }) else { return }
        if id == selectedProgramID { edit { $0.cancelEntry() } }
        update { $0.programs.remove(at: index) }
        undoStack.removeAll { $0.program == id }
        redoStack.removeAll { $0.program == id }
        if id == selectedProgramID {
            let programs = library.programs
            select(program: programs.isEmpty ? nil : programs[min(index, programs.count - 1)].id)
        }
    }

    public func importPrograms(_ data: Data) throws {
        let programs = try ProgramFile.decode(data)
        let free = Limits.maxPrograms - library.programs.count
        guard programs.count <= free else { throw ImportError.tooMany(free: free) }
        guard !isEditingLocked, commitEntry() else { return }
        update { $0.programs += programs }
        select(program: programs.first?.id)
    }

    // MARK: Editing

    public func edit(_ body: (inout SlotEditor) throws -> Void) rethrows {
        guard !isEditingLocked, var editor, let id = selectedProgramID else { return }
        let before = editor.slots
        try body(&editor)
        self.editor = editor
        guard editor.slots != before else { return }
        undoStack.append(Change(program: id, before: before, after: editor.slots))
        redoStack = []
        store(editor.slots, in: id)
    }

    public var canUndo: Bool { !undoStack.isEmpty && !isEditingLocked }
    public var canRedo: Bool { !redoStack.isEmpty && !isEditingLocked }

    public func undo() {
        guard canUndo, commitEntry(), let change = undoStack.popLast() else { return }
        redoStack.append(change)
        apply(change.before, to: change.program)
    }

    public func redo() {
        guard canRedo, commitEntry(), let change = redoStack.popLast() else { return }
        undoStack.append(change)
        apply(change.after, to: change.program)
    }

    private func apply(_ slots: [Slot], to id: UUID) {
        store(slots, in: id)
        if selectedProgramID == id {
            editor?.replace(slots)
        } else {
            select(program: id)
        }
    }

    /// False when a refused value is waiting for a correction.
    private func commitEntry() -> Bool {
        edit { $0.commit() }
        return editor?.refusal == nil
    }

    private func store(_ slots: [Slot], in id: UUID) {
        replace(id) { try Program(id: $0.id, name: $0.name.description, icon: $0.icon, slots: slots) }
    }

    private func replace(_ id: UUID, _ body: (Program) throws -> Program) {
        guard let index = library.programs.firstIndex(where: { $0.id == id }),
            let program = try? body(library.programs[index]) else { return }
        update { $0.programs[index] = program }
    }

    private func update(_ body: (inout Library) -> Void) {
        body(&library)
        // A library that could not be read must not be overwritten.
        guard savedLibrary else { return }
        do {
            try store.save(library)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
