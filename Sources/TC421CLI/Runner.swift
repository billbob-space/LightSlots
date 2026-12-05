import Foundation
import TC421Kit

public struct Runner: Sendable {
    public var output: @Sendable (String) -> Void
    public var readInput: @Sendable () -> String?
    public var readPassword: @Sendable () -> String?
    public var now: @Sendable () -> Date
    public var timing: Timing
    public var makeTransport: @Sendable (Invocation) throws -> any Transport

    public init(
        output: @escaping @Sendable (String) -> Void,
        readInput: @escaping @Sendable () -> String?,
        readPassword: @escaping @Sendable () -> String?,
        now: @escaping @Sendable () -> Date = { Date() },
        timing: Timing = .standard,
        makeTransport: @escaping @Sendable (Invocation) throws -> any Transport
    ) {
        self.output = output
        self.readInput = readInput
        self.readPassword = readPassword
        self.now = now
        self.timing = timing
        self.makeTransport = makeTransport
    }

    /// Returns the process exit code.
    public func run(_ invocation: Invocation) async -> Int32 {
        do {
            switch invocation.action {
            case .help:
                output(Invocation.usage)
                return 0
            case .sample(let file, let count):
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                try encoder.encode(SamplePrograms.make(count: count)).write(to: URL(filePath: file), options: .withoutOverwriting)
                output("wrote \(file)")
                return 0
            default:
                let work = try prepare(invocation)
                if invocation.dryRun {
                    printFrames(work, invocation)
                    return 0
                }
                return try await execute(work, invocation)
            }
        } catch {
            output("error: \(Self.explain(error))")
            return 1
        }
    }

    // MARK: Preparation, before anything is sent

    private enum Work {
        case discover
        case time(ClockTime)
        case fault(Invocation.Fault, ClockTime)
        case preview(Program)
        case upload([Program], abortAfter: Int?)
        case clear
        case wifi(WiFiConfiguration)
    }

    private func prepare(_ invocation: Invocation) throws -> Work {
        switch invocation.action {
        case .help, .sample, .discover: return .discover
        case .time(let at): return .time(clock(at: at))
        case .fault(let fault): return .fault(fault, clock(at: nil))
        case .clear: return .clear
        case .upload(let file, let abortAfter):
            let programs = try load(file)
            try UploadSequence.validate(programs)
            return .upload(programs, abortAfter: abortAfter)
        case .preview(let file):
            guard let first = try load(file).first else { throw ClientError.noPrograms }
            return .preview(first)
        case .wifi(let ssid, .open): return .wifi(.open(ssid: try WiFiText(ssid)))
        case .wifi(let ssid, .protected(let security, let cipher)):
            let name = try WiFiText(ssid)
            let password = try WiFiText(readPassword() ?? "")
            return .wifi(.protected(ssid: name, password: password, security: security, cipher: cipher))
        }
    }

    private func clock(at time: TimeOfDay?) -> ClockTime {
        let current = ClockTime(date: now())
        guard let time else { return current }
        return ClockTime(
            year: current.year, month: current.month, day: current.day,
            hour: time.hour, minute: time.minute, second: 0)
    }

    private func load(_ file: String) throws -> [Program] {
        try JSONDecoder().decode([Program].self, from: Data(contentsOf: URL(filePath: file)))
    }

    private func printFrames(_ work: Work, _ invocation: Invocation) {
        let commands: [Command] = switch work {
        case .discover: [.discover]
        case .time(let time), .fault(_, let time): [.timeSync(time)]
        case .clear: [.clearPrograms]
        case .upload(let programs, _): UploadSequence.steps(for: programs).map(\.command)
        case .wifi(let configuration): configuration.steps.map(\.command)
        case .preview(let program): [.beginPreview(name: program.name), .endProgram]
        }
        for command in commands {
            output(JournalingTransport.dump(FrameCodec.encode(command, for: invocation.mac)))
        }
    }

    // MARK: Execution

    private func execute(_ work: Work, _ invocation: Invocation) async throws -> Int32 {
        let transport = try makeTransport(invocation)
        let client = ControllerClient(transport: transport, timing: timing)
        do {
            let code = try await perform(work, invocation, client, transport)
            await client.close()
            return code
        } catch {
            await client.close()
            throw error
        }
    }

    private func perform(
        _ work: Work, _ invocation: Invocation, _ client: ControllerClient, _ transport: any Transport
    ) async throws -> Int32 {
        if case .discover = work {
            let controllers = try await client.discover()
            for controller in controllers { output("\(controller.id)  \(controller.host)") }
            if controllers.isEmpty { output("no controller answered") }
            return controllers.isEmpty ? 2 : 0
        }
        guard let mac = invocation.mac else { throw UsageError("missing --mac") }
        let controller: Controller
        if let host = invocation.host {
            controller = Controller(id: mac, host: host)
        } else {
            guard let match = try await client.discover().first(where: { $0.id == mac }) else {
                output("controller \(mac) did not answer")
                return 2
            }
            controller = match
        }
        if invocation.isDestructive {
            output("This changes controller \(mac) and cannot be undone. Type its identifier to continue:")
            guard readInput() == mac.description else {
                output("cancelled")
                return 3
            }
        }
        switch work {
        case .discover: break
        case .time(let time): try await client.syncTime(time, on: controller)
        case .clear: try await client.clearPrograms(on: controller)
        case .wifi(let configuration): try await client.join(configuration, on: controller)
        case .preview(let program):
            try await client.preview(program, on: controller) { slot in output("slot \(slot + 1)/48") }
        case .upload(let programs, let abortAfter):
            try await upload(programs, abortAfter, controller, client)
        case .fault(let fault, let time):
            try await sendFault(fault, time, controller, transport)
            output("sent: compare the replies in the journal")
            return 0
        }
        output("done")
        return 0
    }

    private func upload(
        _ programs: [Program], _ abortAfter: Int?, _ controller: Controller, _ client: ControllerClient
    ) async throws {
        let output = self.output
        let task = Task {
            try await client.upload(programs, to: controller) { progress in
                output("\(progress.program + 1)/\(progress.programCount)  \(progress.name)  slot \(progress.slotsDone)/48")
                let sent = progress.program * Limits.slotCount + progress.slotsDone
                if let abortAfter, sent >= abortAfter { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func sendFault(
        _ fault: Invocation.Fault, _ time: ClockTime, _ controller: Controller, _ transport: any Transport
    ) async throws {
        var frame = FrameCodec.encode(.timeSync(time), for: controller.id)
        switch fault {
        case .checksum: frame[61] &+= 1
        case .mac: frame[60] ^= 0x01
        }
        try await transport.send(frame, to: Endpoint(host: controller.host, port: 5000))
        try await Task.sleep(for: timing.ackTimeout + timing.ackTimeout)
    }

    static func explain(_ error: any Error) -> String {
        switch error {
        case let error as UsageError: error.message
        case TransportError.portInUse(let port): "UDP port \(port) is already in use: quit the other application"
        case ClientError.noPrograms: "the file holds no program"
        case ClientError.tooManyPrograms(let count): "the file holds \(count) programs, the limit is \(Limits.maxPrograms)"
        case ClientError.noAcknowledgement(.endPreview), ClientError.unreachable(.endPreview, _):
            "closing frame not acknowledged: the controller may still be in preview"
        case ClientError.noAcknowledgement(let step): "no acknowledgement at step \(step)"
        case ClientError.nameNotAccepted(let program):
            "program \(program + 1): the controller accepts names of 1 to \(Limits.controllerNameBytes) printable ASCII characters"
        case ClientError.refused(let step): "the controller refused step \(step)"
        case ClientError.unreachable(let step, let cause): "cannot send at step \(step): \(cause)"
        case ClientError.broadcastFailed(let cause): "cannot broadcast: \(cause)"
        case ValidationError.tooLong(let bytes, let limit): "text uses \(bytes) bytes, the limit is \(limit)"
        case is CancellationError: "interrupted"
        default: "\(error)"
        }
    }
}
