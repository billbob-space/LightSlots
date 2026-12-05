public struct Endpoint: Hashable, Sendable, CustomStringConvertible {
    public let host: String
    public let port: UInt16

    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }

    public var description: String { "\(host):\(port)" }
}

public struct Datagram: Hashable, Sendable {
    public let bytes: [UInt8]
    public let source: Endpoint

    public init(bytes: [UInt8], source: Endpoint) {
        self.bytes = bytes
        self.source = source
    }
}

public enum TransportError: Error, Equatable, Sendable {
    case portInUse(UInt16)
    case socket(errno: Int32)
    case sendFailed(errno: Int32)
    case invalidAddress(String)
    case closed
}

public protocol Transport: Sendable {
    /// Single consumer.
    var incoming: AsyncStream<Datagram> { get }
    func send(_ bytes: [UInt8], to endpoint: Endpoint) async throws(TransportError)
    func broadcast(_ bytes: [UInt8]) async throws(TransportError)
    func close() async
}
