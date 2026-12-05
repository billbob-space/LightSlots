public struct Timing: Sendable {
    public var attempts = 3
    public var ackTimeout: Duration = .seconds(1)
    public var slotPause: Duration = .milliseconds(50)
    /// Wait after a program start: a slot sent sooner is lost (observed between 0.25 and 0.5 s).
    public var programPause: Duration = .seconds(1)
    /// Wait between an end of session and the next program start: a start sent sooner is
    /// ignored, and insisting locks the controller until a power cycle (observed: 4–5 s).
    public var endAllCooldown: Duration = .seconds(6)
    public var repeatInterval: Duration = .milliseconds(300)
    public var discoveryWindow: Duration = .seconds(1)
    /// Live control resends the current levels this often, so the controller stays on them.
    public var liveRefresh: Duration = .seconds(1)
    /// Shortest gap between two live level changes.
    public var liveStep: Duration = .milliseconds(80)
    public var previewHold: Duration = .milliseconds(500)
    public var previewStep: Duration = .milliseconds(10)

    public init() {}

    public static let standard = Timing()
}
