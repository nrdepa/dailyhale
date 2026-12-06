import Foundation
import FoundationModels

// Typed outputs for Apple's on-device model (guided generation, no JSON parsing).

@Generable
nonisolated struct AIMeal {
    @Guide(description: "Short, natural name for the whole meal, e.g. 'Chicken biryani with raita'")
    var title: String

    @Guide(description: "Every distinct food or drink in the meal", .count(1...12))
    var items: [AIItem]
}

@Generable
nonisolated struct AIItem {
    @Guide(description: "Plain food name the way a nutrition database lists it, including how it was cooked, e.g. 'white rice, cooked', 'chicken thigh, roasted', 'chicken biryani', 'latte with whole milk'")
    var name: String

    @Guide(description: "How many of the unit, as the user would say it, e.g. 2 for 'two eggs', 1 for 'a cup of rice', 0.5 for 'half a plate'", .range(0.1...50))
    var quantity: Double

    @Guide(description: "Household unit for the quantity, singular, e.g. 'large egg', 'cup', 'slice', 'tablespoon', 'piece', 'plate', 'bowl', 'glass', 'roti'. Use 'g' only if the user gave grams.")
    var unit: String

    @Guide(description: "Edible weight in grams for the whole quantity (drinks in ml roughly equal grams). Use typical portion sizes when not stated.", .range(1...2500))
    var grams: Double

    @Guide(description: "Estimated kilocalories for this amount", .range(0...4000))
    var kcal: Double

    @Guide(description: "Protein in grams for this amount", .range(0...300))
    var protein: Double

    @Guide(description: "Carbohydrates in grams for this amount", .range(0...500))
    var carbs: Double

    @Guide(description: "Fat in grams for this amount", .range(0...300))
    var fat: Double
}

@Generable
nonisolated struct AILabel {
    @Guide(description: "Product name if visible, otherwise empty")
    var productName: String
    @Guide(description: "Serving size text exactly as printed, e.g. '1 cup (228g)'")
    var servingText: String
    @Guide(description: "Serving size in grams or ml", .range(0...2000))
    var servingGrams: Double
    @Guide(description: "Calories per serving", .range(0...3000))
    var kcal: Double
    @Guide(description: "Protein grams per serving", .range(0...200))
    var protein: Double
    @Guide(description: "Total carbohydrate grams per serving", .range(0...300))
    var carbs: Double
    @Guide(description: "Total fat grams per serving", .range(0...200))
    var fat: Double
    @Guide(description: "Dietary fiber grams per serving", .range(0...100))
    var fiber: Double
    @Guide(description: "Total sugars grams per serving", .range(0...200))
    var sugar: Double
    @Guide(description: "Sodium milligrams per serving", .range(0...10000))
    var sodiumMg: Double
}

@Generable
nonisolated struct AISuggestions {
    @Guide(description: "Meal ideas that fit the remaining budget", .count(3))
    var ideas: [AISuggestion]
}

@Generable
nonisolated struct AISuggestion {
    @Guide(description: "Name of the meal or snack")
    var name: String
    @Guide(description: "One short sentence on why it fits today")
    var why: String
    @Guide(description: "Approximate kilocalories", .range(50...1500))
    var kcal: Double
    @Guide(description: "Approximate protein grams", .range(0...120))
    var protein: Double
}

/// Lets the model look up real nutrition facts from the bundled USDA database while answering questions.
nonisolated struct FoodLookupTool: Tool {
    let name = "lookupFood"
    let description = "Look up accurate nutrition facts (per 100 g) and, for prepared dishes, the actual ingredients, from Dailyhale's USDA-based catalog."

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "The specific food or dish exactly as the user named it, e.g. 'hyderabadi mutton biryani' or 'greek yogurt'")
        var query: String
    }

    @concurrent
    func call(arguments: Arguments) async throws -> String {
        let database = FoodDatabase.shared
        let (foods, exact) = await database.searchWithQuality(arguments.query, limit: 3)
        guard !foods.isEmpty else {
            return "No entry for \(arguments.query) in the catalog. Estimate from the dish's traditional ingredients and say it is an estimate."
        }
        var lines: [String] = []
        if !exact {
            lines.append("No exact entry for \(arguments.query). These are only partial matches and may be a different dish. Do not describe \(arguments.query) using their ingredients.")
        }
        for food in foods {
            let n = food.per100
            var line = "\(food.name): per 100 g \(Int(n.kcal)) kcal, \(Int(n.protein.rounded())) g protein, \(Int(n.carbs.rounded())) g carbs, \(Int(n.fat.rounded())) g fat."
            if food.isRecipe {
                let items = await database.recipeItems(for: food.id)
                let total = items.reduce(0) { $0 + $1.grams }
                if !items.isEmpty {
                    line += " Typical serving \(Int(total)) g made with " + items.map { "\($0.ingredient) \(Int($0.grams)) g" }.joined(separator: ", ") + "."
                }
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}
