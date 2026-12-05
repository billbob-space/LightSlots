import Testing
import TC421CLI
import TC421Kit

@Suite struct InvocationTests {
    let mac = "AABBCCDDEEFF"

    @Test func parsesDiscovery() throws {
        let invocation = try Invocation.parse(["discover", "--from-port", "0", "--log", "v1.log"])
        #expect(invocation.action == .discover)
        #expect(invocation.fromPort == 0)
        #expect(invocation.logFile == "v1.log")
    }

    @Test func parsesUpload() throws {
        let invocation = try Invocation.parse(["upload", "--mac", mac, "--file", "p.json", "--abort-after", "10"])
        #expect(invocation.action == .upload(file: "p.json", abortAfter: 10))
        #expect(invocation.mac == (try DeviceID(mac)))
        #expect(invocation.isDestructive)
    }

    @Test func parsesAChosenTime() throws {
        #expect(try Invocation.parse(["time", "--mac", mac]).action == .time(at: nil))
        let action = try Invocation.parse(["time", "--mac", mac, "--at", "23:45"]).action
        guard case .time(let at?) = action else {
            Issue.record("unexpected \(action)")
            return
        }
        #expect(at.hour == 23 && at.minute == 45)
    }

    @Test func wifiDefaultsToWPAAndAESAndNeedsTheResetFlag() throws {
        let invocation = try Invocation.parse(["wifi", "--mac", mac, "--ssid", "Home", "--reset-known"])
        #expect(invocation.action == .wifi(ssid: "Home", .protected(.wpaPSK, .aes)))
        #expect(throws: UsageError.self) { try Invocation.parse(["wifi", "--mac", mac, "--ssid", "Home"]) }
    }

    @Test func harmlessCommandsAreNotDestructive() throws {
        for command in [["discover"], ["time", "--mac", mac], ["fault", "mac", "--mac", mac]] {
            #expect(!(try Invocation.parse(command)).isDestructive)
        }
    }

    @Test(arguments: [
        ["launch"], ["time"], ["time", "--mac", "ABC"], ["upload", "--mac", "AABBCCDDEEFF"],
        ["fault", "other", "--mac", "AABBCCDDEEFF"], ["discover", "--from-port", "99999"], ["discover", "--nope"],
        ["upload", "--mac", "AABBCCDDEEFF", "--file", "p", "--abort-after", "0"], ["discover", "--log"],
        ["time", "--mac", "AABBCCDDEEFF", "--at", "24:00"], ["time", "--mac", "AABBCCDDEEFF", "--at", "9"],
        ["sample", "--file", "p", "--count", "3"],
    ])
    func refusesInvalidCommandLines(_ arguments: [String]) {
        #expect(throws: UsageError.self) { try Invocation.parse(arguments) }
    }

    @Test func noArgumentsShowsHelp() throws {
        #expect(try Invocation.parse([]).action == .help)
    }
}
