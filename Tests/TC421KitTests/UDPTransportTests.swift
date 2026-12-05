import Synchronization
import Testing
@testable import TC421Kit

@Suite struct UDPTransportTests {
    func first(_ transport: UDPTransport) async -> Datagram? {
        for await datagram in transport.incoming { return datagram }
        return nil
    }

    @Test func exchangesDatagramsOnLoopback() async throws {
        let a = try UDPTransport(localPort: 0)
        let b = try UDPTransport(localPort: 0)
        try await a.send([1, 2, 3], to: Endpoint(host: "127.0.0.1", port: b.localPort))
        let received = await first(b)
        #expect(received?.bytes == [1, 2, 3])
        #expect(received?.source == Endpoint(host: "127.0.0.1", port: a.localPort))
        await a.close()
        await b.close()
    }

    @Test func keepsTheRealLengthOfLongDatagrams() async throws {
        let a = try UDPTransport(localPort: 0)
        let b = try UDPTransport(localPort: 0)
        try await a.send(Array(repeating: 7, count: 100), to: Endpoint(host: "127.0.0.1", port: b.localPort))
        #expect(await first(b)?.bytes.count == 100)
        await a.close()
        await b.close()
    }

    @Test func broadcastSucceedsWhenOneTargetWorks() async throws {
        let receiver = try UDPTransport(localPort: 0)
        let sender = try UDPTransport(
            localPort: 0, remotePort: receiver.localPort, broadcastHosts: { ["not-an-address", "127.0.0.1"] })
        try await sender.broadcast([9])
        #expect(await first(receiver)?.bytes == [9])
        await sender.close()
        await receiver.close()
    }

    @Test func broadcastFailsWhenNoTargetWorks() async throws {
        let sender = try UDPTransport(localPort: 0, broadcastHosts: { ["not-an-address"] })
        await #expect(throws: TransportError.invalidAddress("not-an-address")) { try await sender.broadcast([9]) }
        await sender.close()
        let isolated = try UDPTransport(localPort: 0, broadcastHosts: { [] })
        await #expect(throws: TransportError.self) { try await isolated.broadcast([9]) }
        await isolated.close()
    }

    @Test func reportsTheResultOfEachBroadcastTarget() async throws {
        let receiver = try UDPTransport(localPort: 0)
        let results = Mutex<[String: TransportError?]>([:])
        let sender = try UDPTransport(
            localPort: 0, remotePort: receiver.localPort, broadcastHosts: { ["not-an-address", "127.0.0.1"] },
            onBroadcast: { host, error in results.withLock { $0[host] = .some(error) } })
        try await sender.broadcast([9])
        #expect(results.withLock { $0 } == ["not-an-address": .invalidAddress("not-an-address"), "127.0.0.1": nil])
        await sender.close()
        await receiver.close()
    }

    @Test func reportsABusyPort() async throws {
        let holder = try UDPTransport(localPort: 0)
        #expect(throws: TransportError.portInUse(holder.localPort)) { try UDPTransport(localPort: holder.localPort) }
        await holder.close()
    }

    @Test func refusesToSendOnceClosed() async throws {
        let transport = try UDPTransport(localPort: 0)
        await transport.close()
        await #expect(throws: TransportError.closed) {
            try await transport.send([1], to: Endpoint(host: "127.0.0.1", port: 9))
        }
        for await _ in transport.incoming { Issue.record("closed transport delivered data") }
    }

    @Test func computesDirectedBroadcast() {
        #expect(InterfaceList.directedBroadcast(address: 0xC0A8_0117, mask: 0xFFFF_FF00) == "192.168.1.255")
        #expect(InterfaceList.directedBroadcast(address: 0x0A0A_6402, mask: 0xFFFF_FE00) == "10.10.101.255")
        #expect(InterfaceList.directedBroadcast(address: 0x0A00_0001, mask: 0xFFFF_FFFF) == nil)
        #expect(InterfaceList.directedBroadcast(address: 0x0A00_0001, mask: 0xFFFF_FFFE) == nil)
    }

    @Test func neverListsLoopback() {
        #expect(!InterfaceList.broadcastHosts().contains { $0.hasPrefix("127.") })
    }
}
