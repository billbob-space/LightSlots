public struct PreviewFrame: Hashable, Sendable {
    public enum Hold: Hashable, Sendable { case long, short }
    public let slotIndex: Int
    public let levels: [UInt8]
    public let hold: Hold
}

/// Frame list of a preview: one held frame when nothing changes, 101 interpolated frames otherwise.
public enum PreviewPlanner {
    public static let interpolationSteps = 100

    public static func frames(for slots: [Slot]) -> [PreviewFrame] {
        var frames: [PreviewFrame] = []
        var previous: [UInt8]?
        for (index, slot) in slots.enumerated() {
            if let previous, previous != slot.levels {
                for step in 0...interpolationSteps {
                    let levels = zip(previous, slot.levels).map { from, to in
                        interpolate(from: from, to: to, step: step)
                    }
                    frames.append(PreviewFrame(slotIndex: index, levels: levels, hold: .short))
                }
            } else {
                frames.append(PreviewFrame(slotIndex: index, levels: slot.levels, hold: .long))
            }
            previous = slot.levels
        }
        return frames
    }

    /// Single-precision arithmetic and half-up rounding.
    static func interpolate(from: UInt8, to: UInt8, step: Int) -> UInt8 {
        let delta = (Float(to) - Float(from)) / Float(interpolationSteps)
        return UInt8((Float(from) + Float(step) * delta + 0.5).rounded(.down))
    }
}
