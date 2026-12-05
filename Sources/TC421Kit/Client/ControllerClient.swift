/// Talks to controllers over one transport. Runs one operation at a time.
public actor ControllerClient {
    private struct Pending {
        let id: DeviceID
        let code: UInt8
        let refusal: UInt8?
        /// Yields true for the acknowledgement, false for a refusal.
        let signal: AsyncStream<Bool>.Continuation
    }

    let transport: any Transport
    let timing: Timing
    private let port: UInt16
    private var pump: Task<Void, Never>?
    private var pending: Pending?
    private var found: [Controller] = []
    private var isBusy = false
    private var sessionEnds: [DeviceID: ContinuousClock.Instant] = [:]

    public init(transport: any Transport, port: UInt16 = 5000, timing: Timing = .standard) {
        self.transport = transport
        self.port = port
        self.timing = timing
    }

    public func close() async {
        pump?.cancel()
        await transport.close()
    }

    // MARK: Operations

    public func discover() async throws -> [Controller] {
        try await exclusively {
            found = []
            let frame = FrameCodec.encode(.discover)
            let first = await broadcastError(frame)
            try await Task.sleep(for: timing.repeatInterval)
            let second = await broadcastError(frame)
            if let first, second != nil { throw ClientError.broadcastFailed(first) }
            try await Task.sleep(for: timing.discoveryWindow - timing.repeatInterval)
            return found
        }
    }

    public func syncTime(_ time: ClockTime, on controller: Controller) async throws {
        try await exclusively { try await request(.timeSync(time), on: controller, step: .timeSync) }
    }

    public func clearPrograms(on controller: Controller) async throws {
        try await exclusively { try await request(.clearPrograms, on: controller, step: .clearPrograms) }
    }

    // MARK: Plumbing

    func markSessionEnd(on controller: Controller) {
        sessionEnds[controller.id] = .now
    }

    /// Sleeps out the rest of `Timing.endAllCooldown` since this controller's last session.
    func waitAfterLastSession(on controller: Controller) async throws {
        guard let end = sessionEnds[controller.id] else { return }
        let remaining = timing.endAllCooldown - (ContinuousClock.now - end)
        if remaining > .zero { try await Task.sleep(for: remaining) }
    }

    func exclusively<T: Sendable>(_ body: () async throws -> T) async throws -> T {
        guard !isBusy else { throw ClientError.busy }
        isBusy = true
        defer { isBusy = false }
        startPump()
        return try await body()
    }

    /// Sends without expecting an acknowledgement.
    func post(_ command: Command, to controller: Controller) async throws(TransportError) {
        try await transport.send(FrameCodec.encode(command, for: controller.id), to: endpoint(of: controller))
    }

    /// Sends and waits for the matching acknowledgement. An acknowledgement received
    /// outside this wait is dropped, so a late one cannot validate another command.
    func request(_ command: Command, on controller: Controller, step: Step) async throws {
        guard let code = command.acknowledgement else { preconditionFailure("\(command) has no acknowledgement") }
        var sendError: TransportError?
        for _ in 0..<timing.attempts {
            try Task.checkCancellation()
            let (signals, signal) = AsyncStream.makeStream(of: Bool.self, bufferingPolicy: .bufferingNewest(1))
            pending = Pending(id: controller.id, code: code, refusal: command.refusal, signal: signal)
            defer {
                pending = nil
                signal.finish()
            }
            do {
                try await post(command, to: controller)
                sendError = nil
            } catch {
                sendError = error
            }
            switch await Self.firstSignal(signals, within: timing.ackTimeout) {
            case true?: return
            case false?: throw ClientError.refused(step)
            case nil: continue
            }
        }
        try Task.checkCancellation()
        if let sendError { throw ClientError.unreachable(step, sendError) }
        throw ClientError.noAcknowledgement(step)
    }

    private func endpoint(of controller: Controller) -> Endpoint {
        Endpoint(host: controller.host, port: port)
    }

    private func broadcastError(_ frame: [UInt8]) async -> TransportError? {
        do {
            try await transport.broadcast(frame)
            return nil
        } catch {
            return error
        }
    }

    /// The first answer, or nil after the timeout.
    private static func firstSignal(_ signals: AsyncStream<Bool>, within timeout: Duration) async -> Bool? {
        await withTaskGroup(of: Bool?.self) { group in
            group.addTask {
                for await accepted in signals { return accepted }
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let result = await group.next() ?? nil
            group.cancelAll()
            return result
        }
    }

    private func startPump() {
        guard pump == nil else { return }
        let incoming = transport.incoming
        pump = Task { [weak self] in
            for await datagram in incoming { await self?.handle(datagram) }
        }
    }

    private func handle(_ datagram: Datagram) {
        switch FrameCodec.decode(datagram.bytes) {
        case .discovery(let id, _):
            guard !found.contains(where: { $0.id == id }) else { return }
            found.append(Controller(id: id, host: datagram.source.host))
        case .acknowledgement(let id, let code):
            guard let pending, pending.id == id else { return }
            if code == pending.code {
                pending.signal.yield(true)
            } else if code == pending.refusal {
                pending.signal.yield(false)
            }
        case nil:
            return
        }
    }
}
