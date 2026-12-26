import Foundation
import Testing
@testable import Receptor

struct RateMeterTests {
    @Test func reportsEventsPerSecondUntilALongGap() {
        var meter = RateMeter()
        for index in 0...300 {
            meter.record(Double(index) / 120)
        }
        #expect(meter.rate == 120)

        meter.record(5)
        #expect(meter.rate == 0)
    }
}
