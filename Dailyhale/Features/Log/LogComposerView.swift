import SwiftUI
import SwiftData
import PhotosUI

enum LogRoute: Hashable {
    case review(MealDraft)
    case food(FoodRecord)
    case product(PackagedProduct)
    case quickAdd
}

/// One sheet for every way of logging: type, talk, snap, scan, or pick from the pantry.
struct LogComposerView: View {
    let request: AppModel.ComposerRequest

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PantryItem.lastUsed, order: .reverse) private var pantry: [PantryItem]

    @State private var text = ""
    @State private var meal: MealSlot = .snack
    @State private var path: [LogRoute] = []
    @State private var results: [FoodRecord] = []
    @State private var working: String?
    @State private var errorText: String?
    @State private var showCamera = false
    @State private var showScanner = false
    @State private var showLabelCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var labelPhotoItem: PhotosPickerItem?
    @State private var voice = VoiceDictation()
    @FocusState private var focused: Bool
    @State private var amountItem: PantryItem?
    @State private var pendingCloudPhoto: UIImage?
    @AppStorage("cloudPhotoConsent") private var cloudPhotoConsent = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    mealPicker
                    inputCard
                    if let errorText {
                        Label(errorText, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline).foregroundStyle(Theme.accent)
                    }
                    if text.trimmingCharacters(in: .whitespaces).count >= 2 {
                        databaseResults
                    } else {
                        pantrySection
                        actionRow
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Log Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", role: .close) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Quick Add") { path.append(.quickAdd) }
                }
            }
            .navigationDestination(for: LogRoute.self) { route in
                switch route {
                case .review(let draft):
                    MealReviewView(draft: draft, onSaved: { dismiss() })
                case .food(let food):
                    FoodDetailView(food: food, meal: meal, onAdded: { dismiss() })
                case .product(let product):
                    ProductDetailView(product: product, meal: meal, onAdded: { dismiss() })
                case .quickAdd:
                    QuickAddView(meal: meal, onAdded: { dismiss() })
                }
            }
            .overlay {
                if let working {
                    WorkingOverlay(message: working)
                }
            }
        }
        .onAppear {
            meal = request.meal
            text = request.prefill
            switch request.mode {
            case .camera: if CameraPicker.isAvailable { showCamera = true }
            case .barcode: showScanner = true
            case .voice: Task { await voice.start() }
            case .label: showLabelCamera = CameraPicker.isAvailable
            case .text: focused = true
            }
            app.ai.prewarm()
        }
        .onDisappear { voice.stop() }
        .onChange(of: text) { _, newValue in search(newValue) }
        .onChange(of: voice.transcript) { _, newValue in if !newValue.isEmpty { text = newValue } }
        .onChange(of: photoItem) { _, item in Task { await loadPhoto(item, label: false) } }
        .onChange(of: labelPhotoItem) { _, item in Task { await loadPhoto(item, label: true) } }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in Task { await analyzePhoto(image) } }.ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showLabelCamera) {
            CameraPicker { image in Task { await analyzeLabel(image) } }.ignoresSafeArea()
        }
        .sheet(isPresented: $showScanner) {
            BarcodeScannerView { code in Task { await lookup(barcode: code) } }
        }
        .sensoryFeedback(.selection, trigger: meal)
        .alert("Analyze photos with Private Cloud Compute?", isPresented: Binding(get: { pendingCloudPhoto != nil }, set: { if !$0 { pendingCloudPhoto = nil } })) {
            Button("Allow") {
                cloudPhotoConsent = true
                if let image = pendingCloudPhoto { Task { await analyzePhoto(image) } }
                pendingCloudPhoto = nil
            }
            Button("Not Now", role: .cancel) { pendingCloudPhoto = nil }
        } message: {
            Text("This iPhone can't read meal photos on device, so Dailyhale sends the photo to Apple's Private Cloud Compute. Apple doesn't store it or make it accessible to anyone, including Dailyhale.")
        }
        .sheet(item: $amountItem) { item in
            RecentAmountSheet(item: item, meal: meal) { dismiss() }
                .presentationDetents([.height(360)])
        }
    }

    // MARK: Sections

    private var mealPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(MealSlot.allCases) { slot in
                    Button {
                        withAnimation(.snappy) { meal = slot }
                    } label: {
                        Label(slot.title, systemImage: slot.symbol)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .foregroundStyle(meal == slot ? .white : .primary)
                            .background(meal == slot ? AnyShapeStyle(Theme.accent.gradient) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                        in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(meal == slot ? .isSelected : [])
                }
            }
        }
        .shelf(inset: 16)
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Describe your meal…  e.g. “two eggs, toast with butter and a latte”", text: $text, axis: .vertical)
                .lineLimit(2...6)
                .font(.title3)
                .focused($focused)
                .submitLabel(.go)
                .onSubmit { Task { await estimate() } }

            HStack {
                if voice.isRecording {
                    Label("Listening…", systemImage: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: true)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.accent)
                } else if !app.ai.isReady {
                    Label("Apple Intelligence is off. Search the database below", systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await estimate() }
                } label: {
                    Label("Estimate", systemImage: "sparkles")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.accent)
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || !app.ai.isReady || working != nil)
            }
            if let error = voice.errorMessage {
                Text(error).font(.caption).foregroundStyle(Theme.accent)
            }
        }
        .card(glass: true)
    }

    private var actionRow: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                if CameraPicker.isAvailable {
                    actionButton("Photo", "camera.fill") { showCamera = true }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    ActionLabel(title: "Library", symbol: "photo.on.rectangle")
                }
                .buttonStyle(.plain)
                actionButton("Barcode", "barcode.viewfinder") { showScanner = true }
                if CameraPicker.isAvailable {
                    actionButton("Label", "doc.text.viewfinder") { showLabelCamera = true }
                } else {
                    PhotosPicker(selection: $labelPhotoItem, matching: .images) { ActionLabel(title: "Label", symbol: "doc.text.viewfinder") }
                        .buttonStyle(.plain)
                }
                actionButton(voice.isRecording ? "Stop" : "Voice", voice.isRecording ? "stop.fill" : "mic.fill") {
                    Task { await voice.toggle() }
                }
            }
        }
    }

    private func actionButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { actionLabel(title, symbol) }.buttonStyle(.plain)
    }

    private func actionLabel(_ title: String, _ symbol: String) -> ActionLabel {
        ActionLabel(title: title, symbol: symbol)
    }
}

struct ActionLabel: View {
    var title: String
    var symbol: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title3).frame(height: 24)
            Text(title).font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

extension LogComposerView {
    private var rankedPantry: [PantryItem] {
        pantry.sorted { $0.rankScore() > $1.rankScore() }.prefix(12).map { $0 }
    }

    @ViewBuilder private var pantrySection: some View {
        if !pantry.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recent").font(.headline)
                VStack(spacing: 0) {
                    ForEach(rankedPantry) { item in
                        HStack(spacing: 12) {
                            Button { amountItem = item } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.body).lineLimit(1).foregroundStyle(.primary)
                                    Text("\(item.detail) · \(item.kcal.kcalText) kcal").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Choose an amount")
                            Button {
                                FoodLogger.save(pantry: item, meal: meal, date: app.logDate, context: context, health: app.health)
                                dismiss()
                            } label: {
                                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Log \(item.name)")
                        }
                        .padding(.vertical, 10)
                        if item.key != rankedPantry.last?.key { Divider() }
                    }
                }
                .card(padding: 14)
            }
        }
    }

    @ViewBuilder private var databaseResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Foods").font(.headline)
            if results.isEmpty {
                Text("No match. Tap Estimate.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(results.prefix(15)) { food in
                        NavigationLink(value: LogRoute.food(food)) {
                            FoodResultRow(food: food)
                        }
                        .buttonStyle(.plain)
                        if food.id != results.prefix(15).last?.id { Divider() }
                    }
                }
                .card(padding: 14)
            }
        }
    }

    // MARK: Actions

    private func search(_ query: String) {
        Task {
            let found = await FoodDatabase.shared.search(query, limit: 20)
            if query == text { withAnimation(.snappy) { results = found } }
        }
    }

    private func estimate() async {
        let description = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else { return }
        voice.stop()
        focused = false
        await run("Reading your meal…") {
            var draft = try await app.ai.estimate(text: description)
            draft.meal = meal
            path.append(.review(draft))
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?, label: Bool) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
        if label { await analyzeLabel(image) } else { await analyzePhoto(image) }
        photoItem = nil
        labelPhotoItem = nil
    }

    private func analyzePhoto(_ image: UIImage) async {
        // Ask once before a photo leaves the device for Private Cloud Compute (App Review 5.1.2).
        if app.ai.photosUseCloud && !cloudPhotoConsent {
            pendingCloudPhoto = image
            return
        }
        guard let cg = image.analysisImage() else { return }
        await run("Looking at your plate…") {
            var draft = try await app.ai.estimate(text: text, image: cg, photoData: image.thumbnailData())
            draft.meal = meal
            path.append(.review(draft))
        }
    }

    private func analyzeLabel(_ image: UIImage) async {
        guard let cg = image.analysisImage(maxSide: 2000) else { return }
        await run("Reading the label…") {
            let raw = try await LabelReader.text(in: cg)
            guard !raw.isEmpty else { throw NutritionAI.AIError.nothingRecognized }
            let label = try await app.ai.parseLabel(text: raw)
            let grams = label.servingGrams > 0 ? label.servingGrams : 100
            let per100 = Nutrients(kcal: label.kcal, protein: label.protein, carbs: label.carbs, fat: label.fat,
                                   fiber: label.fiber, sugar: label.sugar, sodiumMg: label.sodiumMg).scaled(100 / grams)
            let product = PackagedProduct(barcode: "label-\(UUID().uuidString.prefix(8))",
                                          name: label.productName.isEmpty ? (text.isEmpty ? "Scanned label" : text) : label.productName,
                                          brand: "", per100: per100, servingLabel: label.servingText, servingGrams: grams)
            path.append(.product(product))
        }
    }

    private func lookup(barcode: String) async {
        await run("Looking up product…") {
            do {
                let product = try await OpenFoodFacts.shared.product(barcode: barcode)
                path.append(.product(product))
            } catch OpenFoodFacts.LookupError.network {
                throw ComposerError("No connection. Barcode lookup needs internet the first time.")
            } catch {
                throw ComposerError("Product not found. Scan its nutrition label instead.")
            }
        }
    }

    private func run(_ message: String, _ work: () async throws -> Void) async {
        errorText = nil
        withAnimation { working = message }
        defer { withAnimation { working = nil } }
        do {
            try await work()
        } catch {
            Haptics.warning()
            errorText = NutritionAI.message(for: error)
        }
    }
}

struct ComposerError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct WorkingOverlay: View {
    var message: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Theme.accent.gradient)
                .symbolEffect(.breathe, isActive: true)
            Text(message).font(.headline)
            Text("On-device with Apple Intelligence").font(.caption).foregroundStyle(.secondary)
        }
        .padding(28)
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.12))
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }
}

struct FoodResultRow: View {
    var food: FoodRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(food.name).lineLimit(2).multilineTextAlignment(.leading)
            Text([food.cuisine, "\(food.per100.kcal.kcalText) kcal per 100 g"].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// Re-log a recent food with a different amount.
struct RecentAmountSheet: View {
    let item: PantryItem
    @State var meal: MealSlot
    var onLogged: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Double = 1

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                QuantityControl(quantity: $amount, unit: "serving",
                                gramsText: item.defaultGrams > 0 ? "\(Int(item.defaultGrams * amount)) g" : nil, range: 0.25...10)
                Text("\(item.nutrients.scaled(amount).kcal.kcalText) kcal")
                    .font(Theme.number(20, weight: .semibold))
                    .contentTransition(.numericText(value: amount))
                Picker("Meal", selection: $meal) {
                    ForEach(MealSlot.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            .padding()
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log", role: .confirm) {
                        FoodLogger.save(pantry: item, scale: amount, meal: meal, date: app.logDate, context: context, health: app.health)
                        dismiss()
                        onLogged()
                    }
                }
            }
        }
    }
}
