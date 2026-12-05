public enum WiFiConfiguration: Hashable, Sendable {
    case open(ssid: WiFiText)
    case protected(ssid: WiFiText, password: WiFiText, security: WiFiSecurity, cipher: WiFiCipher)

    public var steps: [(step: Step, command: Command)] {
        switch self {
        case .open(let ssid):
            [(.wifiOpenSSID, .wifiOpenSSID(ssid))]
        case .protected(let ssid, let password, let security, let cipher):
            [
                (.wifiSSID, .wifiSSID(ssid, security: security, cipher: cipher)),
                (.wifiPassword, .wifiPassword(password)),
            ]
        }
    }
}

extension ControllerClient {
    /// The password is only sent once the SSID is acknowledged.
    public func join(_ configuration: WiFiConfiguration, on controller: Controller) async throws {
        try await exclusively {
            for (step, command) in configuration.steps {
                try await request(command, on: controller, step: step)
            }
        }
    }
}
