import Foundation

public struct Slot: Hashable, Sendable {
    public let levels: [UInt8]

    public init(_ values: [Int]) throws(ValidationError) {
        guard values.count == Limits.channelCount else { throw .channelCount(values.count) }
        for value in values where !(0...Limits.maxLevel).contains(value) {
            throw .levelOutOfRange(value)
        }
        levels = values.map(UInt8.init)
    }
}

extension Slot: Codable {
    public init(from decoder: any Decoder) throws {
        try self.init([Int](from: decoder))
    }

    public func encode(to encoder: any Encoder) throws {
        try levels.map(Int.init).encode(to: encoder)
    }
}

public struct Program: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let name: ProgramName
    public let icon: Int
    public let slots: [Slot]

    public init(id: UUID = UUID(), name: String, icon: Int = 0, slots: [Slot]) throws(ValidationError) {
        guard (0..<Limits.iconCount).contains(icon) else { throw .iconOutOfRange(icon) }
        guard slots.count == Limits.slotCount else { throw .slotCount(slots.count) }
        self.id = id
        self.name = try ProgramName(name)
        self.icon = icon
        self.slots = slots
    }
}

extension Program: Codable {
    private enum CodingKeys: String, CodingKey { case id, name, icon, slots }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            name: container.decode(String.self, forKey: .name),
            icon: container.decodeIfPresent(Int.self, forKey: .icon) ?? 0,
            slots: container.decode([Slot].self, forKey: .slots)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name.description, forKey: .name)
        try container.encode(icon, forKey: .icon)
        try container.encode(slots, forKey: .slots)
    }
}
