import Foundation
import Testing
@testable import Receptor

struct RateMeterTests {
    @Test func reportsEventsPerSecond() {
        var meter = RateMeter()
        for index in 0...240 {
            meter.record(Double(index) / 120)
        }
        #expect(meter.rate == 120)
    }

    @Test func reportsZeroAfterALongGap() {
        var meter = RateMeter()
        meter.record(0)
        meter.record(0.5)
        meter.record(5)
        #expect(meter.rate == 0)
    }
}
