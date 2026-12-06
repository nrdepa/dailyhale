import Foundation
import HealthKit
import Observation

/// Two-way Apple Health sync: reads weight, steps and active energy; writes food, water and weight.
@Observable
final class HealthService {
    private let store = HKHealthStore()
    let isAvailable = HKHealthStore.isHealthDataAvailable()

    private(set) var todaySteps: Double = 0
    private(set) var todayActiveKcal: Double = 0
    private(set) var todayExerciseMinutes: Double = 0
    private(set) var todayDistanceKm: Double = 0
    private(set) var lastNightSleepHours: Double = 0
    private(set) var weekSteps: [(Date, Double)] = []
    private(set) var hasRequested = false

    private static let entryKey = "DailyhaleEntryID"

    private var writeTypes: Set<HKSampleType> {
        Set([HKQuantityType(.dietaryEnergyConsumed), HKQuantityType(.dietaryProtein), HKQuantityType(.dietaryCarbohydrates),
             HKQuantityType(.dietaryFatTotal), HKQuantityType(.dietaryFiber), HKQuantityType(.dietarySugar),
             HKQuantityType(.dietarySodium), HKQuantityType(.dietaryCaffeine), HKQuantityType(.dietaryWater),
             HKQuantityType(.bodyMass), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType(),
             HKCategoryType(.mindfulSession), HKSampleType.stateOfMindType()])
    }

    private var readTypes: Set<HKObjectType> {
        Set([HKQuantityType(.bodyMass), HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned),
             HKQuantityType(.dietaryEnergyConsumed), HKQuantityType(.appleExerciseTime), HKQuantityType(.distanceWalkingRunning),
             HKCategoryType(.sleepAnalysis), HKCategoryType(.mindfulSession), HKObjectType.workoutType(),
             HKQuantityType(.height), HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)])
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
            hasRequested = true
            await refreshToday()
            return true
        } catch {
            return false
        }
    }

    func refreshToday() async {
        #if DEBUG
        if DemoData.isOn {
            // Fictional activity for App Store screenshots.
            todaySteps = 8_412; todayActiveKcal = 386; todayExerciseMinutes = 34; todayDistanceKm = 6.1
            lastNightSleepHours = 7.6
            let cal = Calendar.current
            weekSteps = (0..<7).map { i in
                (cal.date(byAdding: .day, value: -6 + i, to: cal.startOfDay(for: .now))!, [7_200, 9_850, 6_400, 11_200, 8_900, 10_300, 8_412][i])
            }
            return
        }
        #endif
        guard isAvailable else { return }
        todaySteps = await sumToday(.stepCount, unit: .count())
        todayActiveKcal = await sumToday(.activeEnergyBurned, unit: .kilocalorie())
        todayExerciseMinutes = await sumToday(.appleExerciseTime, unit: .minute())
        todayDistanceKm = await sumToday(.distanceWalkingRunning, unit: .meterUnit(with: .kilo))
        lastNightSleepHours = await sleepLastNight()
        weekSteps = await dailySteps(days: 7)
    }

    private func dailySteps(days: Int) async -> [(Date, Double)] {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: .now))!
        let predicate = HKSamplePredicate.quantitySample(type: HKQuantityType(.stepCount),
                                                         predicate: HKQuery.predicateForSamples(withStart: start, end: .now))
        let query = HKStatisticsCollectionQueryDescriptor(predicate: predicate, options: .cumulativeSum, anchorDate: start,
                                                          intervalComponents: DateComponents(day: 1))
        guard let collection = try? await query.result(for: store) else { return [] }
        var out: [(Date, Double)] = []
        collection.enumerateStatistics(from: start, to: .now) { stats, _ in
            out.append((stats.startDate, stats.sumQuantity()?.doubleValue(for: .count()) ?? 0))
        }
        return out
    }

    /// Hours asleep since 6 pm yesterday.
    private func sleepLastNight() async -> Double {
        let cal = Calendar.current
        let start = cal.date(byAdding: .hour, value: -6, to: cal.startOfDay(for: .now))!
        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start, end: .now))],
            sortDescriptors: [])
        let samples = (try? await query.result(for: store)) ?? []
        let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepCore.rawValue, HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                                HKCategoryValueSleepAnalysis.asleepREM.rawValue, HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue]
        return samples.filter { asleep.contains($0.value) }.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) } / 3600
    }

    // MARK: Setup suggestions

    struct ProfileSuggestion: Sendable {
        var heightCm: Double?
        var weightKg: Double?
        var birthDate: Date?
        var sex: BiologicalSex?
        var averageSteps: Double?
    }

    /// Reads what the user already has in Apple Health, to prefill setup.
    func profileSuggestion() async -> ProfileSuggestion {
        guard isAvailable else { return ProfileSuggestion() }
        var result = ProfileSuggestion()
        result.heightCm = await latest(.height, unit: .meterUnit(with: .centi))
        result.weightKg = await latest(.bodyMass, unit: .gramUnit(with: .kilo))
        if let components = try? store.dateOfBirthComponents(), let date = Calendar.current.date(from: components) {
            result.birthDate = date
        }
        switch (try? store.biologicalSex())?.biologicalSex {
        case .female: result.sex = .female
        case .male: result.sex = .male
        default: break
        }
        let steps = await dailySteps(days: 14).map(\.1).filter { $0 > 0 }
        if !steps.isEmpty { result.averageSteps = steps.reduce(0, +) / Double(steps.count) }
        return result
    }

    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id))],
                                            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        return (try? await query.result(for: store))?.first?.quantity.doubleValue(for: unit)
    }

    // MARK: Fitness and mindfulness

    @discardableResult
    func saveWorkout(type: HKWorkoutActivityType, start: Date, end: Date, kcal: Double) async -> Bool {
        guard isAvailable else { return false }
        let config = HKWorkoutConfiguration()
        config.activityType = type
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            if kcal > 0 {
                let energy = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                              quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: start, end: end)
                try await builder.addSamples([energy])
            }
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
            return true
        } catch {
            return false
        }
    }

    func saveMindful(start: Date, end: Date) async {
        guard isAvailable else { return }
        let sample = HKCategorySample(type: HKCategoryType(.mindfulSession), value: HKCategoryValue.notApplicable.rawValue,
                                      start: start, end: end)
        try? await store.save(sample)
    }

    func saveMood(valence: Double, labels: [HKStateOfMind.Label], date: Date) async {
        guard isAvailable else { return }
        let mood = HKStateOfMind(date: date, kind: .momentaryEmotion, valence: max(-1, min(1, valence)), labels: labels, associations: [])
        try? await store.save(mood)
    }

    private func sumToday(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double {
        let start = Calendar.current.startOfDay(for: .now)
        let predicate = HKSamplePredicate.quantitySample(type: HKQuantityType(id),
                                                         predicate: HKQuery.predicateForSamples(withStart: start, end: .now))
        let query = HKStatisticsQueryDescriptor(predicate: predicate, options: .cumulativeSum)
        return (try? await query.result(for: store))?.sumQuantity()?.doubleValue(for: unit) ?? 0
    }

    /// Body-weight samples (kg) since a date, oldest first.
    func weights(since date: Date) async -> [(Date, Double)] {
        guard isAvailable else { return [] }
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass),
                                         predicate: HKQuery.predicateForSamples(withStart: date, end: .now))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = (try? await query.result(for: store)) ?? []
        return samples
            .filter { $0.sourceRevision.source.bundleIdentifier != Bundle.main.bundleIdentifier }
            .map { ($0.startDate, $0.quantity.doubleValue(for: .gramUnit(with: .kilo))) }
    }

    // MARK: Writing

    func save(_ entry: FoodEntry) async {
        guard isAvailable else { return }
        let id = entry.id.uuidString
        let date = entry.date
        let n = entry.nutrients
        let metadata: [String: Any] = [HKMetadataKeyFoodType: entry.name, Self.entryKey: id]
        var samples: [HKQuantitySample] = []
        func add(_ type: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit) {
            guard value > 0 else { return }
            samples.append(HKQuantitySample(type: HKQuantityType(type), quantity: HKQuantity(unit: unit, doubleValue: value),
                                            start: date, end: date, metadata: metadata))
        }
        add(.dietaryEnergyConsumed, n.kcal, .kilocalorie())
        add(.dietaryProtein, n.protein, .gram())
        add(.dietaryCarbohydrates, n.carbs, .gram())
        add(.dietaryFatTotal, n.fat, .gram())
        add(.dietaryFiber, n.fiber, .gram())
        add(.dietarySugar, n.sugar, .gram())
        add(.dietarySodium, n.sodiumMg, .gramUnit(with: .milli))
        add(.dietaryCaffeine, n.caffeineMg, .gramUnit(with: .milli))
        add(.dietaryWater, entry.waterMl, .literUnit(with: .milli))
        guard !samples.isEmpty else { return }
        let food = HKCorrelation(type: HKCorrelationType(.food), start: date, end: date, objects: Set(samples), metadata: metadata)
        try? await store.save(food)
    }

    func saveWater(ml: Double, caffeineMg: Double, date: Date, id: UUID) async {
        guard isAvailable, ml > 0 else { return }
        let metadata: [String: Any] = [Self.entryKey: id.uuidString]
        var samples = [HKQuantitySample(type: HKQuantityType(.dietaryWater), quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: ml),
                                        start: date, end: date, metadata: metadata)]
        if caffeineMg > 0 {
            samples.append(HKQuantitySample(type: HKQuantityType(.dietaryCaffeine),
                                            quantity: HKQuantity(unit: .gramUnit(with: .milli), doubleValue: caffeineMg),
                                            start: date, end: date, metadata: metadata))
        }
        try? await store.save(samples)
    }

    func saveWeight(kg: Double, date: Date, id: UUID) async {
        guard isAvailable else { return }
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
                                      start: date, end: date, metadata: [Self.entryKey: id.uuidString])
        try? await store.save(sample)
    }

    /// Removes everything Dailyhale wrote for a log entry.
    func deleteSamples(for id: UUID) async {
        guard isAvailable else { return }
        let predicate = HKQuery.predicateForObjects(withMetadataKey: Self.entryKey, allowedValues: [id.uuidString])
        for type in writeTypes {
            _ = try? await store.deleteObjects(of: type, predicate: predicate)
        }
    }
}
