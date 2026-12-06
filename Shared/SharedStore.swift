import Foundation
import SwiftData

/// One SwiftData store shared by the app, widgets, controls and App Intents (via the App Group).
enum SharedStore {
    nonisolated static let appGroup = "group.app.dailyhale.shared"

    static let container: ModelContainer = makeContainer()

    /// The store stays on device (and in the user's encrypted device backup). It is deliberately not synced to iCloud:
    /// App Review Guideline 5.1.3(ii) says apps "may not store personal health information in iCloud".
    /// Health data the user wants to keep across devices goes to Apple Health instead.
    static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        let schema = Schema(DailyhaleSchema.models)
        if inMemory {
            return try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        }
        let groupAvailable = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
        let group: ModelConfiguration.GroupContainer = groupAvailable ? .identifier(appGroup) : .none
        let config = ModelConfiguration(schema: schema, groupContainer: group, cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: config) { return container }
        // Last resort so the app always launches; data won't persist in this case.
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
    }

    nonisolated static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
}

/// Totals for one day, used by Today, widgets and Siri.
struct DaySummary: Sendable {
    var date: Date
    var eaten: Nutrients
    var waterMl: Double
    var caffeineMg: Double
    var plan: DailyPlan
    var exerciseKcal: Double = 0

    var budget: Double { plan.calories + exerciseKcal }
    var remaining: Double { budget - eaten.kcal }
    var progress: Double { budget > 0 ? eaten.kcal / budget : 0 }

    static let placeholder = DaySummary(date: .now,
                                        eaten: Nutrients(kcal: 1240, protein: 82, carbs: 130, fat: 41),
                                        waterMl: 1500, caffeineMg: 160, plan: .fallback)
}

extension ModelContext {
    func profile() -> Profile {
        if let existing = try? fetch(FetchDescriptor<Profile>()).first { return existing }
        let profile = Profile()
        insert(profile)
        try? save()
        return profile
    }

    func latestWeightKg() -> Double? {
        var descriptor = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first?.kg
    }

    func entries(on day: Date, calendar: Calendar = .current) -> [FoodEntry] {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= start && $0.date < end },
                                                    sortBy: [SortDescriptor(\.date)])
        return (try? fetch(descriptor)) ?? []
    }

    func water(on day: Date, calendar: Calendar = .current) -> [WaterEntry] {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let descriptor = FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= start && $0.date < end })
        return (try? fetch(descriptor)) ?? []
    }

    func summary(for day: Date = .now, exerciseKcal: Double = 0) -> DaySummary {
        let profile = profile()
        let foods = entries(on: day)
        let drinks = water(on: day)
        let eaten = foods.reduce(Nutrients.zero) { $0 + $1.nutrients }
        let water = drinks.reduce(0) { $0 + $1.ml } + foods.reduce(0) { $0 + $1.waterMl }
        let caffeine = drinks.reduce(0) { $0 + $1.caffeineMg } + eaten.caffeineMg
        return DaySummary(date: day, eaten: eaten, waterMl: water, caffeineMg: caffeine,
                          plan: profile.plan(currentWeightKg: latestWeightKg()),
                          exerciseKcal: profile.addExerciseCalories ? exerciseKcal : 0)
    }

    func activeFast() -> FastingSession? {
        let descriptor = FetchDescriptor<FastingSession>(predicate: #Predicate { $0.end == nil },
                                                         sortBy: [SortDescriptor(\.start, order: .reverse)])
        return try? fetch(descriptor).first
    }
}
