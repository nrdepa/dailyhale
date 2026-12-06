import Foundation

/// Pure, testable nutrition and energy-balance math.
nonisolated enum NutritionMath {
    static let kcalPerKgFat = 7700.0

    /// Mifflin–St Jeor basal metabolic rate (kcal/day).
    static func bmr(sex: BiologicalSex, weightKg: Double, heightCm: Double, age: Int) -> Double {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        return sex == .male ? base + 5 : base - 161
    }

    static func tdee(bmr: Double, activity: ActivityLevel) -> Double {
        bmr * activity.multiplier
    }

    /// Floor below which we never set a daily target, regardless of goal.
    static func minimumCalories(sex: BiologicalSex, bmr: Double) -> Double {
        max(sex == .male ? 1500 : 1200, bmr * 1.0)
    }

    /// Daily calorie target for a goal and weekly pace (percent of body weight).
    static func dailyTarget(maintenance: Double, goal: GoalType, pacePercent: Double, weightKg: Double,
                            sex: BiologicalSex, bmr: Double) -> Double {
        let weeklyKg = weightKg * pacePercent / 100
        let dailyDelta = weeklyKg * kcalPerKgFat / 7
        switch goal {
        case .maintain:
            return maintenance.rounded()
        case .lose:
            return max(minimumCalories(sex: sex, bmr: bmr), maintenance - dailyDelta).rounded()
        case .gain:
            // Lean gains: cap the surplus at roughly half the loss rate.
            return (maintenance + min(dailyDelta, 500) * 0.5).rounded()
        }
    }

    struct MacroTargets: Equatable, Sendable {
        var protein: Double
        var carbs: Double
        var fat: Double
    }

    /// Grams of each macro for a calorie target. Protein is floored at 1.6 g/kg when losing or gaining.
    static func macroTargets(calories: Double, split: (protein: Double, carbs: Double, fat: Double),
                             weightKg: Double, goal: GoalType) -> MacroTargets {
        var protein = calories * split.protein / 4
        if goal != .maintain { protein = max(protein, weightKg * 1.6) }
        protein = min(protein, calories * 0.45 / 4)
        let fat = calories * split.fat / 9
        let carbs = max(0, (calories - protein * 4 - fat * 9) / 4)
        return MacroTargets(protein: protein.rounded(), carbs: carbs.rounded(), fat: fat.rounded())
    }

    /// Atwater energy from macros.
    static func atwaterKcal(protein: Double, carbs: Double, fat: Double, fiber: Double = 0, alcohol: Double = 0) -> Double {
        protein * 4 + max(0, carbs - fiber) * 4 + fiber * 2 + fat * 9 + alcohol * 7
    }

    /// True when stated calories roughly agree with macros (within `tolerance`, or tiny values).
    static func passesAtwaterCheck(_ n: Nutrients, tolerance: Double = 0.25) -> Bool {
        let computed = atwaterKcal(protein: n.protein, carbs: n.carbs, fat: n.fat, fiber: n.fiber)
        if max(n.kcal, computed) < 20 { return true }
        let lowFiber = atwaterKcal(protein: n.protein, carbs: n.carbs, fat: n.fat)
        let closest = abs(n.kcal - computed) < abs(n.kcal - lowFiber) ? computed : lowFiber
        return abs(n.kcal - closest) / max(n.kcal, closest) <= tolerance
    }

    /// Fill in or correct kcal from macros when they disagree badly.
    static func reconciled(_ n: Nutrients) -> Nutrients {
        guard !passesAtwaterCheck(n) else { return n }
        var fixed = n
        fixed.kcal = atwaterKcal(protein: n.protein, carbs: n.carbs, fat: n.fat, fiber: n.fiber).rounded()
        return fixed
    }

    // MARK: Weight trend and adaptive TDEE

    struct DayPoint: Sendable {
        var date: Date
        var weightKg: Double?
        var intakeKcal: Double?
    }

    /// Exponentially smoothed weight trend; returns one value per input point with a weight (in order).
    static func weightTrend(_ weights: [(Date, Double)], alpha: Double = 0.1) -> [(Date, Double)] {
        let sorted = weights.sorted { $0.0 < $1.0 }
        guard !sorted.isEmpty else { return [] }
        // Seed with the mean of the first few weigh-ins so one noisy first reading doesn't skew the trend.
        let seed = sorted.prefix(3)
        var trend = seed.reduce(0) { $0 + $1.1 } / Double(seed.count)
        return sorted.map { date, kg in
            trend += alpha * (kg - trend)
            return (date, trend)
        }
    }

    /// Estimates real maintenance calories from logged intake and the weight trend.
    /// Needs at least 10 days with intake and a weight span of 10+ days; otherwise nil.
    static func adaptiveTDEE(days: [DayPoint], prior: Double, calendar: Calendar = .current) -> Double? {
        let logged = days.filter { ($0.intakeKcal ?? 0) > 500 }
        let weighed = days.compactMap { d in d.weightKg.map { (d.date, $0) } }
        guard logged.count >= 10, weighed.count >= 4 else { return nil }
        let trend = weightTrend(weighed)
        guard let first = trend.first, let last = trend.last else { return nil }
        let spanDays = last.0.timeIntervalSince(first.0) / 86_400
        guard spanDays >= 10 else { return nil }
        let avgIntake = logged.compactMap(\.intakeKcal).reduce(0, +) / Double(logged.count)
        let kgPerDay = (last.1 - first.1) / spanDays
        let estimate = avgIntake - kgPerDay * kcalPerKgFat
        // Blend with the formula estimate based on how much data we have (more data → trust data).
        let confidence = min(1, Double(logged.count) / 28)
        let blended = prior * (1 - confidence) + estimate * confidence
        // Guard against wild values from noisy logs.
        return min(max(blended, prior * 0.7), prior * 1.3).rounded()
    }

    /// Projected date to reach the goal weight at the planned pace.
    static func goalETA(currentKg: Double, goalKg: Double, pacePercent: Double, from date: Date = .now) -> Date? {
        let weekly = currentKg * pacePercent / 100
        guard weekly > 0, abs(currentKg - goalKg) > 0.1 else { return nil }
        let weeks = abs(currentKg - goalKg) / weekly
        return date.addingTimeInterval(weeks * 7 * 86_400)
    }

    // MARK: Units

    static func kgToLb(_ kg: Double) -> Double { kg * 2.204_622_6 }
    static func lbToKg(_ lb: Double) -> Double { lb / 2.204_622_6 }
    static func cmToFeetInches(_ cm: Double) -> (feet: Int, inches: Int) {
        let total = Int((cm / 2.54).rounded())
        return (total / 12, total % 12)
    }
    static func feetInchesToCm(feet: Int, inches: Int) -> Double { Double(feet * 12 + inches) * 2.54 }
}

/// Computed daily plan derived from a profile and the latest weight.
nonisolated struct DailyPlan: Sendable, Equatable {
    var bmr: Double
    var maintenance: Double
    var calories: Double
    var macros: NutritionMath.MacroTargets
    var waterMl: Double
    var caffeineMg: Double
    var usingAdaptive: Bool

    static let fallback = DailyPlan(bmr: 1500, maintenance: 2000, calories: 2000,
                                    macros: .init(protein: 125, carbs: 225, fat: 67),
                                    waterMl: 2500, caffeineMg: 400, usingAdaptive: false)
}

extension Profile {
    func plan(currentWeightKg: Double?) -> DailyPlan {
        let weight = currentWeightKg ?? startWeightKg
        let bmr = NutritionMath.bmr(sex: sex, weightKg: weight, heightCm: heightCm, age: age)
        let formula = NutritionMath.tdee(bmr: bmr, activity: activity)
        let maintenance = (useAdaptiveTDEE ? adaptiveTDEE : nil) ?? formula
        let calories = NutritionMath.dailyTarget(maintenance: maintenance, goal: goal, pacePercent: pacePercent,
                                                 weightKg: weight, sex: sex, bmr: bmr)
        let macros = NutritionMath.macroTargets(calories: calories, split: macroSplit, weightKg: weight, goal: goal)
        return DailyPlan(bmr: bmr.rounded(), maintenance: maintenance.rounded(), calories: calories, macros: macros,
                         waterMl: waterGoalMl, caffeineMg: caffeineLimitMg,
                         usingAdaptive: useAdaptiveTDEE && adaptiveTDEE != nil)
    }
}
