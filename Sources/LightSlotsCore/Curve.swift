/// Curve shapes in slot units: x from 0 to the slot count, y from 0 to 100.
public enum Curve {
    public struct Point: Equatable, Sendable {
        public let x, y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    public struct Segment: Equatable, Sendable {
        public let start, control1, control2, end: Point
    }

    public static func stepped(_ values: [Int]) -> [Point] {
        values.enumerated().flatMap { index, value in
            [Point(x: Double(index), y: Double(value)), Point(x: Double(index + 1), y: Double(value))]
        }
    }

    /// Monotone cubic interpolation (Fritsch–Carlson): never goes beyond the values.
    /// The last value is held until the end of the day.
    public static func smooth(_ values: [Int]) -> [Segment] {
        guard let last = values.last else { return [] }
        let y = values.map(Double.init) + [Double(last)]
        let slopes = zip(y.dropFirst(), y).map { $0 - $1 }
        var tangents = [slopes[0]]
        for index in 1..<slopes.count {
            let product = slopes[index - 1] * slopes[index]
            tangents.append(product <= 0 ? 0 : (slopes[index - 1] + slopes[index]) / 2)
        }
        tangents.append(slopes[slopes.count - 1])
        for (index, slope) in slopes.enumerated() {
            guard slope != 0 else {
                tangents[index] = 0
                tangents[index + 1] = 0
                continue
            }
            let a = tangents[index] / slope, b = tangents[index + 1] / slope
            let norm = a * a + b * b
            if norm > 9 {
                let scale = 3 / norm.squareRoot()
                tangents[index] = scale * a * slope
                tangents[index + 1] = scale * b * slope
            }
        }
        return slopes.indices.map { index in
            let x = Double(index)
            return Segment(
                start: Point(x: x, y: y[index]),
                control1: Point(x: x + 1 / 3, y: y[index] + tangents[index] / 3),
                control2: Point(x: x + 2 / 3, y: y[index + 1] - tangents[index + 1] / 3),
                end: Point(x: x + 1, y: y[index + 1]))
        }
    }
}
