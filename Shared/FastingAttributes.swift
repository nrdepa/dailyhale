import Foundation
import ActivityKit

/// Live Activity for the fasting timer (Lock Screen + Dynamic Island).
nonisolated struct FastingAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
    }

    var plannedHours: Double
}
