/// Records every datagram before passing it on. Wi-Fi names and passwords are masked.
public final class JournalingTransport: Transport {
    public let incoming: AsyncStream<Datagram>
    private let base: any Transport
    private let record: @Sendable (String) -> Void
    private let relay: Task<Void, Never>

    public init(_ base: any Transport, record: @escaping @Sendable (String) -> Void) {
        self.base = base
        self.record = record
        let (stream, continuation) = AsyncStream.makeStream(of: Datagram.self)
        incoming = stream
        let source = base.incoming
        relay = Task {
            for await datagram in source {
                record("< \(datagram.source) \(Self.dump(datagram.bytes))")
                continuation.yield(datagram)
            }
            continuation.finish()
        }
    }

    public func send(_ bytes: [UInt8], to endpoint: Endpoint) async throws(TransportError) {
        record("> \(endpoint) \(Self.dump(bytes))")
        try await base.send(bytes, to: endpoint)
    }

    public func broadcast(_ bytes: [UInt8]) async throws(TransportError) {
        record("> broadcast \(Self.dump(bytes))")
        try await base.broadcast(bytes)
    }

    public func close() async {
        await base.close()
        await relay.value
    }

    public static func dump(_ bytes: [UInt8]) -> String {
        let isWiFiFrame = bytes.count > 38 && bytes[0] == 0x55 && bytes[1] == 0xAA && bytes[2] == 0x18
        let text = bytes.enumerated().map { index, byte in
            isWiFiFrame && (7...38).contains(index) ? "**" : String(byte, radix: 16, uppercase: true).leftPadded(to: 2)
        }
        return "[\(bytes.count)] " + text.joined(separator: " ")
    }
}
