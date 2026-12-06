import Foundation
import SwiftData

// MARK: - Enums

nonisolated enum MealSlot: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, snack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .snack: "Snacks"
        }
    }

    var symbol: String {
        switch self {
        case .breakfast: "sunrise.fill"
        case .lunch: "sun.max.fill"
        case .dinner: "moon.stars.fill"
        case .snack: "carrot.fill"
        }
    }

    /// Best guess for the meal a user is logging right now.
    static func suggested(for date: Date = .now, calendar: Calendar = .current) -> MealSlot {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 4..<11: return .breakfast
        case 11..<15: return .lunch
        case 17..<22: return .dinner
        default: return .snack
        }
    }
}

nonisolated enum EntrySource: String, Codable, Sendable {
    case database, barcode, ai, photo, label, manual, quickAdd, pantry
}

nonisolated enum BiologicalSex: String, Codable, CaseIterable, Identifiable, Sendable {
    case female, male
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

nonisolated enum ActivityLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case sedentary, light, moderate, active, athlete

    var id: String { rawValue }

    var multiplier: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .active: 1.725
        case .athlete: 1.9
        }
    }

    var title: String {
        switch self {
        case .sedentary: "Mostly sitting"
        case .light: "Lightly active"
        case .moderate: "Moderately active"
        case .active: "Very active"
        case .athlete: "Athlete"
        }
    }

    var detail: String {
        switch self {
        case .sedentary: "Desk job, little exercise"
        case .light: "Walks, exercise 1–3 days a week"
        case .moderate: "Exercise 3–5 days a week"
        case .active: "Hard exercise 6–7 days a week"
        case .athlete: "Physical job or twice-daily training"
        }
    }
}

nonisolated enum GoalType: String, Codable, CaseIterable, Identifiable, Sendable {
    case lose, maintain, gain
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lose: "Lose weight"
        case .maintain: "Maintain"
        case .gain: "Build muscle"
        }
    }
    var symbol: String {
        switch self {
        case .lose: "arrow.down.right.circle.fill"
        case .maintain: "equal.circle.fill"
        case .gain: "arrow.up.right.circle.fill"
        }
    }
}

nonisolated enum MacroPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case balanced, highProtein, lowCarb, keto, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanced: "Balanced"
        case .highProtein: "High protein"
        case .lowCarb: "Low carb"
        case .keto: "Keto"
        case .custom: "Custom"
        }
    }

    /// Share of calories from (protein, carbs, fat).
    var split: (protein: Double, carbs: Double, fat: Double) {
        switch self {
        case .balanced: (0.25, 0.45, 0.30)
        case .highProtein: (0.35, 0.35, 0.30)
        case .lowCarb: (0.35, 0.20, 0.45)
        case .keto: (0.25, 0.05, 0.70)
        case .custom: (0.30, 0.40, 0.30)
        }
    }
}

nonisolated enum UnitSystem: String, Codable, CaseIterable, Identifiable, Sendable {
    case metric, imperial
    var id: String { rawValue }
    var title: String { self == .metric ? "Metric (kg, cm)" : "Imperial (lb, ft)" }
}

// MARK: - Ingredient (AI breakdown row, stored as JSON on the entry)

nonisolated struct Ingredient: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var grams: Double
    var nutrients: Nutrients
    /// "db:123" when matched to the bundled database, nil when it is a pure AI estimate.
    var foodRef: String?
    /// Name of the matched database food, shown under the ingredient.
    var matchName: String?
    /// Household amount, e.g. 2 x "large egg". Nil when only grams are known.
    var quantity: Double?
    var unit: String?
    var verified: Bool { foodRef != nil }

    /// "2 large eggs · 100 g", or "100 g".
    var amountText: String {
        guard let quantity, let unit, !unit.isEmpty, unit != "g" else { return "\(Int(grams.rounded())) g" }
        return "\(Measure.quantityText(quantity)) \(Measure.unitText(unit, quantity: quantity)) · \(Int(grams.rounded())) g"
    }
}

nonisolated struct Nutrients: Codable, Hashable, Sendable {
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var caffeineMg: Double = 0

    static let zero = Nutrients()

    static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        Nutrients(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs,
                  fat: a.fat + b.fat, fiber: a.fiber + b.fiber, sugar: a.sugar + b.sugar,
                  sodiumMg: a.sodiumMg + b.sodiumMg, caffeineMg: a.caffeineMg + b.caffeineMg)
    }

    func scaled(_ factor: Double) -> Nutrients {
        Nutrients(kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor, fat: fat * factor,
                  fiber: fiber * factor, sugar: sugar * factor, sodiumMg: sodiumMg * factor,
                  caffeineMg: caffeineMg * factor)
    }
}

// MARK: - SwiftData models

@Model
final class FoodEntry {
    var id: UUID = UUID()
    var date: Date = Date.now
    var mealRaw: String = MealSlot.snack.rawValue
    var name: String = ""
    var detail: String = ""
    var grams: Double = 0
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var caffeineMg: Double = 0
    /// Water contained in drinks, counted toward hydration.
    var waterMl: Double = 0
    var sourceRaw: String = EntrySource.manual.rawValue
    var isEstimate: Bool = false
    var foodRef: String?
    var ingredientsData: Data?
    @Attribute(.externalStorage) var photo: Data?

    init(date: Date = .now, meal: MealSlot, name: String, detail: String = "", grams: Double,
         nutrients: Nutrients, waterMl: Double = 0, source: EntrySource, isEstimate: Bool = false,
         foodRef: String? = nil, ingredients: [Ingredient] = [], photo: Data? = nil) {
        self.date = date
        self.mealRaw = meal.rawValue
        self.name = name
        self.detail = detail
        self.grams = grams
        self.waterMl = waterMl
        self.sourceRaw = source.rawValue
        self.isEstimate = isEstimate
        self.foodRef = foodRef
        self.photo = photo
        self.nutrients = nutrients
        self.ingredients = ingredients
    }

    var meal: MealSlot {
        get { MealSlot(rawValue: mealRaw) ?? .snack }
        set { mealRaw = newValue.rawValue }
    }

    var source: EntrySource { EntrySource(rawValue: sourceRaw) ?? .manual }

    var nutrients: Nutrients {
        get { Nutrients(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: fiber, sugar: sugar,
                        sodiumMg: sodiumMg, caffeineMg: caffeineMg) }
        set {
            kcal = newValue.kcal; protein = newValue.protein; carbs = newValue.carbs; fat = newValue.fat
            fiber = newValue.fiber; sugar = newValue.sugar; sodiumMg = newValue.sodiumMg
            caffeineMg = newValue.caffeineMg
        }
    }

    var ingredients: [Ingredient] {
        get { ingredientsData.flatMap { try? JSONDecoder().decode([Ingredient].self, from: $0) } ?? [] }
        set { ingredientsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }
}

@Model
final class WaterEntry {
    var id: UUID = UUID()
    var date: Date = Date.now
    /// Hydration credited toward the goal (volume x the drink's hydration factor).
    var ml: Double = 0
    var caffeineMg: Double = 0
    var label: String = "Water"
    /// What was actually poured, in ml. 0 for entries made before drink types existed.
    var volumeMl: Double = 0
    var drinkRaw: String = Drink.water.rawValue

    init(date: Date = .now, ml: Double, caffeineMg: Double = 0, label: String = "Water") {
        self.date = date
        self.ml = ml
        self.caffeineMg = caffeineMg
        self.label = label
        self.volumeMl = ml
    }

    init(date: Date = .now, drink: Drink, volumeMl: Double) {
        self.date = date
        self.drinkRaw = drink.rawValue
        self.label = drink.title
        self.volumeMl = volumeMl
        self.ml = (volumeMl * drink.hydration).rounded()
        self.caffeineMg = (volumeMl * drink.caffeinePerMl).rounded()
    }

    var drink: Drink { Drink(rawValue: drinkRaw) ?? .water }
    var pouredMl: Double { volumeMl > 0 ? volumeMl : ml }
}

/// Drinks with hydration factors (share of volume that counts as water), in the spirit of WaterMinder.
nonisolated enum Drink: String, Codable, CaseIterable, Identifiable, Sendable {
    case water, sparkling, coffee, tea, greenTea, milk, juice, coconutWater, sports, soda, smoothie, lassi

    var id: String { rawValue }

    var title: String {
        switch self {
        case .water: "Water"
        case .sparkling: "Sparkling"
        case .coffee: "Coffee"
        case .tea: "Tea"
        case .greenTea: "Green Tea"
        case .milk: "Milk"
        case .juice: "Juice"
        case .coconutWater: "Coconut Water"
        case .sports: "Sports Drink"
        case .soda: "Soda"
        case .smoothie: "Smoothie"
        case .lassi: "Lassi"
        }
    }

    var symbol: String {
        switch self {
        case .water: "drop.fill"
        case .sparkling: "bubbles.and.sparkles.fill"
        case .coffee: "cup.and.heat.waves.fill"
        case .tea, .greenTea: "mug.fill"
        case .milk: "waterbottle.fill"
        case .juice: "carrot.fill"
        case .coconutWater: "leaf.fill"
        case .sports: "bolt.fill"
        case .soda: "takeoutbag.and.cup.and.straw.fill"
        case .smoothie: "wineglass.fill"
        case .lassi: "cup.and.saucer.fill"
        }
    }

    var hydration: Double {
        switch self {
        case .water, .sparkling: 1.0
        case .coconutWater, .sports: 0.95
        case .tea, .greenTea: 0.9
        case .milk: 0.88
        case .juice: 0.85
        case .coffee: 0.8
        case .smoothie, .lassi: 0.75
        case .soda: 0.7
        }
    }

    var caffeinePerMl: Double {
        switch self {
        case .coffee: 0.4
        case .tea: 0.2
        case .greenTea: 0.12
        case .soda: 0.1
        default: 0
        }
    }

    /// Energy per 100 ml, so caloric drinks also count toward food.
    var kcalPer100ml: Double {
        switch self {
        case .milk: 61
        case .juice: 45
        case .coconutWater: 19
        case .sports: 26
        case .soda: 42
        case .smoothie: 60
        case .lassi: 75
        case .coffee, .tea: 1
        default: 0
        }
    }

    var macrosPer100ml: (protein: Double, carbs: Double, fat: Double) {
        switch self {
        case .milk: (3.2, 4.8, 3.3)
        case .juice: (0.7, 10.4, 0.2)
        case .coconutWater: (0.7, 3.7, 0.2)
        case .sports: (0, 6.4, 0)
        case .soda: (0, 10.6, 0)
        case .smoothie: (1.5, 12, 0.6)
        case .lassi: (3.0, 11, 2.5)
        default: (0, 0, 0)
        }
    }
}

@Model
final class WeightEntry {
    var id: UUID = UUID()
    var date: Date = Date.now
    var kg: Double = 0
    var fromHealth: Bool = false

    init(date: Date = .now, kg: Double, fromHealth: Bool = false) {
        self.date = date
        self.kg = kg
        self.fromHealth = fromHealth
    }
}

/// A food the user has logged before. Ranked for one-tap re-logging.
@Model
final class PantryItem {
    var key: String = ""
    var name: String = ""
    var detail: String = ""
    var defaultGrams: Double = 100
    /// Nutrients for `defaultGrams`.
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var caffeineMg: Double = 0
    var foodRef: String?
    var useCount: Int = 0
    var lastUsed: Date = Date.now
    /// Uses per hour of the day (24 buckets), for time-of-day ranking.
    var hourHistogram: [Int] = Array(repeating: 0, count: 24)

    init(key: String, name: String, detail: String, defaultGrams: Double, nutrients: Nutrients, foodRef: String?) {
        self.key = key
        self.name = name
        self.detail = detail
        self.defaultGrams = defaultGrams
        self.foodRef = foodRef
        self.nutrients = nutrients
    }

    var nutrients: Nutrients {
        get { Nutrients(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: fiber, sugar: sugar,
                        sodiumMg: sodiumMg, caffeineMg: caffeineMg) }
        set {
            kcal = newValue.kcal; protein = newValue.protein; carbs = newValue.carbs; fat = newValue.fat
            fiber = newValue.fiber; sugar = newValue.sugar; sodiumMg = newValue.sodiumMg
            caffeineMg = newValue.caffeineMg
        }
    }

    func recordUse(at date: Date = .now, calendar: Calendar = .current) {
        useCount += 1
        lastUsed = date
        var histogram = hourHistogram.count == 24 ? hourHistogram : Array(repeating: 0, count: 24)
        histogram[calendar.component(.hour, from: date)] += 1
        hourHistogram = histogram
    }

    /// Higher is better. Combines frequency, recency and how often this is eaten around this hour.
    func rankScore(now: Date = .now, calendar: Calendar = .current) -> Double {
        let days = max(0, now.timeIntervalSince(lastUsed) / 86_400)
        let recency = exp(-days / 14)
        let hour = calendar.component(.hour, from: now)
        let nearby = (-1...1).reduce(0) { sum, offset in
            let h = (hour + offset + 24) % 24
            return sum + (hourHistogram.indices.contains(h) ? hourHistogram[h] : 0)
        }
        let timeAffinity = useCount > 0 ? Double(nearby) / Double(useCount) : 0
        return log1p(Double(useCount)) * 0.5 + recency * 1.0 + timeAffinity * 1.5
    }
}

@Model
final class FastingSession {
    var id: UUID = UUID()
    var start: Date = Date.now
    var plannedHours: Double = 16
    var end: Date?

    init(start: Date = .now, plannedHours: Double) {
        self.start = start
        self.plannedHours = plannedHours
    }

    var plannedEnd: Date { start.addingTimeInterval(plannedHours * 3600) }
    var isActive: Bool { end == nil }

    func progress(at now: Date = .now) -> Double {
        let elapsed = (end ?? now).timeIntervalSince(start)
        return min(1, max(0, elapsed / (plannedHours * 3600)))
    }
}

/// Single-row profile and goal settings.
@Model
final class Profile {
    var onboarded: Bool = false
    var name: String = ""
    var sexRaw: String = BiologicalSex.female.rawValue
    var birthDate: Date = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    var heightCm: Double = 170
    var startWeightKg: Double = 75
    var goalWeightKg: Double = 70
    var activityRaw: String = ActivityLevel.light.rawValue
    var goalRaw: String = GoalType.lose.rawValue
    /// Percent of body weight per week (0.25 – 1.0).
    var pacePercent: Double = 0.5
    var macroRaw: String = MacroPreset.balanced.rawValue
    var customProteinShare: Double = 0.30
    var customCarbShare: Double = 0.40
    var customFatShare: Double = 0.30
    var waterGoalMl: Double = 2500
    var caffeineLimitMg: Double = 400
    var fastingHours: Double = 16
    var unitsRaw: String = UnitSystem.metric.rawValue
    var useAdaptiveTDEE: Bool = true
    var addExerciseCalories: Bool = false
    var syncHealth: Bool = false
    @Attribute(.externalStorage) var photo: Data?
    var waterRemindersOn: Bool = false
    var waterReminderHours: Double = 2
    var wakeHour: Int = 8
    var sleepHour: Int = 22
    var cupSizeMl: Double = 250
    /// Daily fasting schedule: the fast starts at this time (minutes after midnight) and lasts `fastingHours`.
    var fastingScheduleOn: Bool = false
    var fastingStartMinutes: Int = 20 * 60
    var mealRemindersOn: Bool = false
    var workoutRemindersOn: Bool = false
    var workoutReminderMinutes: Int = 18 * 60
    var weighInRemindersOn: Bool = false
    /// Last computed adaptive maintenance estimate (kcal/day), nil until there is enough data.
    var adaptiveTDEE: Double?
    var createdAt: Date = Date.now

    init() {}

    var sex: BiologicalSex {
        get { BiologicalSex(rawValue: sexRaw) ?? .female }
        set { sexRaw = newValue.rawValue }
    }
    var activity: ActivityLevel {
        get { ActivityLevel(rawValue: activityRaw) ?? .light }
        set { activityRaw = newValue.rawValue }
    }
    var goal: GoalType {
        get { GoalType(rawValue: goalRaw) ?? .lose }
        set { goalRaw = newValue.rawValue }
    }
    var macroPreset: MacroPreset {
        get { MacroPreset(rawValue: macroRaw) ?? .balanced }
        set { macroRaw = newValue.rawValue }
    }
    var units: UnitSystem {
        get { UnitSystem(rawValue: unitsRaw) ?? .metric }
        set {
            unitsRaw = newValue.rawValue
            SharedStore.defaults.set(newValue == .imperial, forKey: Volume.imperialKey)
        }
    }
    var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? ""
    }

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var age: Int {
        Calendar.current.dateComponents([.year], from: birthDate, to: .now).year ?? 30
    }

    var macroSplit: (protein: Double, carbs: Double, fat: Double) {
        macroPreset == .custom ? (customProteinShare, customCarbShare, customFatShare) : macroPreset.split
    }
}

// MARK: - Fitness and mindfulness

/// A completed workout.
@Model
final class WorkoutLog {
    var id: UUID = UUID()
    var date: Date = Date.now
    var title: String = ""
    var kindRaw: String = "strength"
    var minutes: Double = 0
    var kcal: Double = 0
    /// JSON of the exercises and sets completed.
    var detailData: Data?
    var savedToHealth: Bool = false

    init(date: Date, title: String, kindRaw: String, minutes: Double, kcal: Double, detailData: Data?) {
        self.date = date
        self.title = title
        self.kindRaw = kindRaw
        self.minutes = minutes
        self.kcal = kcal
        self.detailData = detailData
    }
}

/// The user's chosen training program plus their adjustments.
@Model
final class PlanState {
    var programID: String = ""
    var startDate: Date = Date.now
    /// Custom weekly template (7 days, Monday first) when the user edits the whole plan.
    var templateData: Data?
    /// Single-day changes keyed by "yyyy-MM-dd".
    var overridesData: Data?
    /// Equipment the user has (raw values). Empty means a full gym.
    var equipment: [String] = []
    var daysPerWeek: Int = 0

    init(programID: String) {
        self.programID = programID
    }
}

@Model
final class MindfulSession {
    var id: UUID = UUID()
    var date: Date = Date.now
    var minutes: Double = 0
    var kind: String = "breathe"

    init(date: Date = .now, minutes: Double, kind: String) {
        self.date = date
        self.minutes = minutes
        self.kind = kind
    }
}

@Model
final class MoodEntry {
    var id: UUID = UUID()
    var date: Date = Date.now
    /// -1 (very unpleasant) to 1 (very pleasant), matching Apple Health's State of Mind.
    var valence: Double = 0
    var labels: [String] = []

    init(date: Date = .now, valence: Double, labels: [String]) {
        self.date = date
        self.valence = valence
        self.labels = labels
    }
}

nonisolated enum DailyhaleSchema {
    static let models: [any PersistentModel.Type] = [
        FoodEntry.self, WaterEntry.self, WeightEntry.self, PantryItem.self, FastingSession.self, Profile.self,
        WorkoutLog.self, PlanState.self, MindfulSession.self, MoodEntry.self,
    ]
}

/// Formatting helpers for household measures.
/// Water and drink volumes. Stored in milliliters everywhere (Apple Health, math); shown in US fluid ounces
/// when the profile uses US units. Widgets and Siri read the same setting from the App Group.
nonisolated enum Volume {
    static let mlPerFlOz = 29.5735
    static let imperialKey = "imperialUnits"

    static var imperial: Bool {
        let defaults = SharedStore.defaults
        if defaults.object(forKey: imperialKey) != nil { return defaults.bool(forKey: imperialKey) }
        return Locale.current.measurementSystem == .us
    }

    static var unit: String { imperial ? "fl oz" : "ml" }

    /// The number alone, in the display unit ("64" or "1,900").
    static func number(_ ml: Double) -> String {
        imperial ? Int((ml / mlPerFlOz).rounded()).formatted() : Int(ml.rounded()).formatted()
    }

    /// The amount in the display unit, for charts.
    static func display(_ ml: Double) -> Double { imperial ? ml / mlPerFlOz : ml }

    /// "64 fl oz" or "1,900 ml".
    static func text(_ ml: Double) -> String { "\(number(ml)) \(unit)" }

    /// "48 of 80 fl oz".
    static func progress(_ ml: Double, of goal: Double) -> String { "\(number(ml)) of \(text(goal))" }

    /// Cup sizes offered in the picker, in ml.
    static var cupPresets: [Double] {
        imperial ? [8, 12, 16, 20, 24, 32].map { $0 * mlPerFlOz } : [150, 200, 250, 330, 500, 750]
    }

    /// Step and range for the daily goal stepper, in ml.
    static var goalStep: Double { imperial ? 8 * mlPerFlOz : 250 }
    static var goalRange: ClosedRange<Double> { imperial ? (32 * mlPerFlOz)...(200 * mlPerFlOz) : 1000...6000 }
}

nonisolated enum Measure {
    static func quantityText(_ q: Double) -> String {
        let whole = q.rounded(.down)
        let fraction = q - whole
        let glyph: String? = switch fraction {
        case 0.2..<0.3: "\u{00BC}"
        case 0.3..<0.4: "\u{2153}"
        case 0.45..<0.55: "\u{00BD}"
        case 0.6..<0.7: "\u{2154}"
        case 0.7..<0.8: "\u{00BE}"
        default: nil
        }
        if let glyph { return whole == 0 ? glyph : "\(Int(whole))\(glyph)" }
        return q.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// Simple English plural for the last word: egg -> eggs, slice -> slices, glass -> glasses.
    static func unitText(_ unit: String, quantity: Double) -> String {
        guard quantity > 1, !unit.isEmpty else { return unit }
        // Pluralize the head noun before a qualifier: "egg whole without shell" -> "eggs whole without shell".
        for marker in [" without ", " with ", " whole", " (", ","] {
            if let range = unit.range(of: marker) {
                let head = String(unit[..<range.lowerBound])
                return unitText(head, quantity: quantity) + unit[range.lowerBound...]
            }
        }
        var words = unit.split(separator: " ").map(String.init)
        guard let last = words.popLast() else { return unit }
        let invariant: Set<String> = ["g", "ml", "oz", "lb", "kg"]
        let plural: String
        if invariant.contains(last) { plural = last }
        else if last.hasSuffix("s") || last.hasSuffix("sh") || last.hasSuffix("ch") { plural = last + "es" }
        else if last.hasSuffix("y"), let before = last.dropLast().last, !"aeiou".contains(before) { plural = last.dropLast() + "ies" }
        else if last == "leaf" { plural = "leaves" }
        else { plural = last + "s" }
        return (words + [plural]).joined(separator: " ")
    }

    /// Strips a leading "1 " from USDA portion labels: "1 large" -> "large", "1 cup, chopped" -> "cup, chopped".
    static func cleanPortionLabel(_ label: String) -> String {
        var trimmed = label.trimmingCharacters(in: .whitespaces)
        for prefix in ["1 ", "1.0 "] where trimmed.hasPrefix(prefix) { trimmed = String(trimmed.dropFirst(prefix.count)) }
        for noise in [" whole without shell", " without shell", ", whole", " whole"] where trimmed.hasSuffix(noise) {
            trimmed = String(trimmed.dropLast(noise.count))
        }
        return trimmed
    }
}
