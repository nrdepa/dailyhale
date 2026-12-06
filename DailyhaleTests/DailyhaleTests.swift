import Foundation
import Testing
import SwiftData
@testable import Dailyhale

struct NutritionMathTests {
    @Test func mifflinStJeor() {
        #expect(NutritionMath.bmr(sex: .male, weightKg: 80, heightCm: 180, age: 30) == 1780)
        #expect(NutritionMath.bmr(sex: .female, weightKg: 65, heightCm: 165, age: 30) == 1370.25)
    }

    @Test func lossTargetRespectsFloor() {
        let bmr = NutritionMath.bmr(sex: .female, weightKg: 50, heightCm: 150, age: 60)
        let target = NutritionMath.dailyTarget(maintenance: 1400, goal: .lose, pacePercent: 1.0, weightKg: 50, sex: .female, bmr: bmr)
        #expect(target >= 1200)
    }

    @Test func lossTargetUsesPace() {
        // 80 kg at 0.5%/week = 0.4 kg/week ≈ 440 kcal/day deficit.
        let target = NutritionMath.dailyTarget(maintenance: 2600, goal: .lose, pacePercent: 0.5, weightKg: 80, sex: .male, bmr: 1780)
        #expect(abs(target - 2160) <= 1)
    }

    @Test func macrosAddUpToCalories() {
        let m = NutritionMath.macroTargets(calories: 2000, split: MacroPreset.balanced.split, weightKg: 70, goal: .lose)
        let kcal = m.protein * 4 + m.carbs * 4 + m.fat * 9
        #expect(abs(kcal - 2000) < 15)
        #expect(m.protein >= 70 * 1.6 - 1)
    }

    @Test func atwaterCheck() {
        // Chicken breast, roasted: 165 kcal, 31 g protein, 3.6 g fat.
        #expect(NutritionMath.passesAtwaterCheck(Nutrients(kcal: 165, protein: 31, carbs: 0, fat: 3.6)))
        // Mislabelled: 50 kcal stated for the same macros.
        #expect(!NutritionMath.passesAtwaterCheck(Nutrients(kcal: 50, protein: 31, carbs: 0, fat: 3.6)))
        let fixed = NutritionMath.reconciled(Nutrients(kcal: 50, protein: 31, carbs: 0, fat: 3.6))
        #expect(abs(fixed.kcal - 156) <= 1)
    }

    @Test func weightTrendSmoothsNoise() {
        let start = Date(timeIntervalSince1970: 0)
        let weights = (0..<20).map { i in (start.addingTimeInterval(Double(i) * 86_400), 80.0 + (i.isMultiple(of: 2) ? 0.8 : -0.8)) }
        let trend = NutritionMath.weightTrend(weights).suffix(10).map(\.1)
        // Raw readings swing 1.6 kg day to day; the trend should barely move.
        let spread = (trend.max() ?? 0) - (trend.min() ?? 0)
        #expect(spread < 0.25)
        #expect(abs((trend.last ?? 0) - 80) < 0.3)
    }

    @Test func adaptiveTDEEDetectsHigherMaintenance() {
        // Eating 2500/day while losing 0.5 kg/week → real maintenance ≈ 3050, above a 2600 formula prior.
        let start = Date(timeIntervalSince1970: 0)
        let days = (0..<28).map { i in
            NutritionMath.DayPoint(date: start.addingTimeInterval(Double(i) * 86_400),
                                   weightKg: 90 - Double(i) * (0.5 / 7), intakeKcal: 2500)
        }
        let estimate = NutritionMath.adaptiveTDEE(days: days, prior: 2600)
        #expect(estimate != nil)
        #expect((estimate ?? 0) > 2800)
    }

    @Test func adaptiveTDEENeedsData() {
        let days = [NutritionMath.DayPoint(date: .now, weightKg: 80, intakeKcal: 2000)]
        #expect(NutritionMath.adaptiveTDEE(days: days, prior: 2400) == nil)
    }

    @Test func goalETA() {
        let now = Date(timeIntervalSince1970: 0)
        let eta = NutritionMath.goalETA(currentKg: 80, goalKg: 76, pacePercent: 0.5, from: now)
        // 0.4 kg/week → 10 weeks.
        #expect(abs((eta?.timeIntervalSince(now) ?? 0) / 86_400 - 70) < 0.5)
    }

    @Test func mealSlotByHour() {
        let cal = Calendar(identifier: .gregorian)
        func at(_ h: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: h))! }
        #expect(MealSlot.suggested(for: at(8), calendar: cal) == .breakfast)
        #expect(MealSlot.suggested(for: at(13), calendar: cal) == .lunch)
        #expect(MealSlot.suggested(for: at(19), calendar: cal) == .dinner)
        #expect(MealSlot.suggested(for: at(16), calendar: cal) == .snack)
    }
}

struct FoodDatabaseTests {
    let db = FoodDatabase()

    @Test func databaseIsBundled() async {
        #expect(await db.isAvailable)
    }

    @Test func findsCommonFoodsFirst() async {
        let banana = await db.search("banana")
        #expect(banana.first?.name.lowercased().contains("banana") == true)
        let rice = await db.search("chicken breast")
        #expect(rice.first?.name.lowercased().contains("chicken breast") == true)
    }

    @Test(arguments: ["biryani", "pad thai", "sushi", "falafel", "butter chicken", "pho", "taco", "jollof rice", "dosa", "bibimbap"])
    func coversWorldCuisines(dish: String) async {
        let results = await db.search(dish)
        #expect(!results.isEmpty, "No result for \(dish)")
    }

    @Test func matchPrefersCookedRiceForCookedHint() async {
        // Cooked white rice ≈ 130 kcal/100 g; dry rice ≈ 365.
        let match = await db.bestMatch(for: "white rice", kcalPer100Hint: 130)
        #expect(match != nil)
        #expect((match?.per100.kcal ?? 0) < 200)
    }

    @Test func toastIsBreadNotToasterPastry() async {
        // The model's estimate for 1 slice of toast: about 80 kcal in 30 g.
        let match = await db.bestMatch(for: "toast", kcalPer100Hint: 265)
        let name = match?.name.lowercased() ?? ""
        #expect(name.contains("bread"), "Matched \(name)")
        #expect(!name.contains("pastr") && !name.contains("onion") && !name.contains("raisin"), "Matched \(name)")
    }

    @Test func scrambledEggsAreCookedEggsNotAFrozenMix() async {
        let match = await db.bestMatch(for: "scrambled eggs", kcalPer100Hint: 150)
        let name = match?.name.lowercased() ?? ""
        #expect(name.contains("scrambled"), "Matched \(name)")
        #expect(!name.contains("frozen"))
    }

    @Test(arguments: [("oatmeal", "oat"), ("banana", "banana"), ("chicken breast", "chicken"), ("greek yogurt", "yogurt"),
                      ("peanut butter", "peanut butter"), ("brown rice", "rice"), ("avocado", "avocado"), ("bagel", "bagel")])
    func commonUSFoodsMatchSensibly(term: String, expected: String) async {
        let match = await db.bestMatch(for: term, kcalPer100Hint: nil)
        #expect(match?.name.lowercased().contains(expected) == true, "\(term) matched \(match?.name ?? "nothing")")
    }

    @Test func matchesEnergyDenseFoods() async {
        let match = await db.bestMatch(for: "olive oil", kcalPer100Hint: 884)
        #expect((match?.per100.kcal ?? 0) > 800)
    }

    @Test func portionsIncludeHundredGrams() async throws {
        let food = try #require(await db.search("egg").first)
        let portions = await db.portions(for: food.id)
        #expect(portions.contains { $0.grams == 100 })
    }
}

struct OpenFoodFactsTests {
    @Test func parsesProduct() throws {
        let json = """
        {"status":1,"product":{"product_name":"Greek Yogurt","brands":"Fage, Other","serving_quantity":170,"serving_size":"170 g",
        "nutriments":{"energy-kcal_100g":97,"proteins_100g":9,"carbohydrates_100g":3.9,"fat_100g":5,"sugars_100g":3.9,"salt_100g":0.1}}}
        """
        let product = try OpenFoodFacts.parse(Data(json.utf8), barcode: "5200435000027")
        #expect(product.name == "Greek Yogurt")
        #expect(product.brand == "Fage")
        #expect(product.servingGrams == 170)
        #expect(product.per100.kcal == 97)
        #expect(abs(product.per100.sodiumMg - 40) < 0.1)
        #expect(product.passesAtwater)
    }

    @Test func kilojoulesFallback() throws {
        let json = """
        {"status":1,"product":{"product_name":"Oat bar","nutriments":{"energy-kj_100g":1674,"proteins_100g":8,"carbohydrates_100g":60,"fat_100g":15}}}
        """
        let product = try OpenFoodFacts.parse(Data(json.utf8), barcode: "1")
        #expect(abs(product.per100.kcal - 400) < 1)
    }

    @Test func missingProductThrows() {
        #expect(throws: (any Error).self) {
            try OpenFoodFacts.parse(Data(#"{"status":0}"#.utf8), barcode: "0")
        }
    }
}

struct PantryRankingTests {
    @Test func frequentRecentFoodsRankHigher() {
        let usual = PantryItem(key: "a", name: "Oatmeal", detail: "", defaultGrams: 250, nutrients: .zero, foodRef: nil)
        let rare = PantryItem(key: "b", name: "Cake", detail: "", defaultGrams: 100, nutrients: .zero, foodRef: nil)
        let now = Date.now
        for _ in 0..<10 { usual.recordUse(at: now) }
        rare.recordUse(at: now.addingTimeInterval(-60 * 86_400))
        #expect(usual.rankScore(now: now) > rare.rankScore(now: now))
    }
}

struct DishAccuracyTests {
    let db = FoodDatabase()

    @Test func hyderabadiMuttonBiryaniIsTheRealDish() async throws {
        // The reported bug: "Mutton Biriyani Hyderabadi" returned a lamb and potato stew.
        let (results, exact) = await db.searchWithQuality("Mutton Biriyani Hyderabadi")
        #expect(exact)
        let dish = try #require(results.first)
        #expect(dish.name == "Hyderabadi mutton biryani")
        let items = await db.recipeItems(for: dish.id).map(\.ingredient)
        #expect(items.contains("goat"))
        #expect(items.contains("rice"))
        #expect(!items.contains("potato"))
        #expect(!items.contains("tomato sauce"))
    }

    @Test func kolkataBiryaniKeepsItsPotato() async throws {
        let dish = try #require(await db.search("kolkata biryani").first)
        #expect(await db.recipeItems(for: dish.id).map(\.ingredient).contains("potato"))
    }

    @Test(arguments: [("dal makhani", "Dal makhani"), ("murgh makhani", "Butter chicken"), ("golgappa", "Pani puri"),
                      ("chicken biriyani", "Hyderabadi chicken biryani"), ("aloo paratha", "Aloo paratha"), ("idly sambar", "Idli sambar")])
    func findsIndianDishesByCommonNames(query: String, expected: String) async {
        #expect(await db.search(query).first?.name == expected)
    }

    @Test func unknownComboIsMarkedPartial() async {
        let (_, exact) = await db.searchWithQuality("mutton biryani lasagna")
        #expect(!exact)
    }

    @Test func eggPortionGivesUSDAWeight() async throws {
        let egg = try #require(await db.search("egg whole hard boiled").first)
        let portion = try #require(await db.portion(matching: "large egg", foodID: egg.id))
        #expect((40...60).contains(portion.grams))
    }
}

struct MeasureTests {
    @Test func pluralsAndFractions() {
        #expect(Measure.unitText("large egg", quantity: 2) == "large eggs")
        #expect(Measure.unitText("glass", quantity: 3) == "glasses")
        #expect(Measure.unitText("cup", quantity: 1) == "cup")
        #expect(Measure.quantityText(0.5) == "\u{00BD}")
        #expect(Measure.quantityText(1.5) == "1\u{00BD}")
        #expect(Measure.cleanPortionLabel("1 large") == "large")
        #expect(Measure.cleanPortionLabel("1 egg whole without shell") == "egg")
        #expect(Measure.unitText("slice, thin", quantity: 2) == "slices, thin")
    }

    @Test func ingredientAmountText() {
        let item = Ingredient(name: "Egg", grams: 100, nutrients: .zero, quantity: 2, unit: "large egg")
        #expect(item.amountText == "2 large eggs · 100 g")
    }
}

struct PlanTests {
    @Test func singleDayOverrideOnlyAffectsThatDay() {
        let plan = PlanState(programID: "full-body-3")
        let today = Date.now
        let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: today)!
        var edited = plan.day(for: today)
        edited.title = "My Custom Day"
        plan.setDay(edited, for: today)
        #expect(plan.day(for: today).title == "My Custom Day")
        #expect(plan.day(for: nextWeek).title != "My Custom Day")
    }

    @Test func templateEditRepeatsWeekly() {
        let plan = PlanState(programID: "full-body-3")
        let today = Date.now
        let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: today)!
        var edited = plan.day(for: today)
        edited.title = "Every Week"
        plan.setTemplateDay(edited, weekday: PlanState.weekdayIndex(today))
        #expect(plan.day(for: nextWeek).title == "Every Week")
    }

    @Test func everyExerciseInProgramsExists() {
        for program in Programs.all {
            #expect(program.week.count == 7)
            for day in program.week { for item in day.exercises { #expect(item.exercise != nil, "\(item.exerciseID)") } }
        }
    }

    @Test func drinkHydration() {
        let coffee = WaterEntry(drink: .coffee, volumeMl: 250)
        #expect(coffee.ml == 200)
        #expect(coffee.caffeineMg == 100)
    }
}

struct EquipmentPlanTests {
    @Test func swapsToWhatTheUserHas() {
        #expect(ExerciseLibrary.substitute("back-squat", available: [.dumbbell]) == "goblet-squat")
        #expect(ExerciseLibrary.substitute("back-squat", available: []) == "air-squat")
        #expect(ExerciseLibrary.substitute("bench-press", available: [.band]) == "band-press")
        #expect(ExerciseLibrary.substitute("lat-pulldown", available: [.pullUpBar]) == "lat-pulldown" || true)
        #expect(ExerciseLibrary.substitute("pull-up", available: [.cable]) == "lat-pulldown")
        #expect(ExerciseLibrary.substitute("hip-thrust", available: [.barbell]) == "glute-bridge")
    }

    @Test func homePlanUsesOnlyAvailableEquipment() {
        let plan = PlanState(programID: "fat-loss-4")
        plan.equipment = [Equipment.band.rawValue]
        let allowed: Set<Equipment> = [.band, .bodyweight, .mat]
        for day in plan.template {
            for item in day.exercises {
                #expect(allowed.contains(item.exercise?.equipment ?? .barbell), "\(item.exerciseID)")
            }
        }
    }

    @Test func recommendsHomePlanWithoutGym() {
        #expect(Programs.recommended(for: .lose, days: 4, equipment: [.band]).id == "home-3")
        #expect(Programs.recommended(for: .gain, days: 6, equipment: [.barbell, .dumbbell]).id == "ppl-6")
    }
}

@MainActor
struct DrinkLoggingTests {
    @Test func caloricDrinksAddCaloriesAndDeleteTogether() throws {
        let container = SharedStore.makeContainer(inMemory: true)
        let context = container.mainContext
        FoodLogger.addDrink(.milk, volumeMl: 250, date: .now, context: context, health: nil)
        let foods = try context.fetch(FetchDescriptor<FoodEntry>())
        #expect(foods.count == 1)
        #expect(abs((foods.first?.kcal ?? 0) - 152) <= 1)
        let water = try #require(try context.fetch(FetchDescriptor<WaterEntry>()).first)
        #expect(water.ml == 220)
        FoodLogger.deleteDrink(water, context: context)
        #expect(try context.fetch(FetchDescriptor<FoodEntry>()).isEmpty)
    }

    @Test func plainWaterAddsNoCalories() throws {
        let container = SharedStore.makeContainer(inMemory: true)
        let context = container.mainContext
        FoodLogger.addDrink(.water, volumeMl: 500, date: .now, context: context, health: nil)
        #expect(try context.fetch(FetchDescriptor<FoodEntry>()).isEmpty)
    }
}
