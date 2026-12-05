/// The 12 raw bytes a controller uses to identify itself.
public struct DeviceID: Hashable, Sendable, CustomStringConvertible {
    public static let byteCount = 12
    public let bytes: [UInt8]

    public init(bytes: [UInt8]) throws(ValidationError) {
        guard bytes.count == Self.byteCount else { throw .malformedDeviceID }
        self.bytes = bytes
    }

    /// Accepts what `description` produces: 12 characters, or 24 hexadecimal digits.
    public init(_ text: String) throws(ValidationError) {
        let raw = Array(text.utf8)
        guard raw.count == 2 * Self.byteCount else {
            try self.init(bytes: raw)
            return
        }
        var decoded: [UInt8] = []
        for index in stride(from: 0, to: raw.count, by: 2) {
            guard let byte = UInt8(String(decoding: raw[index...index + 1], as: UTF8.self), radix: 16) else {
                throw .malformedDeviceID
            }
            decoded.append(byte)
        }
        try self.init(bytes: decoded)
    }

    public var description: String {
        if bytes.allSatisfy({ (0x21...0x7E).contains($0) }) {
            return String(decoding: bytes, as: UTF8.self)
        }
        return bytes.map { String($0, radix: 16, uppercase: true).leftPadded(to: 2) }.joined()
    }
}

extension String {
    func leftPadded(to width: Int) -> String {
        String(repeating: "0", count: max(0, width - count)) + self
    }
}

public struct Controller: Hashable, Sendable, Identifiable {
    public let id: DeviceID
    public let host: String

    public init(id: DeviceID, host: String) {
        self.id = id
        self.host = host
    }
}
