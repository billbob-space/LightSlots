import Foundation
import TC421Kit

public struct DeviceProfile: Codable, Equatable, Sendable {
    public var name: String
    public var icon: Int
    public init(name: String, icon: Int) { self.name = name; self.icon = icon }
}

/// The password itself lives in the keychain.
public struct WiFiPreferences: Codable, Equatable, Sendable {
    public var ssid: String
    public var isOpen: Bool
    public var security: UInt8
    public var cipher: UInt8
    public var remembersPassword: Bool

    public init(ssid: String, isOpen: Bool, security: UInt8, cipher: UInt8, remembersPassword: Bool) {
        self.ssid = ssid
        self.isOpen = isOpen
        self.security = security
        self.cipher = cipher
        self.remembersPassword = remembersPassword
    }
}

/// Everything the application remembers between two launches.
public struct Library: Codable, Equatable, Sendable {
    static let currentVersion = 1
    public private(set) var version = Library.currentVersion
    public var programs: [Program] = []
    public var devices: [String: DeviceProfile] = [:]
    public var wifi: WiFiPreferences?
    public init() {}
}

public struct LibraryStore: Sendable {
    public let file: URL
    public init(file: URL) { self.file = file }

    public struct Loaded: Sendable {
        public let library: Library
        /// Where an unreadable file was moved, so that it is never overwritten.
        public let setAside: URL?
    }

    public func load() throws -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            return Loaded(library: Library(), setAside: nil)
        }
        let data = try Data(contentsOf: file)
        if let library = try? JSONDecoder().decode(Library.self, from: data), library.version == Library.currentVersion {
            return Loaded(library: library, setAside: nil)
        }
        let copy = file.deletingPathExtension().appendingPathExtension("unreadable-\(UUID().uuidString).json")
        try FileManager.default.moveItem(at: file, to: copy)
        return Loaded(library: Library(), setAside: copy)
    }

    public func save(_ library: Library) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(library).write(to: file, options: .atomic)
    }
}
