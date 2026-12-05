import Synchronization
import Testing
import TC421Simulator
@testable import TC421Kit

@Suite struct JournalingTransportTests {
    @Test func recordsBothDirectionsWithAllBytes() async throws {
        let lines = Mutex<[String]>([])
        let device = try DeviceID("AABBCCDDEEFF")
        let journal = JournalingTransport(SimulatedController(identity: device)) { line in
            lines.withLock { $0.append(line) }
        }
        let client = ControllerClient(transport: journal, timing: .fast)
        try await client.clearPrograms(on: Controller(id: device, host: "10.0.0.9"))
        await client.close()
        let recorded = lines.withLock { $0 }
        #expect(recorded.count == 2)
        #expect(recorded[0].hasPrefix("> 10.0.0.9:5000 [64] 55 AA 05 FE"))
        #expect(recorded[1].hasPrefix("< 10.0.0.9:5000 [64] 88 00"))
    }

    @Test func masksWiFiSecrets() throws {
        let secret = try WiFiText("topsecret")
        let line = JournalingTransport.dump(FrameCodec.encode(.wifiPassword(secret)))
        let hex = secret.bytes.map { String($0, radix: 16, uppercase: true) }.joined(separator: " ")
        #expect(!line.contains(hex))
        #expect(line.hasPrefix("[64] 55 AA 18 00 00 09 02 ** **"))
    }
}
