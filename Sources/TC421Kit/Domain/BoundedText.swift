import Foundation

/// Text that fits its protocol field. Too long means an error, never a silent cut.
enum BoundedText {
    static func validate(_ text: String, limit: Int) throws(ValidationError) -> String {
        guard !text.isEmpty else { throw .empty }
        guard !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
            throw .controlCharacter
        }
        let count = text.utf8.count
        guard count <= limit else { throw .tooLong(bytes: count, limit: limit) }
        return text
    }
}

public struct ProgramName: Hashable, Sendable, CustomStringConvertible {
    public let description: String
    public var bytes: [UInt8] { Array(description.utf8) }

    public init(_ raw: String) throws(ValidationError) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        description = try BoundedText.validate(trimmed, limit: Limits.nameBytes)
    }

    /// Printable ASCII and short enough for the controller: it refuses longer names
    /// and shows other characters blank.
    public var isAcceptedByController: Bool {
        description.utf8.count <= Limits.controllerNameBytes
            && description.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
    }
}

/// SSID or password. Not trimmed: spaces are legal in both.
public struct WiFiText: Hashable, Sendable {
    public let string: String
    public var bytes: [UInt8] { Array(string.utf8) }

    public init(_ raw: String) throws(ValidationError) {
        string = try BoundedText.validate(raw, limit: Limits.wifiBytes)
    }
}
