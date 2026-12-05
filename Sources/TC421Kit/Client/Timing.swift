public struct Timing: Sendable {
    public var attempts = 3
    public var ackTimeout: Duration = .seconds(1)
    public var slotPause: Duration = .milliseconds(50)
    /// Wait after a program start: a slot sent sooner is lost (observed between 0.25 and 0.5 s).
    public var programPause: Duration = .seconds(1)
    public var repeatInterval: Duration = .milliseconds(300)
    public var discoveryWindow: Duration = .seconds(1)
    public var previewHold: Duration = .milliseconds(500)
    public var previewStep: Duration = .milliseconds(10)

    public init() {}

    public static let standard = Timing()
}
