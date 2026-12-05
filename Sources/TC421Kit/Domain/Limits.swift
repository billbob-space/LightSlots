public enum Limits {
    public static let slotCount = 48
    public static let channelCount = 5
    public static let maxLevel = 100
    public static let nameBytes = 12
    /// Longest program name the controller accepts; longer names are answered `87`.
    public static let controllerNameBytes = 9
    /// Characters of a program name shown on the controller's screen.
    public static let controllerVisibleCharacters = 7
    public static let wifiBytes = 32
    public static let maxPrograms = 20
    public static let iconCount = 10
}

public enum ValidationError: Error, Equatable, Sendable {
    case empty
    case tooLong(bytes: Int, limit: Int)
    case controlCharacter
    case channelCount(Int)
    case levelOutOfRange(Int)
    case slotCount(Int)
    case iconOutOfRange(Int)
    case malformedDeviceID
}
