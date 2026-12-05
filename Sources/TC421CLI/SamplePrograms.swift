import TC421Kit

/// Programs whose effect is easy to see: "Steps" drives channel 1, "Ramp" drives channel 2.
public enum SamplePrograms {
    public static func make(count: Int = 2) throws -> [Program] {
        let all = [
            try Program(name: "Steps", slots: (0..<Limits.slotCount).map { try Slot([$0 % 2 * 100, 0, 0, 0, 0]) }),
            try Program(name: "Ramp", slots: (0..<Limits.slotCount).map { try Slot([0, $0 * 2, 0, 0, 0]) }),
        ]
        return Array(all.prefix(count))
    }
}
