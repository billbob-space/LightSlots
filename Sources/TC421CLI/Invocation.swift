import TC421Kit

public struct UsageError: Error, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

public struct TimeOfDay: Equatable, Sendable {
    public let hour, minute: Int

    init?(_ text: String) {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 2, let hour = parts[0], let minute = parts[1],
            (0...23).contains(hour), (0...59).contains(minute)
        else { return nil }
        self.hour = hour
        self.minute = minute
    }
}

public struct Invocation: Equatable, Sendable {
    public enum Fault: String, Sendable { case checksum, mac }

    public enum WiFiMode: Equatable, Sendable {
        case open
        case protected(WiFiSecurity, WiFiCipher)
    }

    public enum Action: Equatable, Sendable {
        case help
        case sample(file: String, count: Int)
        case discover
        case time(at: TimeOfDay?)
        case fault(Fault)
        case preview(file: String)
        case upload(file: String, abortAfter: Int?)
        case clear
        case wifi(ssid: String, WiFiMode)
    }

    public var action: Action
    public var mac: DeviceID?
    public var host: String?
    public var fromPort: UInt16 = 5000
    public var logFile: String?
    public var dryRun = false

    public var isDestructive: Bool {
        switch action {
        case .upload, .clear, .wifi: true
        default: false
        }
    }

    public static let usage = """
        usage: tc421 <command> [options]

          discover                       find controllers
          time      --mac MAC [--at HH:MM]   set the clock
          preview   --mac MAC --file F   play the first program
          fault     checksum|mac --mac MAC   send a deliberately wrong time frame
          upload    --mac MAC --file F [--abort-after N]   (destructive)
          clear     --mac MAC                              (destructive)
          wifi      --mac MAC --ssid S (--open | [--security wpa|wpa2] [--cipher aes|tkip]) --reset-known   (destructive)
          sample    --file F [--count 1|2]   write test programs

        options: --host IP  --from-port N  --log FILE  --dry-run
        """

    public static func parse(_ arguments: [String]) throws(UsageError) -> Invocation {
        var rest = arguments[...]
        guard let command = rest.popFirst() else { return Invocation(action: .help) }
        var positional: [String] = []
        var values: [String: String] = [:]
        var flags: Set<String> = []
        let valued: Set<String> = [
            "--mac", "--host", "--file", "--from-port", "--log", "--abort-after", "--at", "--count",
            "--ssid", "--security", "--cipher",
        ]
        let flagNames: Set<String> = ["--dry-run", "--open", "--reset-known"]
        while let item = rest.popFirst() {
            if valued.contains(item) {
                guard let value = rest.popFirst() else { throw UsageError("\(item) needs a value") }
                values[item] = value
            } else if flagNames.contains(item) {
                flags.insert(item)
            } else if item.hasPrefix("--") {
                throw UsageError("unknown option \(item)")
            } else {
                positional.append(item)
            }
        }

        func require(_ name: String) throws(UsageError) -> String {
            guard let value = values[name] else { throw UsageError("\(command) needs \(name)") }
            return value
        }

        let action: Action
        switch command {
        case "help", "--help", "-h": action = .help
        case "sample":
            guard let count = Int(values["--count"] ?? "2"), (1...2).contains(count) else {
                throw UsageError("--count needs 1 or 2")
            }
            action = .sample(file: try require("--file"), count: count)
        case "discover": action = .discover
        case "time":
            var at: TimeOfDay?
            if let text = values["--at"] {
                at = TimeOfDay(text)
                guard at != nil else { throw UsageError("--at needs HH:MM") }
            }
            action = .time(at: at)
        case "preview": action = .preview(file: try require("--file"))
        case "clear": action = .clear
        case "fault":
            guard let name = positional.first, let fault = Fault(rawValue: name) else {
                throw UsageError("fault needs checksum or mac")
            }
            action = .fault(fault)
        case "upload":
            var abortAfter: Int?
            if let text = values["--abort-after"] {
                guard let count = Int(text), count > 0 else { throw UsageError("--abort-after needs a positive number") }
                abortAfter = count
            }
            action = .upload(file: try require("--file"), abortAfter: abortAfter)
        case "wifi":
            guard flags.contains("--reset-known") else {
                throw UsageError("wifi can strand the controller: add --reset-known once you know how to factory-reset it")
            }
            action = .wifi(ssid: try require("--ssid"), try wifiMode(values, flags))
        default:
            throw UsageError("unknown command \(command)")
        }

        var invocation = Invocation(action: action)
        invocation.host = values["--host"]
        invocation.logFile = values["--log"]
        invocation.dryRun = flags.contains("--dry-run")
        if let text = values["--from-port"] {
            guard let port = UInt16(text) else { throw UsageError("--from-port needs a port number") }
            invocation.fromPort = port
        }
        switch action {
        case .help, .sample, .discover:
            break
        default:
            do {
                invocation.mac = try DeviceID(try require("--mac"))
            } catch let error as UsageError {
                throw error
            } catch {
                throw UsageError("--mac needs the identifier shown by discover")
            }
        }
        return invocation
    }

    private static func wifiMode(_ values: [String: String], _ flags: Set<String>) throws(UsageError) -> WiFiMode {
        if flags.contains("--open") { return .open }
        let security: WiFiSecurity
        switch values["--security"] ?? "wpa" {
        case "wpa": security = .wpaPSK
        case "wpa2": security = .wpa2PSK
        default: throw UsageError("--security needs wpa or wpa2")
        }
        let cipher: WiFiCipher
        switch values["--cipher"] ?? "aes" {
        case "aes": cipher = .aes
        case "tkip": cipher = .tkip
        default: throw UsageError("--cipher needs aes or tkip")
        }
        return .protected(security, cipher)
    }
}
