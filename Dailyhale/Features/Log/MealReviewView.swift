import SwiftUI
import SwiftData

/// Review an AI estimate: every ingredient is editable, matched to USDA data when possible,
/// and the whole meal can be corrected with a follow-up message.
struct MealReviewView: View {
    @State var draft: MealDraft
    var onSaved: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var correction = ""
    @State private var revising = false
    @State private var error: String?
    @State private var editingItem: Ingredient?
    @FocusState private var correctionFocused: Bool

    var body: some View {
        List {
            Section {
                header
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            Section {
                ForEach(draft.items) { item in
                    Button { editingItem = item } label: { IngredientRow(item: item) }
                        .buttonStyle(.plain)
                }
                .onDelete { draft.items.remove(atOffsets: $0) }
                Button {
                    editingItem = Ingredient(name: "", grams: 100, nutrients: .zero)
                } label: {
                    Label("Add ingredient", systemImage: "plus")
                }
            } header: {
                Text("Ingredients")
            } footer: {
                Text("Items marked USDA use FoodData Central values. Others are Apple Intelligence estimates, so check them.")
            }

            if app.ai.isReady {
                Section("Fix with a message") {
                    HStack {
                        TextField("Add butter, half portion…", text: $correction, axis: .vertical)
                            .focused($correctionFocused)
                            .submitLabel(.send)
                            .onSubmit { Task { await revise() } }
                        if revising {
                            ProgressView()
                        } else {
                            Button { Task { await revise() } } label: {
                                Image(systemName: "arrow.up.circle.fill").font(.title2)
                            }
                            .disabled(correction.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityLabel("Send correction")
                        }
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(Theme.accent) }
                }
            }

            Section {
                Picker("Meal", selection: $draft.meal) {
                    ForEach(MealSlot.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Log", systemImage: "checkmark", role: .confirm) { save() }
                    .disabled(draft.items.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { save() } label: {
                Text("Log \(draft.total.kcal.kcalText) kcal to \(draft.meal.title)")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .padding(.horizontal)
            .padding(.bottom, 8)
            .disabled(draft.items.isEmpty)
        }
        .sheet(item: $editingItem) { item in
            IngredientEditor(item: item) { updated in
                if let index = draft.items.firstIndex(where: { $0.id == updated.id }) {
                    draft.items[index] = updated
                } else {
                    draft.items.append(updated)
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            if let data = draft.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(height: 180).frame(maxWidth: .infinity)
                    .clipShape(.rect(cornerRadius: 24))
            }
            TextField("Meal name", text: $draft.title)
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(draft.total.kcal.kcalText)
                    .font(Theme.number(48, weight: .heavy))
                    .contentTransition(.numericText(value: draft.total.kcal))
                Text("kcal").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                macro("Protein", draft.total.protein, Theme.protein)
                macro("Carbs", draft.total.carbs, Theme.carbs)
                macro("Fat", draft.total.fat, Theme.fat)
            }
            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.accent.opacity(0.25))
                        Capsule().fill(Theme.accent).frame(width: geo.size.width * draft.verifiedShare)
                    }
                }
                .frame(height: 6)
                Text("\(Int((draft.verifiedShare * 100).rounded()))% USDA verified")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .animation(.snappy, value: draft.total.kcal)
    }

    private func macro(_ title: String, _ grams: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(Int(grams.rounded())) g").font(Theme.number(18, weight: .semibold))
            Text(title).font(.caption).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(color.opacity(0.1), in: .rect(cornerRadius: 14))
    }

    private func revise() async {
        let instruction = correction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }
        revising = true
        error = nil
        defer { revising = false }
        do {
            let updated = try await app.ai.revise(draft, instruction: instruction)
            withAnimation(.snappy) {
                draft.title = updated.title
                draft.items = updated.items
            }
            correction = ""
            Haptics.success()
        } catch {
            self.error = NutritionAI.message(for: error)
        }
    }

    private func save() {
        FoodLogger.save(draft, date: app.logDate, context: context, health: app.health)
        app.ai.forget(draft.id)
        onSaved()
    }
}

struct IngredientRow: View {
    var item: Ingredient

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name).font(.body.weight(.medium))
                    EstimateBadge(verified: item.verified)
                }
                if let match = item.matchName {
                    Text(match).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                MacroChips(nutrients: item.nutrients, compact: true)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(item.nutrients.kcal.kcalText).font(Theme.number(17, weight: .semibold))
                Text(item.amountText).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .contentShape(.rect)
    }
}

/// Edit an ingredient's amount in household units or grams, or swap its database match.
struct IngredientEditor: View {
    @State var item: Ingredient
    var onSave: (Ingredient) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [FoodRecord] = []
    @State private var per100: Nutrients = .zero
    @State private var portions: [Portion] = []
    /// Selected unit: a portion label, or nil for grams.
    @State private var unitLabel: String?
    @State private var quantity: Double = 1

    private var unitGrams: Double? {
        guard let unitLabel else { return nil }
        if let portion = portions.first(where: { $0.label == unitLabel }) {
            let n = Double(portion.label.split(separator: " ").first ?? "") ?? 1
            return portion.grams / max(n, 0.01)
        }
        // AI unit with no USDA portion: derive from the current amount.
        if let q = item.quantity, q > 0, unitLabel == item.unit { return item.grams / q }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $item.name)
                }
                Section("Amount") {
                    Picker("Unit", selection: $unitLabel) {
                        if let unit = item.unit, !portions.contains(where: { Measure.cleanPortionLabel($0.label) == unit }) {
                            Text(unit).tag(Optional(unit))
                        }
                        ForEach(portions.filter { !$0.label.hasPrefix("100 g") }) { portion in
                            Text("\(Measure.cleanPortionLabel(portion.label)) (\(Int(portion.grams)) g)").tag(Optional(portion.label))
                        }
                        Text("Grams").tag(String?.none)
                    }
                    if unitGrams != nil {
                        QuantityControl(quantity: $quantity, unit: unitDisplay, gramsText: "\(Int(currentGrams.rounded())) g", range: 0.25...50)
                            .padding(.vertical, 6)
                    } else {
                        HStack {
                            Text("Grams")
                            Spacer()
                            TextField("g", value: $item.grams, format: .number.precision(.fractionLength(0)))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                        }
                    }
                }
                Section("Nutrition") {
                    let n = per100.scaled(currentGrams / 100)
                    NutrientRow(title: "Calories", value: n.kcal, unit: "kcal", bold: true)
                    NutrientRow(title: "Protein", value: n.protein, unit: "g")
                    NutrientRow(title: "Carbs", value: n.carbs, unit: "g")
                    NutrientRow(title: "Fat", value: n.fat, unit: "g")
                }
                Section {
                    TextField("Search foods", text: $query)
                        .textInputAutocapitalization(.never)
                    ForEach(results.prefix(8)) { food in
                        Button {
                            per100 = food.per100
                            item.foodRef = food.ref
                            item.matchName = food.name
                            if item.name.isEmpty { item.name = food.name }
                            Task { portions = await FoodDatabase.shared.portions(for: food.id) }
                        } label: {
                            HStack {
                                Text(food.name).foregroundStyle(.primary)
                                Spacer()
                                Text("\(food.per100.kcal.kcalText) kcal/100 g").font(.caption).foregroundStyle(.secondary)
                                if item.foodRef == food.ref { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                            }
                        }
                    }
                } header: {
                    Text("Database Match")
                } footer: {
                    if let name = item.matchName { Text("Using \(name).") } else { Text("No match yet, so values are an estimate.") }
                }
            }
            .navigationTitle(item.name.isEmpty ? "Ingredient" : item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) {
                        let grams = currentGrams
                        item.nutrients = per100.scaled(grams / 100)
                        item.grams = grams.rounded()
                        if unitGrams != nil, let unitLabel {
                            item.quantity = quantity
                            item.unit = portions.contains(where: { $0.label == unitLabel }) ? Measure.cleanPortionLabel(unitLabel) : unitLabel
                        } else {
                            item.quantity = nil
                            item.unit = nil
                        }
                        onSave(item)
                        dismiss()
                    }
                    .disabled(item.name.isEmpty)
                }
            }
            .onChange(of: query) { _, q in
                Task { results = await FoodDatabase.shared.search(q, limit: 10) }
            }
            .task {
                query = item.matchName ?? item.name
                per100 = item.grams > 0 ? item.nutrients.scaled(100 / item.grams) : .zero
                quantity = item.quantity ?? 1
                unitLabel = item.unit
                if let ref = item.foodRef, let food = await FoodDatabase.shared.food(ref: ref) {
                    portions = await FoodDatabase.shared.portions(for: food.id)
                    if let unit = item.unit, let match = portions.first(where: { Measure.cleanPortionLabel($0.label) == unit }) {
                        unitLabel = match.label
                    }
                }
            }
        }
    }

    private var unitDisplay: String {
        guard let unitLabel else { return "g" }
        return portions.contains(where: { $0.label == unitLabel }) ? Measure.cleanPortionLabel(unitLabel) : unitLabel
    }

    private var currentGrams: Double {
        if let unitGrams { return unitGrams * quantity }
        return item.grams
    }
}
