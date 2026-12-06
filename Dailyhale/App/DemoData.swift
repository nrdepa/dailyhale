#if DEBUG
import Foundation
import SwiftData

/// Fictional sample data for App Store screenshots. Debug builds only, and only when the app is
/// launched with `-demo` (for example `xcrun simctl launch <device> app.dailyhale.ios -demo`).
/// Apple requires screenshots to use fictional data, never a real person's.
enum DemoData {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func seedIfRequested(_ context: ModelContext) {
        guard isOn else { return }
        if let existing = try? context.fetch(FetchDescriptor<Profile>()), existing.contains(where: \.onboarded) { return }
        seed(context)
    }

    private static func at(_ daysAgo: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: .now))!
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    private static func n(_ kcal: Double, _ p: Double, _ c: Double, _ f: Double, fiber: Double = 0) -> Nutrients {
        Nutrients(kcal: kcal, protein: p, carbs: c, fat: f, fiber: fiber)
    }

    private static func seed(_ context: ModelContext) {
        let profile = context.profile()
        profile.name = "Maya"
        profile.sex = .female
        profile.birthDate = Calendar.current.date(byAdding: .year, value: -29, to: .now)!
        profile.heightCm = 166
        profile.startWeightKg = 72
        profile.goalWeightKg = 64
        profile.activity = .light
        profile.goal = .lose
        profile.pacePercent = 0.5
        profile.macroPreset = .highProtein
        profile.units = .imperial
        profile.waterGoalMl = 80 * Volume.mlPerFlOz
        profile.cupSizeMl = 16 * Volume.mlPerFlOz
        profile.onboarded = true

        let plan = PlanState(programID: "fat-loss-4")
        plan.daysPerWeek = 4
        plan.startDate = at(21, 7)
        context.insert(plan)

        // Today: breakfast, lunch and a snack, dinner still open.
        let today: [(MealSlot, String, String, Double, Nutrients, Int)] = [
            (.breakfast, "Scrambled eggs", "2 large eggs", 120, n(182, 12, 2, 14), 8),
            (.breakfast, "Whole wheat toast", "1 slice", 32, n(80, 4, 14, 1, fiber: 2), 8),
            (.breakfast, "Oat milk latte", "1 grande", 473, n(190, 4, 27, 7), 8),
            (.lunch, "Chicken burrito bowl", "1 bowl", 400, n(560, 42, 58, 17, fiber: 11), 13),
            (.lunch, "Guacamole", "2 oz", 57, n(90, 1, 5, 8, fiber: 4), 13),
            (.snack, "Greek yogurt with berries", "1 cup", 200, n(160, 17, 18, 2, fiber: 2), 16),
        ]
        for (meal, name, detail, grams, nutrients, hour) in today {
            context.insert(FoodEntry(date: at(0, hour, 10), meal: meal, name: name, detail: detail, grams: grams,
                                     nutrients: nutrients, source: .database))
        }

        // Two weeks of earlier days, so Trends and the adaptive target have data.
        let usual: [(MealSlot, String, Nutrients)] = [
            (.breakfast, "Overnight oats", n(380, 18, 52, 10, fiber: 7)),
            (.lunch, "Turkey and avocado sandwich", n(510, 34, 44, 21, fiber: 8)),
            (.dinner, "Salmon, brown rice and broccoli", n(590, 40, 52, 22, fiber: 7)),
            (.snack, "Apple and peanut butter", n(250, 7, 28, 14, fiber: 5)),
        ]
        for day in 1...14 {
            let wobble = Double((day * 37) % 9) - 4
            for (i, item) in usual.enumerated() {
                var nutrients = item.2
                nutrients.kcal += wobble * 12
                context.insert(FoodEntry(date: at(day, [8, 13, 19, 16][i]), meal: item.0, name: item.1, grams: 250,
                                         nutrients: nutrients, source: .database))
            }
        }

        // Recent foods for the Log sheet.
        let recents: [(String, String, Double, Nutrients, Int)] = [
            ("Scrambled eggs", "2 large eggs", 120, n(182, 12, 2, 14), 9),
            ("Oat milk latte", "1 grande", 473, n(190, 4, 27, 7), 8),
            ("Overnight oats", "1 jar", 250, n(380, 18, 52, 10, fiber: 7), 7),
            ("Greek yogurt with berries", "1 cup", 200, n(160, 17, 18, 2, fiber: 2), 6),
            ("Chicken burrito bowl", "1 bowl", 400, n(560, 42, 58, 17, fiber: 11), 5),
        ]
        for (name, detail, grams, nutrients, uses) in recents {
            let item = PantryItem(key: name.lowercased(), name: name, detail: detail, defaultGrams: grams, nutrients: nutrients, foodRef: nil)
            for u in 0..<uses { item.recordUse(at: at(u, 8)) }
            context.insert(item)
        }

        // Water today, and a full week behind it.
        for (hour, drink, oz) in [(7, Drink.water, 16.0), (9, .coffee, 12), (11, .water, 16), (14, .water, 16), (16, .tea, 8)] {
            let ml = oz * Volume.mlPerFlOz
            context.insert(WaterEntry(date: at(0, hour), drink: drink, volumeMl: ml))
        }
        for day in 1...6 {
            for hour in [8, 11, 14, 17, 20] {
                context.insert(WaterEntry(date: at(day, hour), drink: .water, volumeMl: (day % 3 == 0 ? 12 : 16) * Volume.mlPerFlOz))
            }
        }

        // Six weeks of weigh-ins trending from 72 kg toward the goal.
        for day in stride(from: 42, through: 0, by: -2) {
            let trend = 72 - Double(42 - day) * 0.085
            let noise = [0.3, -0.2, 0.1, -0.35, 0.25, 0.0, -0.1][day % 7]
            context.insert(WeightEntry(date: at(day, 7), kg: (trend + noise).rounded(toPlaces: 1)))
        }

        // Workouts this week.
        for (day, title, kind, minutes, kcal) in [(1, "Upper Body Strength", "strength", 50.0, 310.0),
                                                  (3, "Intervals", "hiit", 30, 330),
                                                  (4, "Lower Body Strength", "strength", 50, 340),
                                                  (6, "Yoga Flow", "yoga", 20, 90)] {
            context.insert(WorkoutLog(date: at(day, 18), title: title, kindRaw: kind, minutes: minutes, kcal: kcal, detailData: nil))
        }

        // Mindful minutes and mood check-ins.
        for (day, minutes) in [(0, 5.0), (1, 3), (2, 10), (4, 5), (5, 3)] {
            context.insert(MindfulSession(date: at(day, 21), minutes: minutes, kind: "breathe"))
        }
        for (day, valence, labels) in [(0, 0.7, ["Calm", "Grateful"]), (1, 0.5, ["Content"]), (2, 0.2, ["Stressed"]),
                                       (3, 0.6, ["Happy"]), (5, 0.8, ["Excited", "Confident"])] {
            context.insert(MoodEntry(date: at(day, 20), valence: valence, labels: labels))
        }

        try? context.save()
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let m = pow(10, Double(places))
        return (self * m).rounded() / m
    }
}
#endif
