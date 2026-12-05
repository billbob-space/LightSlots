import Foundation
import TC421Kit

public enum ProgramFileError: Error, Equatable, Sendable {
    case notAProgramFile
    case unsupportedVersion(Int)
    case empty
}

/// The exchange format: a `.lightslots` JSON file.
public enum ProgramFile {
    private static let format = "lightslots"
    private static let version = 1

    private struct Header: Decodable {
        let format: String
        let version: Int
    }

    private struct Content: Codable {
        struct Item: Codable {
            let name: String
            let icon: Int?
            let slots: [Slot]
        }
        let format: String
        let version: Int
        let programs: [Item]
    }

    public static func encode(_ programs: [Program]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(Content(
            format: format, version: version,
            programs: programs.map { .init(name: $0.name.description, icon: $0.icon, slots: $0.slots) }))
    }

    /// Imported programs get new identities: an import never replaces anything.
    public static func decode(_ data: Data) throws(ProgramFileError) -> [Program] {
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == format else {
            throw .notAProgramFile
        }
        guard header.version == version else { throw .unsupportedVersion(header.version) }
        guard let content = try? JSONDecoder().decode(Content.self, from: data) else { throw .notAProgramFile }
        guard !content.programs.isEmpty else { throw .empty }
        do {
            return try content.programs.map { try Program(name: $0.name, icon: $0.icon ?? 0, slots: $0.slots) }
        } catch {
            throw .notAProgramFile
        }
    }
}

public enum CopyName {
    /// "Reef" → "Reef 2", shortened to fit what the controller accepts.
    public static func next(for name: String, existing: [String]) -> String {
        var base = name
        var number = 2
        if let space = name.lastIndex(of: " "), let current = Int(name[name.index(after: space)...]) {
            base = String(name[..<space])
            number = current + 1
        }
        while true {
            let suffix = " \(number)"
            var stem = base
            while stem.utf8.count + suffix.utf8.count > Limits.controllerNameBytes { stem.removeLast() }
            if !existing.contains(stem + suffix) { return stem + suffix }
            number += 1
        }
    }
}
