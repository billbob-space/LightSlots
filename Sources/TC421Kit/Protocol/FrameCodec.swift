public enum Reply: Hashable, Sendable {
    /// `header` is byte 0: 0x88 is expected but not enforced here.
    case discovery(DeviceID, header: UInt8)
    case acknowledgement(DeviceID, code: UInt8)
}

public enum FrameCodec {
    public static let size = 64
    static let macOffset = 49
    static let checksumOffset = 61

    public static func encode(_ command: Command, for device: DeviceID? = nil) -> [UInt8] {
        var frame = [UInt8](repeating: 0, count: size)
        frame[0] = 0x55
        frame[1] = 0xAA

        func put(_ opcode: UInt8, _ sub: UInt8 = 0, length: Int = 0, _ payload: [UInt8] = []) {
            frame[2] = opcode
            frame[3] = sub
            frame[5] = UInt8(length)
            frame.replaceSubrange(6..<(6 + payload.count), with: payload)
        }

        switch command {
        case .discover:
            put(0x17, length: 3, [0xDD, 0xEE, 0xFF])
        case .timeSync(let time):
            let year = UInt16(clamping: time.year)
            put(0x02, length: 7, [
                UInt8(year >> 8), UInt8(year & 0xFF), UInt8(time.month), UInt8(time.day),
                UInt8(time.hour), UInt8(time.minute), UInt8(time.second),
            ])
        case .beginProgram(let index, let name):
            put(0x01, 0x01, length: name.bytes.count, [UInt8(index)] + name.bytes)
        case .slot(let index, let slot):
            put(0x01, 0x02, length: 8, [UInt8(index), UInt8(index / 2), index % 2 == 1 ? 30 : 0] + slot.levels)
        case .endProgram:
            put(0x03, 0x08)
        case .endAll:
            put(0x04, 0x0A)
        case .clearPrograms:
            put(0x05, 0xFE)
        case .wifiSSID(let ssid, let security, let cipher):
            put(0x18, length: ssid.bytes.count, [1] + ssid.bytes)
            frame[39] = security.rawValue
            frame[40] = cipher.rawValue
        case .wifiPassword(let password):
            put(0x18, length: password.bytes.count, [2] + password.bytes)
        case .wifiOpenSSID(let ssid):
            put(0x18, length: ssid.bytes.count, [3] + ssid.bytes)
        case .beginPreview(let name):
            put(0x06, 0x01, length: name.bytes.count, name.bytes)
        case .previewLevels(let slot):
            put(0x06, 0x02, length: Limits.channelCount, slot.levels)
        }

        if let device {
            frame.replaceSubrange(macOffset..<(macOffset + DeviceID.byteCount), with: device.bytes)
        }
        frame[checksumOffset] = checksum(frame)
        return frame
    }

    /// Sum of bytes 0 to 48, modulo 256. The device identifier is not covered.
    public static func checksum(_ frame: [UInt8]) -> UInt8 {
        frame[0..<macOffset].reduce(0, &+)
    }

    /// Longer datagrams are read up to 64 bytes, shorter ones are ignored.
    public static func decode(_ bytes: [UInt8]) -> Reply? {
        guard bytes.count >= size, bytes[1] == 0 else { return nil }
        if bytes[2] == 0x17 {
            guard let id = try? DeviceID(bytes: Array(bytes[4..<16])) else { return nil }
            return .discovery(id, header: bytes[0])
        }
        guard bytes[0] == 0x88, let id = try? DeviceID(bytes: Array(bytes[macOffset..<checksumOffset])) else {
            return nil
        }
        return .acknowledgement(id, code: bytes[4])
    }
}
