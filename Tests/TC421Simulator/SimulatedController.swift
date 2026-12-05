import TC421Kit

/// In-memory controller. Its acknowledgement table is written independently
/// on purpose: it must not reuse `Command.acknowledgement`.
public actor SimulatedController: Transport {
    public struct Behavior: Sendable {
        /// Frames (0-based order of arrival) the controller never answers.
        public var silentFrames: Set<Int> = []
        /// Stops answering from this frame on.
        public var silentFrom = Int.max
        public var ackDelay: Duration = .zero
        public var duplicateAcks = false
        /// Answers with another device's identifier.
        public var ackIdentity: DeviceID?
        public var failSends = 0
        /// Drops a slot frame received sooner than this after a program start, as observed on hardware.
        public var beginPause: Duration = .zero
        /// Answers `87` to every program start, whatever its name.
        public var refuseNames = false
        /// Ignores a program start received sooner than this after an end of session, as observed on hardware.
        public var endAllLockout: Duration = .zero

        public init() {}
    }

    public nonisolated let incoming: AsyncStream<Datagram>
    public private(set) var received: [[UInt8]] = []
    private let continuation: AsyncStream<Datagram>.Continuation
    private let identity: DeviceID
    private var behavior: Behavior
    private var lastBegin: ContinuousClock.Instant?
    private var lastEndAll: ContinuousClock.Instant?

    public init(identity: DeviceID, behavior: Behavior = Behavior()) {
        self.identity = identity
        self.behavior = behavior
        (incoming, continuation) = AsyncStream.makeStream(of: Datagram.self)
    }

    public func send(_ bytes: [UInt8], to endpoint: Endpoint) async throws(TransportError) {
        try receive(bytes)
    }

    public func broadcast(_ bytes: [UInt8]) async throws(TransportError) {
        try receive(bytes)
    }

    public func close() { continuation.finish() }

    public func inject(_ bytes: [UInt8], from host: String = "10.0.0.9") {
        continuation.yield(Datagram(bytes: bytes, source: Endpoint(host: host, port: 5000)))
    }

    public func ack(code: UInt8, identity: DeviceID) -> [UInt8] {
        var reply = [UInt8](repeating: 0, count: 64)
        reply[0] = 0x88
        reply[4] = code
        reply.replaceSubrange(49..<61, with: identity.bytes)
        return reply
    }

    private func receive(_ bytes: [UInt8]) throws(TransportError) {
        if behavior.failSends > 0 {
            behavior.failSends -= 1
            throw .sendFailed(errno: 65)
        }
        let order = received.count
        received.append(bytes)
        guard order < behavior.silentFrom, !behavior.silentFrames.contains(order) else { return }
        let now = ContinuousClock.now
        if bytes[2] == 0x01, bytes[3] == 0x01 {
            if let lastEndAll, now - lastEndAll < behavior.endAllLockout { return }
            lastBegin = now
        }
        if bytes[2] == 0x04 { lastEndAll = now }
        if bytes[2] == 0x01, bytes[3] == 0x02, let lastBegin, now - lastBegin < behavior.beginPause { return }
        guard let reply = reply(to: bytes) else { return }
        let copies = behavior.duplicateAcks ? 2 : 1
        let delay = behavior.ackDelay
        Task {
            if delay > .zero { try? await Task.sleep(for: delay) }
            for _ in 0..<copies { inject(reply) }
        }
    }

    private func reply(to bytes: [UInt8]) -> [UInt8]? {
        if bytes[2] == 0x17 {
            var reply = [UInt8](repeating: 0, count: 64)
            reply[0] = 0x88
            reply[2] = 0x17
            reply.replaceSubrange(4..<16, with: identity.bytes)
            return reply
        }
        let code: UInt8
        switch (bytes[2], bytes[3], bytes[6]) {
        case (0x01, 0x01, _): code = behavior.refuseNames || bytes[5] >= 10 ? 0x87 : 0x80
        case (0x01, 0x02, _): code = 0x81
        case (0x05, _, _): code = 0x82
        case (0x03, _, _): code = 0x83
        case (0x02, _, _): code = 0x85
        case (0x04, _, _): code = 0x91
        case (0x18, _, 1): code = 0x70
        case (0x18, _, 2): code = 0x72
        case (0x18, _, 3): code = 0x74
        default: return nil
        }
        return ack(code: code, identity: behavior.ackIdentity ?? identity)
    }
}
