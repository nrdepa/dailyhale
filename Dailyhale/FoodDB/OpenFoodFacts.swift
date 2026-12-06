import Foundation

/// A packaged product from Open Food Facts (openfoodfacts.org, data under ODbL).
nonisolated struct PackagedProduct: Hashable, Sendable, Codable {
    var barcode: String
    var name: String
    var brand: String
    var per100: Nutrients
    var servingLabel: String?
    var servingGrams: Double?
    var imageURL: URL?
    /// True when the per-100 g kcal agrees with the macros.
    var passesAtwater: Bool { NutritionMath.passesAtwaterCheck(per100) }
}

/// Free barcode lookup. Products are cached on device after the first scan.
actor OpenFoodFacts {
    static let shared = OpenFoodFacts()

    enum LookupError: Error { case notFound, noNutrition, network }

    private let session: URLSession
    private var memoryCache: [String: PackagedProduct] = [:]

    init(session: URLSession = .shared) {
        self.session = session
    }

    func product(barcode raw: String) async throws -> PackagedProduct {
        let barcode = raw.filter(\.isNumber)
        guard !barcode.isEmpty else { throw LookupError.notFound }
        if let cached = memoryCache[barcode] ?? Self.diskCache(barcode) { return cached }

        var components = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json")!
        components.queryItems = [URLQueryItem(name: "fields",
                                              value: "product_name,brands,nutriments,serving_size,serving_quantity,image_front_small_url")]
        var request = URLRequest(url: components.url!, timeoutInterval: 12)
        request.setValue("Dailyhale/1.0 (iOS; free calorie tracker)", forHTTPHeaderField: "User-Agent")

        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw LookupError.network
        }
        let product = try Self.parse(data, barcode: barcode)
        memoryCache[barcode] = product
        Self.storeDisk(product)
        return product
    }

    /// Text search across Open Food Facts' worldwide catalog. Results without usable nutrition are skipped.
    func search(_ query: String, limit: Int = 20) async throws -> [PackagedProduct] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return [] }
        var components = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")!
        components.queryItems = [
            URLQueryItem(name: "search_terms", value: trimmed),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: String(limit)),
            URLQueryItem(name: "fields", value: "code,product_name,brands,nutriments,serving_size,serving_quantity,image_front_small_url"),
        ]
        var request = URLRequest(url: components.url!, timeoutInterval: 10)
        request.setValue("Dailyhale/1.0 (iOS; free calorie tracker)", forHTTPHeaderField: "User-Agent")
        let data: Data
        do { (data, _) = try await session.data(for: request) } catch { throw LookupError.network }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let products = json["products"] as? [[String: Any]] else { return [] }
        return products.compactMap { p in
            guard let code = p["code"] as? String, !code.isEmpty,
                  let product = try? Self.parseProduct(p, barcode: code),
                  !(p["product_name"] as? String ?? "").isEmpty else { return nil }
            return product
        }
    }

    /// Parses the OFF v2 product response. Exposed for unit tests.
    static func parse(_ data: Data, barcode: String) throws -> PackagedProduct {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["status"] as? Int) == 1 || json["status"] as? String == "success" || json["product"] != nil,
              let p = json["product"] as? [String: Any] else { throw LookupError.notFound }
        return try parseProduct(p, barcode: barcode)
    }

    static func parseProduct(_ p: [String: Any], barcode: String) throws -> PackagedProduct {
        let n = p["nutriments"] as? [String: Any] ?? [:]

        func value(_ key: String) -> Double? {
            if let d = n[key] as? Double { return d }
            if let i = n[key] as? Int { return Double(i) }
            if let s = n[key] as? String { return Double(s) }
            return nil
        }

        var kcal = value("energy-kcal_100g")
        if kcal == nil, let kj = value("energy-kj_100g") ?? value("energy_100g") { kcal = kj / 4.184 }
        let protein = value("proteins_100g")
        let carbs = value("carbohydrates_100g")
        let fat = value("fat_100g")
        guard kcal != nil || (protein != nil && carbs != nil && fat != nil) else { throw LookupError.noNutrition }

        var per100 = Nutrients(kcal: kcal ?? 0, protein: protein ?? 0, carbs: carbs ?? 0, fat: fat ?? 0,
                               fiber: value("fiber_100g") ?? 0, sugar: value("sugars_100g") ?? 0,
                               sodiumMg: (value("sodium_100g") ?? (value("salt_100g").map { $0 / 2.5 }) ?? 0) * 1000,
                               caffeineMg: (value("caffeine_100g") ?? 0) * 1000)
        if kcal == nil {
            per100.kcal = NutritionMath.atwaterKcal(protein: per100.protein, carbs: per100.carbs, fat: per100.fat, fiber: per100.fiber)
        }

        let servingGrams: Double? = {
            if let d = p["serving_quantity"] as? Double { return d }
            if let i = p["serving_quantity"] as? Int { return Double(i) }
            if let s = p["serving_quantity"] as? String { return Double(s) }
            return nil
        }()

        let name = (p["product_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let brand = ((p["brands"] as? String) ?? "").components(separatedBy: ",").first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return PackagedProduct(barcode: barcode,
                               name: (name?.isEmpty == false ? name! : "Product \(barcode)"),
                               brand: brand, per100: per100,
                               servingLabel: p["serving_size"] as? String,
                               servingGrams: servingGrams.flatMap { $0 > 0 ? $0 : nil },
                               imageURL: (p["image_front_small_url"] as? String).flatMap(URL.init(string:)))
    }

    // MARK: Disk cache

    private static var cacheDir: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "off", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func diskCache(_ barcode: String) -> PackagedProduct? {
        guard let data = try? Data(contentsOf: cacheDir.appending(path: "\(barcode).json")) else { return nil }
        return try? JSONDecoder().decode(PackagedProduct.self, from: data)
    }

    private static func storeDisk(_ product: PackagedProduct) {
        guard let data = try? JSONEncoder().encode(product) else { return }
        try? data.write(to: cacheDir.appending(path: "\(product.barcode).json"))
    }
}
