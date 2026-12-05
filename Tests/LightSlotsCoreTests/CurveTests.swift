import Testing
@testable import LightSlotsCore

@Suite struct CurveTests {
    @Test func steppedCurveHoldsEachSlot() {
        let points = Curve.stepped([0, 100])
        #expect(points == [.init(x: 0, y: 0), .init(x: 1, y: 0), .init(x: 1, y: 100), .init(x: 2, y: 100)])
    }

    @Test func smoothCurveGoesThroughEveryValueWithoutOvershoot() {
        let values = [0, 0, 100, 100, 30, 80, 0]
        let segments = Curve.smooth(values)
        #expect(segments.count == values.count)
        for (index, segment) in segments.enumerated() {
            let low = Double(min(values[index], values[min(index + 1, values.count - 1)]))
            let high = Double(max(values[index], values[min(index + 1, values.count - 1)]))
            #expect(segment.start.y == Double(values[index]))
            for y in [segment.control1.y, segment.control2.y] { #expect(y >= low - 0.001 && y <= high + 0.001) }
        }
        #expect(segments.last?.end == .init(x: 7, y: 0))
    }
}
