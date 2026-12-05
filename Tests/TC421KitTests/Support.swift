import TC421Kit
import TC421Simulator

extension Timing {
    static let fast: Timing = {
        var timing = Timing()
        timing.ackTimeout = .milliseconds(80)
        timing.slotPause = .milliseconds(5)
        timing.programPause = .milliseconds(5)
        timing.repeatInterval = .milliseconds(20)
        timing.discoveryWindow = .milliseconds(120)
        timing.previewHold = .milliseconds(1)
        timing.previewStep = .milliseconds(1)
        timing.endAllCooldown = .zero
        timing.liveStep = .milliseconds(1)
        return timing
    }()
}

struct Bench {
    let device = try! DeviceID("AABBCCDDEEFF")
    let simulator: SimulatedController
    let client: ControllerClient
    var controller: Controller { Controller(id: device, host: "10.0.0.9") }

    init(_ behavior: SimulatedController.Behavior = .init(), timing: Timing = .fast) {
        simulator = SimulatedController(identity: device, behavior: behavior)
        client = ControllerClient(transport: simulator, timing: timing)
    }
}
