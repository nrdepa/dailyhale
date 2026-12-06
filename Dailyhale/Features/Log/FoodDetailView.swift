import SwiftUI
import SwiftData

/// A database food: pick a portion, see full nutrition facts, add it.
struct FoodDetailView: View {
    let food: FoodRecord
    @State var meal: MealSlot
    var onAdded: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var portions: [Portion] = []
    @State private var portion: Portion?
    @State private var quantity: Double = 1
    @State private var customGrams: Double = 100
    @State private var recipe: [RecipeItem] = []

    private var grams: Double { (portion?.grams ?? customGrams) * quantity }
    private var nutrients: Nutrients { food.nutrients(forGrams: grams) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(food.name).font(.title2.weight(.bold))
                    HStack(spacing: 8) {
                        EstimateBadge(verified: true)
                        if let cuisine = food.cuisine {
                            Text(cuisine).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        Text(food.displayCategory).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(nutrients.kcal.kcalText).font(Theme.number(44, weight: .heavy))
                            .contentTransition(.numericText(value: nutrients.kcal))
                        Text("kcal").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                    }
                    MacroChips(nutrients: nutrients)
                }
                .padding(.vertical, 6)
                .animation(.snappy, value: grams)
            }

            Section("Amount") {
                Picker("Portion", selection: $portion) {
                    ForEach(portions) { Text("\(Measure.cleanPortionLabel($0.label)) (\(Int($0.grams)) g)").tag(Optional($0)) }
                    Text("Custom grams").tag(Optional<Portion>.none)
                }
                if portion == nil {
                    HStack {
                        Text("Grams")
                        Spacer()
                        TextField("100", value: $customGrams, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                }
                QuantityControl(quantity: $quantity,
                                unit: portion.map { Measure.cleanPortionLabel($0.label) } ?? "\(Int(customGrams)) g portion",
                                gramsText: "\(Int(grams)) g")
                    .padding(.vertical, 6)
                Picker("Meal", selection: $meal) {
                    ForEach(MealSlot.allCases) { Text($0.title).tag($0) }
                }
            }

            if !recipe.isEmpty {
                let total = recipe.reduce(0) { $0 + $1.grams }
                Section {
                    ForEach(recipe) { item in
                        HStack {
                            Text(item.ingredient.capitalizedFirst)
                            Spacer()
                            Text("\(Int((item.grams * grams / max(total, 1)).rounded())) g")
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Made with")
                }
            }

            NutritionFactsSection(per100: food.per100, grams: grams, food: food)

            Section {
                Text(food.sourceLabel)
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Add Food")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                let label = portion.map { "\(Measure.quantityText(quantity)) \(Measure.unitText(Measure.cleanPortionLabel($0.label), quantity: quantity)) · \(Int(grams)) g" } ?? "\(Int(grams)) g"
                FoodLogger.save(food: food, grams: grams, portion: label, meal: meal, date: app.logDate,
                                context: context, health: app.health)
                onAdded()
            } label: {
                Text("Add to \(meal.title)").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .padding(.horizontal).padding(.bottom, 8)
        }
        .task {
            recipe = await FoodDatabase.shared.recipeItems(for: food.id)
            let found = await FoodDatabase.shared.portions(for: food.id)
            portions = found
            portion = found.first { $0.grams != 100 } ?? found.first
        }
    }
}

struct NutritionFactsSection: View {
    var per100: Nutrients
    var grams: Double
    var food: FoodRecord?

    var body: some View {
        let n = per100.scaled(grams / 100)
        let f = grams / 100
        Section("Nutrition facts · \(Int(grams)) g") {
            NutrientRow(title: "Calories", value: n.kcal, unit: "kcal", bold: true)
            NutrientRow(title: "Protein", value: n.protein, unit: "g", bold: true)
            NutrientRow(title: "Carbohydrates", value: n.carbs, unit: "g", bold: true)
            NutrientRow(title: "Fiber", value: n.fiber, unit: "g", indent: true)
            NutrientRow(title: "Sugars", value: n.sugar, unit: "g", indent: true)
            NutrientRow(title: "Fat", value: n.fat, unit: "g", bold: true)
            if let sat = food?.satFat { NutrientRow(title: "Saturated", value: sat * f, unit: "g", indent: true) }
            if let chol = food?.cholesterolMg { NutrientRow(title: "Cholesterol", value: chol * f, unit: "mg") }
            NutrientRow(title: "Sodium", value: n.sodiumMg, unit: "mg")
            if let k = food?.potassiumMg { NutrientRow(title: "Potassium", value: k * f, unit: "mg") }
            if let ca = food?.calciumMg { NutrientRow(title: "Calcium", value: ca * f, unit: "mg") }
            if let fe = food?.ironMg { NutrientRow(title: "Iron", value: fe * f, unit: "mg") }
            if let c = food?.vitaminCMg { NutrientRow(title: "Vitamin C", value: c * f, unit: "mg") }
            if n.caffeineMg > 0 { NutrientRow(title: "Caffeine", value: n.caffeineMg, unit: "mg") }
        }
    }
}

/// Donut of calories from protein, carbs and fat.
struct MacroRing: View {
    var nutrients: Nutrients

    var body: some View {
        let p = nutrients.protein * 4, c = nutrients.carbs * 4, f = nutrients.fat * 9
        let total = max(p + c + f, 1)
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: 9)
            segment(from: 0, to: p / total, color: Theme.protein)
            segment(from: p / total, to: (p + c) / total, color: Theme.carbs)
            segment(from: (p + c) / total, to: 1, color: Theme.fat)
        }
        .accessibilityHidden(true)
    }

    private func segment(from: Double, to: Double, color: Color) -> some View {
        Circle().trim(from: from, to: max(from, to - 0.01))
            .stroke(color, style: StrokeStyle(lineWidth: 9, lineCap: .butt))
            .rotationEffect(.degrees(-90))
    }
}

/// A packaged product (barcode or scanned label).
struct ProductDetailView: View {
    let product: PackagedProduct
    @State var meal: MealSlot
    var onAdded: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var useServing = true
    @State private var quantity: Double = 1
    @State private var customGrams: Double = 100

    private var baseGrams: Double { useServing ? (product.servingGrams ?? 100) : customGrams }
    private var grams: Double { baseGrams * quantity }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AsyncImage(url: product.imageURL) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        Image(systemName: "shippingbox.fill").font(.title).foregroundStyle(.secondary)
                    }
                    .frame(width: 64, height: 64)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(product.name).font(.title3.weight(.bold))
                        if !product.brand.isEmpty { Text(product.brand).foregroundStyle(.secondary) }
                        EstimateBadge(verified: product.passesAtwater)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(product.per100.scaled(grams / 100).kcal.kcalText).font(Theme.number(44, weight: .heavy))
                    Text("kcal").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                }
                MacroChips(nutrients: product.per100.scaled(grams / 100))
            }

            Section("Amount") {
                if product.servingGrams != nil {
                    Picker("Size", selection: $useServing) {
                        Text("Serving · \(product.servingLabel ?? "\(Int(product.servingGrams ?? 0)) g")").tag(true)
                        Text("Grams").tag(false)
                    }
                }
                if !useServing || product.servingGrams == nil {
                    HStack {
                        Text("Grams")
                        Spacer()
                        TextField("100", value: $customGrams, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                }
                QuantityControl(quantity: $quantity,
                                unit: useServing ? "serving" : "\(Int(customGrams)) g portion",
                                gramsText: "\(Int(grams)) g")
                    .padding(.vertical, 6)
                Picker("Meal", selection: $meal) {
                    ForEach(MealSlot.allCases) { Text($0.title).tag($0) }
                }
            }

            NutritionFactsSection(per100: product.per100, grams: grams)

            if !product.passesAtwater {
                Section {
                    Label("The calories on this product don't match its macros. Double-check the label.", systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(Theme.accent)
                }
            }
            if !product.barcode.hasPrefix("label-") {
                Section {
                    Text("Product data from Open Food Facts (ODbL).").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Add Product")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                FoodLogger.save(product: product, grams: grams, meal: meal, date: app.logDate, context: context,
                                health: app.health, source: product.barcode.hasPrefix("label-") ? .label : .barcode)
                onAdded()
            } label: {
                Text("Add to \(meal.title)").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .padding(.horizontal).padding(.bottom, 8)
        }
        .onAppear { useServing = product.servingGrams != nil }
    }
}

struct QuickAddView: View {
    @State var meal: MealSlot
    var onAdded: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?

    var body: some View {
        Form {
            Section {
                TextField("Name (optional)", text: $name)
                numberField("Calories", value: $kcal, unit: "kcal")
            }
            Section("Macros (optional)") {
                numberField("Protein", value: $protein, unit: "g")
                numberField("Carbs", value: $carbs, unit: "g")
                numberField("Fat", value: $fat, unit: "g")
            }
            Section {
                Picker("Meal", selection: $meal) { ForEach(MealSlot.allCases) { Text($0.title).tag($0) } }
            }
        }
        .navigationTitle("Quick add")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", role: .confirm) {
                    var n = Nutrients(kcal: kcal ?? 0, protein: protein ?? 0, carbs: carbs ?? 0, fat: fat ?? 0)
                    if kcal == nil { n.kcal = NutritionMath.atwaterKcal(protein: n.protein, carbs: n.carbs, fat: n.fat) }
                    FoodLogger.quickAdd(name: name, nutrients: n, meal: meal, date: app.logDate, context: context, health: app.health)
                    onAdded()
                }
                .disabled((kcal ?? 0) <= 0 && (protein ?? 0) + (carbs ?? 0) + (fat ?? 0) <= 0)
            }
        }
    }

    private func numberField(_ title: String, value: Binding<Double?>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100)
            Text(unit).foregroundStyle(.secondary)
        }
    }
}
