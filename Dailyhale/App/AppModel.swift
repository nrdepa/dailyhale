import SwiftUI
import SwiftData
import WidgetKit
import Observation

enum AppTab: Hashable {
    case today, fitness, water, mind, trends, coach, search
}

enum ComposerMode: Hashable {
    case text, camera, barcode, voice, label
}

/// App-wide services and navigation state.
@Observable
final class AppModel {
    let ai = NutritionAI()
    let health = HealthService()

    var selectedTab: AppTab = .today
    var selectedDate: Date = .now
    var composer: ComposerRequest?
    var showProfile = false

    /// Launch greeting, shown once per cold launch.
    var showWelcome = true
    /// Global frame of the Today header avatar, where the welcome avatar lands.
    var avatarFrame: CGRect = .zero

    struct ComposerRequest: Identifiable {
        let id = UUID()
        var mode: ComposerMode
        var meal: MealSlot
        var prefill: String = ""
    }

    func openComposer(_ mode: ComposerMode = .text, meal: MealSlot? = nil, prefill: String = "") {
        composer = ComposerRequest(mode: mode, meal: meal ?? .suggested(), prefill: prefill)
    }

    /// The date new entries are logged on: the selected day, at the current time of day.
    var logDate: Date {
        let cal = Calendar.current
        if cal.isDateInToday(selectedDate) { return .now }
        let time = cal.dateComponents([.hour, .minute], from: .now)
        return cal.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: selectedDate) ?? selectedDate
    }
}

/// Saves log entries, keeps the pantry ranked, mirrors to Apple Health and refreshes widgets.
@MainActor
enum FoodLogger {
    static func save(_ draft: MealDraft, date: Date, context: ModelContext, health: HealthService?) {
        let entry = FoodEntry(date: date, meal: draft.meal, name: draft.title,
                              detail: draft.items.count > 1 ? "\(draft.items.count) items · \(Int(draft.grams)) g" : (draft.items.first?.amountText ?? "\(Int(draft.grams)) g"),
                              grams: draft.grams, nutrients: draft.total,
                              waterMl: draft.items.reduce(0) { $0 + drinkWater(name: $1.name, grams: $1.grams) },
                              source: draft.source, isEstimate: draft.verifiedShare < 0.6,
                              foodRef: draft.items.count == 1 ? draft.items[0].foodRef : nil,
                              ingredients: draft.items, photo: draft.photo)
        insert(entry, pantryKey: "meal:\(draft.title.lowercased())", context: context, health: health)
    }

    static func save(food: FoodRecord, grams: Double, portion: String, meal: MealSlot, date: Date,
                     context: ModelContext, health: HealthService?) {
        let entry = FoodEntry(date: date, meal: meal, name: food.name, detail: portion, grams: grams,
                              nutrients: food.nutrients(forGrams: grams), waterMl: drinkWater(name: food.name, grams: grams),
                              source: .database, foodRef: food.ref)
        insert(entry, pantryKey: food.ref, context: context, health: health)
    }

    static func save(product: PackagedProduct, grams: Double, meal: MealSlot, date: Date,
                     context: ModelContext, health: HealthService?, source: EntrySource = .barcode) {
        let detail = [product.brand, "\(Int(grams)) g"].filter { !$0.isEmpty }.joined(separator: " · ")
        let entry = FoodEntry(date: date, meal: meal, name: product.name, detail: detail, grams: grams,
                              nutrients: product.per100.scaled(grams / 100), waterMl: drinkWater(name: product.name, grams: grams),
                              source: source, isEstimate: !product.passesAtwater, foodRef: "off:\(product.barcode)")
        insert(entry, pantryKey: "off:\(product.barcode)", context: context, health: health)
    }

    static func save(pantry item: PantryItem, scale: Double = 1, meal: MealSlot, date: Date,
                     context: ModelContext, health: HealthService?) {
        let grams = item.defaultGrams * scale
        let entry = FoodEntry(date: date, meal: meal, name: item.name, detail: item.detail, grams: grams,
                              nutrients: item.nutrients.scaled(scale), waterMl: drinkWater(name: item.name, grams: grams),
                              source: .pantry, foodRef: item.foodRef)
        insert(entry, pantryKey: item.key, context: context, health: health)
    }

    static func quickAdd(name: String, nutrients: Nutrients, meal: MealSlot, date: Date,
                         context: ModelContext, health: HealthService?) {
        let entry = FoodEntry(date: date, meal: meal, name: name.isEmpty ? "Quick add" : name, detail: "Quick add",
                              grams: 0, nutrients: nutrients, source: .quickAdd)
        insert(entry, pantryKey: nil, context: context, health: health)
    }

    static func addWater(ml: Double, caffeineMg: Double = 0, label: String = "Water", date: Date,
                         context: ModelContext, health: HealthService?) {
        let water = WaterEntry(date: date, ml: ml, caffeineMg: caffeineMg, label: label)
        context.insert(water)
        try? context.save()
        Haptics.success()
        WidgetCenter.shared.reloadAllTimelines()
        if let health, SharedStore.defaults.bool(forKey: "syncHealth") {
            Task { await health.saveWater(ml: ml, caffeineMg: caffeineMg, date: date, id: water.id) }
        }
    }

    /// Logs a drink: hydration always, and calories too when the drink has any.
    static func addDrink(_ drink: Drink, volumeMl: Double, date: Date, context: ModelContext, health: HealthService?) {
        let water = WaterEntry(date: date, drink: drink, volumeMl: volumeMl)
        context.insert(water)
        let kcal = drink.kcalPer100ml * volumeMl / 100
        if kcal >= 5 {
            let m = drink.macrosPer100ml
            let factor = volumeMl / 100
            let food = FoodEntry(date: date, meal: .suggested(for: date), name: drink.title, detail: Volume.text(volumeMl), grams: volumeMl,
                                 nutrients: Nutrients(kcal: kcal.rounded(), protein: m.protein * factor, carbs: m.carbs * factor,
                                                      fat: m.fat * factor),
                                 waterMl: 0, source: .manual, foodRef: "drink:\(water.id.uuidString)")
            context.insert(food)
        }
        try? context.save()
        Haptics.success()
        WidgetCenter.shared.reloadAllTimelines()
        if let health, SharedStore.defaults.bool(forKey: "syncHealth") {
            Task { await health.saveWater(ml: water.ml, caffeineMg: water.caffeineMg, date: date, id: water.id) }
        }
    }

    /// Removes a drink and the calories it added.
    static func deleteDrink(_ water: WaterEntry, context: ModelContext) {
        let ref = "drink:\(water.id.uuidString)"
        let linked = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.foodRef == ref }))) ?? []
        linked.forEach(context.delete)
        context.delete(water)
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func logWeight(kg: Double, date: Date, context: ModelContext, health: HealthService?) {
        let weight = WeightEntry(date: date, kg: kg)
        context.insert(weight)
        try? context.save()
        Haptics.success()
        WidgetCenter.shared.reloadAllTimelines()
        if let health, SharedStore.defaults.bool(forKey: "syncHealth") {
            Task { await health.saveWeight(kg: kg, date: date, id: weight.id) }
        }
    }

    static func delete(_ entry: FoodEntry, context: ModelContext, health: HealthService?) {
        let id = entry.id
        context.delete(entry)
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
        if let health { Task { await health.deleteSamples(for: id) } }
    }

    static func update(_ entry: FoodEntry, context: ModelContext, health: HealthService?) {
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
        if let health, SharedStore.defaults.bool(forKey: "syncHealth") {
            Task {
                await health.deleteSamples(for: entry.id)
                await health.save(entry)
            }
        }
    }

    private static func insert(_ entry: FoodEntry, pantryKey: String?, context: ModelContext, health: HealthService?) {
        context.insert(entry)
        if let pantryKey { remember(entry, key: pantryKey, context: context) }
        try? context.save()
        Haptics.success()
        WidgetCenter.shared.reloadAllTimelines()
        if let health, SharedStore.defaults.bool(forKey: "syncHealth") {
            Task { await health.save(entry) }
        }
    }

    private static func remember(_ entry: FoodEntry, key: String, context: ModelContext) {
        let descriptor = FetchDescriptor<PantryItem>(predicate: #Predicate { $0.key == key })
        let item: PantryItem
        if let existing = try? context.fetch(descriptor).first {
            item = existing
            item.defaultGrams = entry.grams
            item.nutrients = entry.nutrients
            item.detail = entry.detail
        } else {
            item = PantryItem(key: key, name: entry.name, detail: entry.detail, defaultGrams: entry.grams,
                              nutrients: entry.nutrients, foodRef: entry.foodRef)
            context.insert(item)
        }
        item.recordUse(at: entry.date)
    }

    /// Approximate water contributed by drinks, so they count toward hydration.
    static func drinkWater(name: String, grams: Double) -> Double {
        let lower = name.lowercased()
        let drinks = ["water", "coffee", "tea", "latte", "cappuccino", "americano", "juice", "milk", "soda", "cola",
                      "smoothie", "lassi", "chai", "kombucha", "lemonade", "espresso", "sparkling", "broth"]
        guard drinks.contains(where: { lower.contains($0) }), !lower.contains("powder") else { return 0 }
        return (grams * 0.9).rounded()
    }
}
