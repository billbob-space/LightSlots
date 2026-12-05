import Foundation
import Testing
@testable import TC421Kit

@Suite struct FrameCodecTests {
    let device = try! DeviceID("AABBCCDDEEFF")

    func vector(_ key: String) throws -> [UInt8] {
        let url = try #require(Bundle.module.url(forResource: "vectors", withExtension: "json", subdirectory: "Fixtures"))
        let all = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        let hex = Array(try #require(all[key]))
        return stride(from: 0, to: hex.count, by: 2).map { UInt8(String(hex[$0...($0 + 1)]), radix: 16)! }
    }

    static func cases() throws -> [(String, Command)] {
        let levels = try Slot([10, 20, 30, 40, 100])
        return [
            ("timesync", .timeSync(ClockTime(year: 2026, month: 12, day: 1, hour: 22, minute: 30, second: 15))),
            ("start", .beginProgram(index: 0, name: try ProgramName("Mode.1"))),
            ("slot", .slot(index: 15, levels)),
            ("stop", .endProgram),
            ("stopall", .endAll),
            ("clear", .clearPrograms),
            ("prevstart", .beginPreview(name: try ProgramName("Mode.1"))),
            ("prevdata", .previewLevels(levels)),
            ("wifi1", .wifiSSID(try WiFiText("MonWifi"), security: .wpa2PSK, cipher: .aes)),
            ("wifi2", .wifiPassword(try WiFiText("motdepasse"))),
            ("wifi3", .wifiOpenSSID(try WiFiText("MonWifi"))),
        ]
    }

    @Test func everyCommandMatchesItsGoldenFrame() throws {
        for (key, command) in try Self.cases() {
            #expect(FrameCodec.encode(command, for: device) == (try vector(key)), "\(key)")
        }
        #expect(FrameCodec.encode(.discover) == (try vector("search")))
    }

    @Test func lastSlotIsHalfPastElevenPM() throws {
        let frame = FrameCodec.encode(.slot(index: 47, try Slot([1, 2, 3, 4, 5])), for: device)
        #expect(Array(frame[6...13]) == [47, 23, 30, 1, 2, 3, 4, 5])
    }

    @Test func longestSSIDStopsBeforeSecurityBytes() throws {
        let ssid = try WiFiText(String(repeating: "x", count: 32))
        let frame = FrameCodec.encode(.wifiSSID(ssid, security: .wpaPSK, cipher: .tkip), for: device)
        #expect(Array(frame[7...38]) == ssid.bytes)
        #expect(Array(frame[39...40]) == [1, 2])
    }

    @Test func checksumIgnoresTheDeviceIdentifier() throws {
        let other = try DeviceID("001122334455")
        #expect(FrameCodec.encode(.endAll, for: device)[61] == FrameCodec.encode(.endAll, for: other)[61])
    }

    @Test func clockTimeIsGregorianLocalTime() {
        let date = Date(timeIntervalSince1970: 1_796_160_615)  // 2026-12-01 21:30:15 UTC
        let paris = TimeZone(identifier: "Europe/Paris")!
        #expect(ClockTime(date: date, timeZone: paris)
            == ClockTime(year: 2026, month: 12, day: 1, hour: 22, minute: 30, second: 15))
    }

    @Test func decodesDiscovery() {
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = 0x88
        bytes[2] = 0x17
        bytes.replaceSubrange(4..<16, with: device.bytes)
        #expect(FrameCodec.decode(bytes) == .discovery(device, header: 0x88))
        bytes[0] = 0x00
        #expect(FrameCodec.decode(bytes) == .discovery(device, header: 0x00))
    }

    @Test func decodesAcknowledgementAndChecksItsHeader() {
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = 0x88
        bytes[2] = 0x01
        bytes[4] = 0x81
        bytes.replaceSubrange(49..<61, with: device.bytes)
        #expect(FrameCodec.decode(bytes) == .acknowledgement(device, code: 0x81))
        bytes[0] = 0x00
        #expect(FrameCodec.decode(bytes) == nil)
    }

    @Test func ignoresOwnBroadcastAndWrongLengths() {
        #expect(FrameCodec.decode(FrameCodec.encode(.discover)) == nil)
        #expect(FrameCodec.decode([0x88, 0x00]) == nil)
        #expect(FrameCodec.decode([]) == nil)
        var long = [UInt8](repeating: 0, count: 80)
        long[2] = 0x17
        long.replaceSubrange(4..<16, with: device.bytes)
        #expect(FrameCodec.decode(long) == .discovery(device, header: 0))
    }
}
