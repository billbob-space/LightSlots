public enum WiFiSecurity: UInt8, Sendable {
    case wpaPSK = 1
    case wpa2PSK = 2
}

public enum WiFiCipher: UInt8, Sendable {
    case aes = 1
    case tkip = 2
}

/// One case per frame the controller understands.
public enum Command: Hashable, Sendable {
    case discover
    case timeSync(ClockTime)
    case beginProgram(index: Int, name: ProgramName)
    case slot(index: Int, Slot)
    case endProgram
    case endAll
    case clearPrograms
    case wifiSSID(WiFiText, security: WiFiSecurity, cipher: WiFiCipher)
    case wifiPassword(WiFiText)
    case wifiOpenSSID(WiFiText)
    case beginPreview(name: ProgramName)
    case previewLevels(Slot)

    /// Acknowledgement code expected at byte 4, nil when none is expected.
    public var acknowledgement: UInt8? {
        switch self {
        case .beginProgram: 0x80
        case .slot: 0x81
        case .clearPrograms: 0x82
        case .endProgram: 0x83
        case .timeSync: 0x85
        case .endAll: 0x91
        case .wifiSSID: 0x70
        case .wifiPassword: 0x72
        case .wifiOpenSSID: 0x74
        case .discover, .beginPreview, .previewLevels: nil
        }
    }

    /// Code the controller sends instead of the acknowledgement to refuse the frame.
    public var refusal: UInt8? {
        if case .beginProgram = self { 0x87 } else { nil }
    }
}
