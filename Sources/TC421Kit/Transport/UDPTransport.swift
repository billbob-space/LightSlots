import Darwin
import Dispatch
import Synchronization

/// One IPv4 socket, bound to a fixed local port, used both to send and to receive.
public final class UDPTransport: Transport {
    public let incoming: AsyncStream<Datagram>
    public let localPort: UInt16
    private let remotePort: UInt16
    private let broadcastHosts: @Sendable () -> [String]
    private let onBroadcast: @Sendable (String, TransportError?) -> Void
    private let descriptor: Mutex<Int32?>
    private let source: any DispatchSourceRead
    private let continuation: AsyncStream<Datagram>.Continuation

    public init(
        localPort: UInt16 = 5000,
        remotePort: UInt16 = 5000,
        broadcastHosts: @escaping @Sendable () -> [String] = { ["255.255.255.255"] + InterfaceList.broadcastHosts() },
        onBroadcast: @escaping @Sendable (_ host: String, _ failure: TransportError?) -> Void = { _, _ in }
    ) throws(TransportError) {
        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw .socket(errno: errno) }
        var one: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &one, socklen_t(MemoryLayout<Int32>.size)) == 0,
            fcntl(fd, F_SETFL, O_NONBLOCK) == 0
        else {
            let code = errno
            Darwin.close(fd)
            throw .socket(errno: code)
        }
        var address = Self.address(host: "0.0.0.0", port: localPort)!
        guard Self.withSockaddr(&address, { bind(fd, $0, $1) }) == 0 else {
            let code = errno
            Darwin.close(fd)
            throw code == EADDRINUSE ? .portInUse(localPort) : .socket(errno: code)
        }
        var bound = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(fd, $0, &length) }
        }

        self.localPort = UInt16(bigEndian: bound.sin_port)
        self.remotePort = remotePort
        self.broadcastHosts = broadcastHosts
        self.onBroadcast = onBroadcast
        descriptor = Mutex(fd)
        let (stream, continuation) = AsyncStream.makeStream(of: Datagram.self, bufferingPolicy: .bufferingNewest(256))
        incoming = stream
        self.continuation = continuation
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "tc421.udp"))
        source.setEventHandler { Self.drain(fd, into: continuation) }
        source.setCancelHandler {
            Darwin.close(fd)
            continuation.finish()
        }
        source.activate()
    }

    deinit { source.cancel() }

    public func send(_ bytes: [UInt8], to endpoint: Endpoint) async throws(TransportError) {
        try sendNow(bytes, to: endpoint)
    }

    /// Succeeds when at least one interface accepted the datagram.
    public func broadcast(_ bytes: [UInt8]) async throws(TransportError) {
        var failure: TransportError = .sendFailed(errno: ENETUNREACH)
        var sent = false
        for host in broadcastHosts() {
            do {
                try sendNow(bytes, to: Endpoint(host: host, port: remotePort))
                sent = true
                onBroadcast(host, nil)
            } catch {
                failure = error
                onBroadcast(host, error)
            }
        }
        if !sent { throw failure }
    }

    public func close() async {
        descriptor.withLock { $0 = nil }
        source.cancel()
    }

    private func sendNow(_ bytes: [UInt8], to endpoint: Endpoint) throws(TransportError) {
        guard var address = Self.address(host: endpoint.host, port: endpoint.port) else {
            throw .invalidAddress(endpoint.host)
        }
        let failure: TransportError? = descriptor.withLock { fd in
            guard let fd else { return .closed }
            let count = Self.withSockaddr(&address) { sendto(fd, bytes, bytes.count, 0, $0, $1) }
            return count == bytes.count ? nil : .sendFailed(errno: errno)
        }
        if let failure { throw failure }
    }

    private static func drain(_ fd: Int32, into continuation: AsyncStream<Datagram>.Continuation) {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while true {
            var address = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    recvfrom(fd, &buffer, buffer.count, 0, $0, &length)
                }
            }
            guard count >= 0 else { return }
            let host = InterfaceList.dotted(UInt32(bigEndian: address.sin_addr.s_addr))
            let source = Endpoint(host: host, port: UInt16(bigEndian: address.sin_port))
            continuation.yield(Datagram(bytes: Array(buffer[0..<count]), source: source))
        }
    }

    private static func address(host: String, port: UInt16) -> sockaddr_in? {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return nil }
        return address
    }

    private static func withSockaddr<R>(
        _ address: inout sockaddr_in, _ body: (UnsafePointer<sockaddr>, socklen_t) -> R
    ) -> R {
        withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }
}
