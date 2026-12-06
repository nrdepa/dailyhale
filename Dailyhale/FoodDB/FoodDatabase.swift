import Foundation
import SQLite3

nonisolated struct RecipeItem: Hashable, Sendable, Identifiable {
    var ingredient: String
    var usdaName: String
    var grams: Double
    var id: String { ingredient + usdaName }
}

nonisolated struct Portion: Hashable, Sendable, Identifiable {
    var label: String
    var grams: Double
    var id: String { "\(label)-\(grams)" }
}

/// One food from the bundled USDA-derived database. Nutrients are per 100 g.
nonisolated struct FoodRecord: Hashable, Sendable, Identifiable {
    var id: Int64
    var name: String
    var category: String
    var cuisine: String?
    var source: String
    var per100: Nutrients
    var satFat: Double?
    var cholesterolMg: Double?
    var potassiumMg: Double?
    var calciumMg: Double?
    var ironMg: Double?
    var vitaminCMg: Double?
    var popularity: Int

    var ref: String { "db:\(id)" }
    var isRecipe: Bool { source == "dailyhale_recipe" }

    var sourceLabel: String {
        switch source {
        case "usda_foundation": "USDA Foundation"
        case "usda_sr": "USDA SR Legacy"
        case "usda_fndds": "USDA FNDDS"
        case "dailyhale_recipe": "Dailyhale recipe, computed from USDA ingredients"
        default: source
        }
    }

    /// Short category for display (the part before any "·" original-name suffix).
    var displayCategory: String {
        let head = category.components(separatedBy: " · ").first ?? category
        return head.isEmpty ? (cuisine ?? "") : head
    }

    func nutrients(forGrams grams: Double) -> Nutrients { per100.scaled(grams / 100) }
}

/// Read-only access to `foods.sqlite`, the bundled nutrition database (USDA FoodData Central, public domain).
actor FoodDatabase {
    static let shared = FoodDatabase()

    private var db: OpaquePointer?

    init(url: URL? = Bundle.main.url(forResource: "foods", withExtension: "sqlite")) {
        guard let url else { return }
        var handle: OpaquePointer?
        if sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK {
            db = handle
        }
    }

    var isAvailable: Bool { db != nil }

    private static let columns = """
        f.id, f.name, f.category, f.cuisine, f.source, f.kcal, f.protein_g, f.carbs_g, f.fat_g, f.fiber_g, f.sugar_g,
        f.sodium_mg, f.caffeine_mg, f.sat_fat_g, f.cholesterol_mg, f.potassium_mg, f.calcium_mg, f.iron_mg,
        f.vit_c_mg, f.popularity
        """

    /// Full-text search ranked by relevance, popularity and name-prefix match.
    /// Every word must match (spelling variants count). If nothing matches, it retries without one word at a time
    /// and marks those results as partial, so a search never silently swaps in an unrelated dish.
    func search(_ query: String, limit: Int = 30) -> [FoodRecord] {
        searchWithQuality(query, limit: limit).results
    }

    func searchWithQuality(_ query: String, limit: Int = 30) -> (results: [FoodRecord], exact: Bool) {
        let tokens = Self.tokens(query)
        guard db != nil, !tokens.isEmpty else { return ([], true) }
        let exact = run(match: Self.matchExpression(tokens), query: query, limit: limit)
        if !exact.isEmpty || tokens.count == 1 { return (exact, true) }
        var seen = Set<Int64>()
        var partial: [FoodRecord] = []
        // Drop one word at a time, keeping later words (usually the dish) first.
        for drop in tokens.indices {
            var subset = tokens
            subset.remove(at: drop)
            for food in run(match: Self.matchExpression(subset), query: query, limit: limit) where seen.insert(food.id).inserted {
                partial.append(food)
            }
            if partial.count >= limit { break }
        }
        return (Array(partial.prefix(limit)), false)
    }

    /// Ingredients of a Dailyhale recipe dish (empty for single USDA foods).
    func recipeItems(for foodID: Int64) -> [RecipeItem] {
        guard let db else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT ingredient, usda_name, grams FROM recipe_items WHERE food_id = ? ORDER BY position", -1, &stmt, nil) == SQLITE_OK else { return [] }
        sqlite3_bind_int64(stmt, 1, foodID)
        var out: [RecipeItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(RecipeItem(ingredient: String(cString: sqlite3_column_text(stmt, 0)),
                                  usdaName: String(cString: sqlite3_column_text(stmt, 1)),
                                  grams: sqlite3_column_double(stmt, 2)))
        }
        return out
    }

    static func matchExpression(_ tokens: [String]) -> String {
        tokens.map { token in
            let variants = spellingVariants(token)
            let terms = variants.map { "\"\($0)\"*" }
            return terms.count == 1 ? terms[0] : "(" + terms.joined(separator: " OR ") + ")"
        }.joined(separator: " AND ")
    }

    /// Common alternate spellings and names, mostly for South Asian and global dishes.
    static func spellingVariants(_ token: String) -> [String] {
        for group in variantGroups where group.contains(token) { return group }
        return [token]
    }

    private static let variantGroups: [[String]] = [
        ["biryani", "biriyani", "biriani", "briyani", "biryanee"],
        ["mutton", "goat", "gosht"],
        ["dal", "daal", "dhal"],
        ["chole", "chhole", "chana", "channa", "chickpea", "chickpeas"],
        ["paneer", "panir"],
        ["roti", "chapati", "chapatti", "phulka"],
        ["dosa", "dosai", "dose"],
        ["idli", "idly"],
        ["sambar", "sambhar"],
        ["aloo", "alu", "potato", "potatoes"],
        ["gobi", "gobhi", "cauliflower"],
        ["palak", "spinach"],
        ["bhindi", "okra"],
        ["murgh", "murg", "chicken"],
        ["jhinga", "prawn", "prawns", "shrimp"],
        ["yogurt", "yoghurt", "curd", "dahi"],
        ["chai", "tea"],
        ["kheer", "payasam"],
        ["pulao", "pulav", "pilaf", "pilau"],
        ["keema", "kheema", "qeema"],
        ["tikka", "tika"],
        ["kofta", "kofte"],
        ["shawarma", "shwarma", "shawerma"],
        ["gyoza", "dumpling", "dumplings", "potsticker", "potstickers"],
        ["noodles", "noodle"],
    ]

    /// Dishes tagged with a cuisine, most popular first.
    func foods(cuisine: String, limit: Int = 200) -> [FoodRecord] {
        query("SELECT \(Self.columns) FROM foods f WHERE f.cuisine = ? ORDER BY f.source = 'dailyhale_recipe' DESC, f.popularity DESC LIMIT ?") { stmt in
            sqlite3_bind_text(stmt, 1, cuisine, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(stmt, 2, Int32(limit))
        }
    }

    func food(id: Int64) -> FoodRecord? {
        let rows = query("SELECT \(Self.columns) FROM foods f WHERE f.id = ?", bind: { stmt in
            sqlite3_bind_int64(stmt, 1, id)
        })
        return rows.first
    }

    func food(ref: String) -> FoodRecord? {
        guard ref.hasPrefix("db:"), let id = Int64(ref.dropFirst(3)) else { return nil }
        return food(id: id)
    }

    func portions(for foodID: Int64) -> [Portion] {
        guard let db else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT label, grams FROM portions WHERE food_id = ? ORDER BY grams", -1, &stmt, nil) == SQLITE_OK else { return [] }
        sqlite3_bind_int64(stmt, 1, foodID)
        var out: [Portion] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(Portion(label: String(cString: sqlite3_column_text(stmt, 0)), grams: sqlite3_column_double(stmt, 1)))
        }
        return out
    }

    /// Finds the USDA portion matching a household unit ("large egg", "cup", "slice"), for accurate gram weights.
    func portion(matching unit: String, foodID: Int64) -> Portion? {
        let wanted = Set(Self.tokens(unit).map { $0.hasSuffix("s") && $0.count > 3 ? String($0.dropLast()) : $0 })
        guard !wanted.isEmpty else { return nil }
        let portions = portions(for: foodID).filter { !$0.label.hasPrefix("100 g") }
        let scored = portions.map { portion -> (Portion, Int) in
            let label = Set(Self.tokens(Measure.cleanPortionLabel(portion.label)).map { $0.hasSuffix("s") && $0.count > 3 ? String($0.dropLast()) : $0 })
            return (portion, wanted.intersection(label).count)
        }
        guard let best = scored.max(by: { $0.1 < $1.1 }), best.1 > 0 else { return nil }
        // Per-unit weight: USDA labels are usually "1 x", but some are "2 slices" or "0.5 cup".
        let firstNumber = Double(best.0.label.split(separator: " ").first ?? "") ?? 1
        return Portion(label: best.0.label, grams: best.0.grams / max(firstNumber, 0.01))
    }

    /// Picks the database food that best matches an AI-proposed ingredient.
    /// `kcalPer100Hint` is the model's own estimate, used to prefer the right preparation (cooked vs. dry).
    /// Everyday defaults for bare, ambiguous words ("toast" means plain sliced bread, not onion bread or a pastry).
    /// Only used when the whole term is the key; "rye toast" or "brown rice" go through normal matching.
    private static let everydayDefaults: [String: String] = [
        "toast": "bread, wheat, toasted", "bread": "bread, whole-wheat", "rice": "white rice, cooked, no added fat",
        "white rice": "white rice, cooked, no added fat", "milk": "milk, reduced fat (2%)", "coffee": "coffee, brewed",
        "black coffee": "coffee, brewed", "pasta": "pasta, cooked",
    ]

    private func food(named name: String) -> FoodRecord? {
        query("SELECT \(Self.columns) FROM foods f WHERE lower(f.name) = ? LIMIT 1") { stmt in
            sqlite3_bind_text(stmt, 1, name, -1, SQLITE_TRANSIENT)
        }.first
    }

    func bestMatch(for term: String, kcalPer100Hint: Double?) -> FoodRecord? {
        let key = Self.tokens(term).map(Self.stem).joined(separator: " ")
        if let name = Self.everydayDefaults[key], let food = food(named: name) {
            let plausible = kcalPer100Hint.map { $0 <= 20 || food.per100.kcal <= 0 || abs(log(food.per100.kcal / $0)) <= log(2.8) } ?? true
            if plausible { return food }
        }
        let candidates = search(term, limit: 30)
        guard !candidates.isEmpty else { return nil }
        let termTokens = Set(Self.tokens(term).map(Self.stem))
        let scored = candidates.enumerated().map { index, food -> (FoodRecord, Double) in
            var score = Double(index) * 0.35 // relevance order from FTS
            let nameTokens = Set(Self.tokens(food.name).map(Self.stem))
            let overlap = Double(termTokens.intersection(nameTokens).count) / Double(max(termTokens.count, 1))
            score -= overlap * 2
            let lowerName = food.name.lowercased()
            if !termTokens.contains("raw"), lowerName.contains("raw") || lowerName.contains(", dry") || lowerName.contains("uncooked") {
                score += 0.8
            }
            if let hint = kcalPer100Hint, hint > 5, food.per100.kcal > 0 {
                score += abs(log(food.per100.kcal / hint)) * 1.6
            }
            if lowerName.contains("infant") || lowerName.contains("baby") { score += 5 }
            // Processed or packaged forms only when the user asked for them.
            for word in Self.processedWords where lowerName.contains(word) && !termTokens.contains(Self.stem(word)) {
                score += 0.9
            }
            return (food, score)
        }
        guard let best = scored.min(by: { $0.1 < $1.1 }) else { return nil }
        // Reject matches whose energy density is wildly off from the model's estimate.
        if let hint = kcalPer100Hint, hint > 20, best.0.per100.kcal > 0, abs(log(best.0.per100.kcal / hint)) > log(2.8) {
            return nil
        }
        return best.0
    }

    // MARK: - Internals

    private func run(match: String, query: String, limit: Int) -> [FoodRecord] {
        let lower = query.lowercased().trimmingCharacters(in: .whitespaces)
        let sql = """
            SELECT \(Self.columns) FROM foods_fts JOIN foods f ON f.id = foods_fts.rowid
            WHERE foods_fts MATCH ?
            ORDER BY bm25(foods_fts, 10.0, 7.0, 1.0, 2.0) - f.popularity / 40.0
                - (CASE WHEN lower(f.name) = ? THEN 6 WHEN lower(f.name) LIKE ? OR lower(f.name) LIKE ? THEN 4 ELSE 0 END)
            LIMIT ?
            """
        return self.query(sql) { stmt in
            sqlite3_bind_text(stmt, 1, match, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, lower, -1, SQLITE_TRANSIENT)
            // Whole-word prefix only, so "toast" boosts "Toast, ..." but not "Toaster pastries".
            sqlite3_bind_text(stmt, 3, lower + ",%", -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 4, lower + " %", -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(stmt, 5, Int32(limit))
        }
    }

    private func query(_ sql: String, bind: (OpaquePointer?) -> Void) -> [FoodRecord] {
        guard let db else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        bind(stmt)
        var out: [FoodRecord] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(Self.record(stmt))
        }
        return out
    }

    private static func record(_ s: OpaquePointer?) -> FoodRecord {
        func text(_ i: Int32) -> String? {
            sqlite3_column_type(s, i) == SQLITE_NULL ? nil : String(cString: sqlite3_column_text(s, i))
        }
        func num(_ i: Int32) -> Double? {
            sqlite3_column_type(s, i) == SQLITE_NULL ? nil : sqlite3_column_double(s, i)
        }
        let per100 = Nutrients(kcal: num(5) ?? 0, protein: num(6) ?? 0, carbs: num(7) ?? 0, fat: num(8) ?? 0,
                               fiber: num(9) ?? 0, sugar: num(10) ?? 0, sodiumMg: num(11) ?? 0, caffeineMg: num(12) ?? 0)
        return FoodRecord(id: sqlite3_column_int64(s, 0), name: text(1) ?? "", category: text(2) ?? "",
                          cuisine: text(3), source: text(4) ?? "", per100: per100, satFat: num(13),
                          cholesterolMg: num(14), potassiumMg: num(15), calciumMg: num(16), ironMg: num(17),
                          vitaminCMg: num(18), popularity: Int(sqlite3_column_int(s, 19)))
    }

    static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 1 || Int($0) != nil }
            .filter { !stopWords.contains($0) }
    }

    /// Light stemming for matching: "toasted" and "toast", "eggs" and "egg". Leaves "toaster" alone.
    static func stem(_ token: String) -> String {
        for suffix in ["ies", "ed", "es", "s"] where token.count > suffix.count + 2 && token.hasSuffix(suffix) {
            let base = String(token.dropLast(suffix.count))
            return suffix == "ies" ? base + "y" : base
        }
        return token
    }

    private static let processedWords = ["toaster", "pastr", "frozen", "mixture", "dry mix", "powder", "fast food", "dehydrated", "canned"]

    private static let stopWords: Set<String> = ["a", "an", "the", "of", "with", "and", "or", "in", "on", "some", "my", "for", "to"]
}

nonisolated(unsafe) private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
