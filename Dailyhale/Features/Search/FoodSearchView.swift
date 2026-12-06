import SwiftUI

/// Search Dailyhale's catalog, world dishes and packaged foods worldwide, in plain Apple-style lists.
struct FoodSearchView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var results: [FoodRecord] = []
    @State private var exact = true
    @State private var packaged: [PackagedProduct] = []
    @State private var loadingPackaged = false
    @State private var path = NavigationPath()

    /// Uber Eats-style category row.
    private let cuisines: [(name: String, glyph: String)] = [
        ("Italian", "🍝"), ("Mexican", "🌮"), ("Chinese", "🥟"), ("Japanese", "🍣"), ("Indian", "🍛"), ("Thai", "🍜"),
        ("Korean", "🍲"), ("Middle Eastern", "🧆"), ("Indo-Chinese", "🥡"), ("Vietnamese", "🥢"), ("Indonesian", "🍚"),
        ("Filipino", "🍗"), ("Greek", "🥙"), ("African", "🫓"), ("Latin American", "🫔"), ("British", "🐟"),
    ]
    @AppStorage("recentSearches") private var recentsData = ""
    private var recents: [String] { recentsData.split(separator: "\n").map(String.init) }

    private func remember(_ term: String) {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 2 else { return }
        var list = recents.filter { $0.caseInsensitiveCompare(t) != .orderedSame }
        list.insert(t, at: 0)
        recentsData = list.prefix(8).joined(separator: "\n")
    }

    private let region = Locale.current.region?.identifier ?? "US"

    /// Popular foods for the user's region (from the device's region setting).
    private var popular: [String] { Self.popularByRegion[region] ?? Self.popularByRegion["US"]! }

    /// The user's local cuisine comes first in the browse row.
    private var orderedCuisines: [(name: String, glyph: String)] {
        guard let local = Self.localCuisine[region], let item = cuisines.first(where: { $0.name == local }) else { return cuisines }
        return [item] + cuisines.filter { $0.name != local }
    }

    private static let localCuisine: [String: String] = [
        "IN": "Indian", "PK": "Indian", "BD": "Indian", "LK": "Indian", "NP": "Indian", "CN": "Chinese", "TW": "Chinese", "HK": "Chinese",
        "JP": "Japanese", "KR": "Korean", "TH": "Thai", "VN": "Vietnamese", "ID": "Indonesian", "PH": "Filipino", "MX": "Mexican",
        "IT": "Italian", "GR": "Greek", "GB": "British", "AE": "Middle Eastern", "SA": "Middle Eastern", "EG": "Middle Eastern",
        "NG": "African", "KE": "African", "ZA": "African", "BR": "Latin American", "CO": "Latin American", "AR": "Latin American",
        "US": "Mexican", "CA": "Italian", "AU": "Italian",
    ]

    private static let popularByRegion: [String: [String]] = [
        "US": ["Egg", "Banana", "Oatmeal", "Chicken breast", "Greek yogurt", "Avocado", "Latte", "Peanut butter"],
        "IN": ["Chapati", "Dal tadka", "Idli sambar", "Masala dosa", "Hyderabadi chicken biryani", "Poha", "Masala chai", "Paneer butter masala"],
        "GB": ["Oatmeal", "Egg", "Banana", "Fish and chips", "Full English breakfast", "Chicken breast", "Tea", "Toast"],
        "CN": ["Rice", "Dumpling", "Congee", "Mapo tofu", "Egg", "Noodles", "Tofu", "Bok choy"],
        "JP": ["Rice", "Miso soup", "Sushi", "Ramen", "Gyudon", "Oyakodon", "Natto", "Green tea"],
        "KR": ["Kimchi", "Bibimbap", "Rice", "Kimchi jjigae", "Japchae", "Korean fried chicken", "Tofu", "Egg"],
        "MX": ["Tortilla", "Taco", "Frijoles", "Chilaquiles with egg", "Quesadilla", "Arroz con pollo", "Pozole", "Avocado"],
        "TH": ["Pad thai", "Tom yum soup with shrimp", "Thai green curry with chicken", "Khao man gai", "Som tam", "Rice", "Mango sticky rice", "Larb gai"],
        "AE": ["Hummus", "Chicken shawarma plate", "Falafel", "Chicken kabsa", "Fattoush", "Pita", "Dates", "Yogurt"],
        "IT": ["Pasta", "Pizza", "Spaghetti", "Espresso", "Mozzarella", "Lasagna", "Bruschetta", "Minestrone"],
        "NG": ["Jollof rice", "Fufu", "Egusi soup", "Suya", "Plantain", "Rice", "Beans", "Egg"],
        "BR": ["Feijoada", "Rice", "Beans", "Cheese bread", "Banana", "Egg", "Coffee", "Chicken breast"],
    ]

    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !isSearching {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 16) {
                                ForEach(orderedCuisines, id: \.name) { cuisine in
                                    NavigationLink(value: CuisineRoute(name: cuisine.name)) {
                                        VStack(spacing: 6) {
                                            Text(cuisine.glyph)
                                                .font(.system(size: 30))
                                                .frame(width: 64, height: 64)
                                                .background(Color(.tertiarySystemFill), in: .circle)
                                            Text(cuisine.name)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 72)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                    if !recents.isEmpty {
                        Section {
                            ForEach(recents, id: \.self) { term in
                                Button { query = term } label: {
                                    Label { Text(term).foregroundStyle(.primary) } icon: { Image(systemName: "clock.arrow.circlepath").foregroundStyle(.secondary) }
                                }
                                .tint(.primary)
                            }
                        } header: {
                            HStack {
                                Text("Recent")
                                Spacer()
                                Button("Clear") { recentsData = "" }.font(.subheadline).textCase(nil)
                            }
                        }
                    }
                    Section(Locale.current.localizedString(forRegionCode: region).map { "Popular in \($0)" } ?? "Popular") {
                        ForEach(popular, id: \.self) { item in
                            Button { query = item } label: {
                                Label { Text(item).foregroundStyle(.primary) } icon: { Image(systemName: "magnifyingglass").foregroundStyle(.secondary) }
                            }
                            .tint(.primary)
                        }
                    }
                } else {
                    if results.isEmpty && packaged.isEmpty && !loadingPackaged {
                        ContentUnavailableView.search(text: query)
                        if app.ai.isReady {
                            Button("Estimate with Apple Intelligence") { app.openComposer(prefill: query) }
                        }
                    }
                    if !results.isEmpty {
                        Section(exact ? "Foods" : "Closest Matches") {
                            ForEach(results) { food in
                                NavigationLink(value: food) { FoodResultRow(food: food) }
                            }
                        }
                    }
                    if loadingPackaged || !packaged.isEmpty {
                        Section("Packaged Foods") {
                            if loadingPackaged && packaged.isEmpty {
                                ProgressView().frame(maxWidth: .infinity)
                            }
                            ForEach(packaged, id: \.barcode) { product in
                                NavigationLink(value: product) { PackagedRow(product: product) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Search")
            .profileToolbar()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Foods, dishes, brands")
            .onSubmit(of: .search) { remember(query) }
            .task(id: query) { await runSearch() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { app.openComposer(.barcode) } label: { Image(systemName: "barcode.viewfinder") }
                        .accessibilityLabel("Scan Barcode")
                }
            }
            .navigationDestination(for: FoodRecord.self) { food in
                FoodDetailView(food: food, meal: .suggested(), onAdded: { path = NavigationPath() })
                    .onAppear { remember(query) }
            }
            .navigationDestination(for: PackagedProduct.self) { product in
                ProductDetailView(product: product, meal: .suggested(), onAdded: { path = NavigationPath() })
            }
            .navigationDestination(for: CuisineRoute.self) { CuisineList(route: $0) }
        }
    }

    private func runSearch() async {
        let q = query
        let found = await FoodDatabase.shared.searchWithQuality(q, limit: 50)
        results = found.results
        exact = found.exact
        packaged = []
        guard q.trimmingCharacters(in: .whitespaces).count >= 3 else { return }
        // Debounce: task(id:) cancels this if the user keeps typing.
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        loadingPackaged = true
        defer { loadingPackaged = false }
        if let products = try? await OpenFoodFacts.shared.search(q), !Task.isCancelled {
            packaged = products
        }
    }
}

struct CuisineRoute: Hashable {
    var name: String
}

private struct PackagedRow: View {
    var product: PackagedProduct

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).lineLimit(2)
                if !product.brand.isEmpty { Text(product.brand).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Text("\(product.per100.kcal.kcalText) kcal").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

private struct CuisineList: View {
    let route: CuisineRoute
    @State private var foods: [FoodRecord] = []

    var body: some View {
        List(foods) { food in
            NavigationLink(value: food) { FoodResultRow(food: food) }
        }
        .navigationTitle(route.name)
        .task { foods = await FoodDatabase.shared.foods(cuisine: route.name) }
    }
}
