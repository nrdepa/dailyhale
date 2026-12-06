import SwiftUI
import SwiftData
import PhotosUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var confirmDelete = false
    @State private var exportURL: URL?
    @AppStorage("syncHealth", store: SharedStore.defaults) private var syncHealth = false

    var body: some View {
        NavigationStack {
            if let profile = profiles.first {
                SettingsForm(profile: profile, currentKg: weights.first?.kg, syncHealth: $syncHealth,
                             confirmDelete: $confirmDelete, exportURL: $exportURL)
                    .navigationTitle("Profile")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done", role: .confirm) { try? context.save(); app.showProfile = false }
                        }
                    }
                    .confirmationDialog("Delete all Dailyhale data?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete everything", role: .destructive) { deleteAll() }
                    } message: {
                        Text("This permanently removes your logs, weights and profile from this device. Data already saved to Apple Health stays there.")
                    }
            }
        }
    }

    private func deleteAll() {
        try? context.delete(model: FoodEntry.self)
        try? context.delete(model: WaterEntry.self)
        try? context.delete(model: WeightEntry.self)
        try? context.delete(model: PantryItem.self)
        try? context.delete(model: FastingSession.self)
        try? context.delete(model: Profile.self)
        try? context.save()
    }
}

private struct SettingsForm: View {
    @Bindable var profile: Profile
    var currentKg: Double?
    @Binding var syncHealth: Bool
    @Binding var confirmDelete: Bool
    @Binding var exportURL: URL?
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var photoItem: PhotosPickerItem?
    @State private var pickingPhoto = false

    private var plan: DailyPlan { profile.plan(currentWeightKg: currentKg) }
    private var formatter: WeightFormatter { WeightFormatter(units: profile.units) }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Button { pickingPhoto = true } label: {
                        AvatarView(profile: profile, size: 96)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .background(Theme.accent, in: .circle)
                                    .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 2))
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change profile photo")
                    .photosPicker(isPresented: $pickingPhoto, selection: $photoItem, matching: .images)
                    TextField("Your name", text: $profile.name)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                        .textContentType(.name)
                    VStack(spacing: 2) {
                        Text("Daily target: \(plan.calories.kcalText) kcal")
                            .font(.subheadline.weight(.semibold))
                            .contentTransition(.numericText(value: plan.calories))
                        Text("Protein \(Int(plan.macros.protein)) g · Carbs \(Int(plan.macros.carbs)) g · Fat \(Int(plan.macros.fat)) g")
                            .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .animation(.snappy, value: plan.calories)
                    if profile.photo != nil {
                        Button("Remove photo", role: .destructive) { profile.photo = nil }
                            .font(.footnote)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)
            .onChange(of: photoItem) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                    profile.photo = image.thumbnailData(maxSide: 400)
                    try? context.save()
                }
            }

            Section {
                Picker("Goal", selection: $profile.goal) {
                    ForEach(GoalType.allCases) { Text($0.title).tag($0) }
                }
                if profile.goal != .maintain {
                    weightRow("Goal weight", kg: $profile.goalWeightKg)
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Pace")
                            Spacer()
                            Text("\(formatter.string((currentKg ?? profile.startWeightKg) * profile.pacePercent / 100, decimals: 2)) / week")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: $profile.pacePercent, in: 0.25...1, step: 0.05)
                    }
                }
                Picker("Activity", selection: $profile.activity) {
                    ForEach(ActivityLevel.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Adaptive target", isOn: $profile.useAdaptiveTDEE)
                Toggle("Add exercise calories", isOn: $profile.addExerciseCalories)
            } header: {
                Text("Goal")
            } footer: {
                Text("Targets use the Mifflin-St Jeor equation and adjust to your weight trend.")
            }

            Section("Macros") {
                Picker("Style", selection: $profile.macroPreset) {
                    ForEach(MacroPreset.allCases) { Text($0.title).tag($0) }
                }
                if profile.macroPreset == .custom {
                    share("Protein", $profile.customProteinShare, Theme.protein)
                    share("Carbs", $profile.customCarbShare, Theme.carbs)
                    share("Fat", $profile.customFatShare, Theme.fat)
                    let total = profile.customProteinShare + profile.customCarbShare + profile.customFatShare
                    if abs(total - 1) > 0.01 {
                        Text("Shares add up to \(total.formatted(.percent.precision(.fractionLength(0)))). Aim for 100%.")
                            .font(.caption).foregroundStyle(Theme.accent)
                    }
                }
            }

            Section("Daily targets") {
                Stepper("Water: \(Volume.text(profile.waterGoalMl))", value: $profile.waterGoalMl, in: Volume.goalRange, step: Volume.goalStep)
                Stepper("Caffeine limit: \(Int(profile.caffeineLimitMg)) mg", value: $profile.caffeineLimitMg, in: 0...800, step: 25)
                Stepper("Wake up: \(profile.wakeHour):00", value: $profile.wakeHour, in: 4...12)
                Stepper("Bedtime: \(profile.sleepHour):00", value: $profile.sleepHour, in: 18...24)
            }

            Section("Body") {
                Picker("Sex", selection: $profile.sex) { ForEach(BiologicalSex.allCases) { Text($0.title).tag($0) } }
                DatePicker("Birthday", selection: $profile.birthDate, displayedComponents: .date)
                HStack {
                    Text("Height")
                    Spacer()
                    if profile.units == .metric {
                        TextField("cm", value: $profile.heightCm, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                        Text("cm").foregroundStyle(.secondary)
                    } else {
                        let inches = Binding(get: { (profile.heightCm / 2.54).rounded() }, set: { profile.heightCm = $0 * 2.54 })
                        TextField("in", value: inches, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 60)
                        Text("in (\(Int(inches.wrappedValue) / 12) ft \(Int(inches.wrappedValue) % 12) in)").foregroundStyle(.secondary)
                    }
                }
                weightRow("Starting weight", kg: $profile.startWeightKg)
                Picker("Units", selection: $profile.units) { ForEach(UnitSystem.allCases) { Text($0.title).tag($0) } }
            }

            Section("Notifications") {
                Toggle("Meal Reminders", isOn: $profile.mealRemindersOn)
                Toggle("Water Reminders", isOn: $profile.waterRemindersOn)
                if profile.waterRemindersOn {
                    Picker("Every", selection: $profile.waterReminderHours) {
                        Text("1 hour").tag(1.0); Text("90 minutes").tag(1.5); Text("2 hours").tag(2.0); Text("3 hours").tag(3.0)
                    }
                }
                Toggle("Fasting Start and End", isOn: $profile.fastingScheduleOn)
                Toggle("Workout Reminders", isOn: $profile.workoutRemindersOn)
                if profile.workoutRemindersOn {
                    DatePicker("Remind At", selection: Binding(get: {
                        Calendar.current.date(bySettingHour: profile.workoutReminderMinutes / 60, minute: profile.workoutReminderMinutes % 60, second: 0, of: .now) ?? .now
                    }, set: { date in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                        profile.workoutReminderMinutes = (c.hour ?? 18) * 60 + (c.minute ?? 0)
                    }), displayedComponents: .hourAndMinute)
                }
                Toggle("Weekly Weigh-In", isOn: $profile.weighInRemindersOn)
            }
            .tint(Theme.accent)
            .onChange(of: [profile.mealRemindersOn, profile.waterRemindersOn, profile.fastingScheduleOn, profile.workoutRemindersOn, profile.weighInRemindersOn]) {
                try? context.save()
                Task { await Reminders.refresh(context: context) }
            }
            .onChange(of: profile.waterReminderHours) {
                try? context.save()
                Task { await Reminders.refresh(context: context) }
            }
            .onChange(of: profile.workoutReminderMinutes) {
                try? context.save()
                Task { await Reminders.refresh(context: context) }
            }

            Section {
                Toggle(isOn: $syncHealth) { Label("Apple Health", systemImage: "heart.fill") }
                    .tint(Theme.accent)
                    .disabled(!app.health.isAvailable)
                    .onChange(of: syncHealth) { _, on in
                        profile.syncHealth = on
                        if on { Task { await app.health.requestAuthorization() } }
                    }
            } header: {
                Text("Integrations")
            } footer: {
                Text("Shares food, water, workouts and mindfulness.")
            }

            Section("Apple Intelligence") {
                LabeledContent("Status", value: statusText)
                LabeledContent("Photo recognition", value: app.ai.canSeePhotos ? "Available" : "Uses on-device labels")
            }

            Section {
                Button("Export Logs as CSV", systemImage: "square.and.arrow.up") { exportURL = makeExport() }
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share Export", systemImage: "doc.text") }
                }
                Button("Run Setup Again", systemImage: "arrow.counterclockwise") {
                    profile.onboarded = false
                    try? context.save()
                    app.showProfile = false
                }
                Button("Delete All Data", systemImage: "trash", role: .destructive) { confirmDelete = true }
            } header: {
                Text("Your Data")
            } footer: {
                Text("Your data stays on this device and in its backup. It is never synced to iCloud or sent to the developer.")
            }

            Section {
                NavigationLink {
                    PrivacyPolicyView()
                } label: {
                    Label("Privacy Policy", systemImage: "hand.raised.fill")
                }
                LabeledContent("Version", value: AppInfo.version)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nutrition data from USDA FoodData Central. Packaged foods from Open Food Facts, available under the Open Database License.")
                    Text("Dailyhale provides general wellness information and is not a substitute for professional medical advice.")
                    Text("Designed and Developed by \(AppInfo.developer)")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                }
            }
        }
        .onChange(of: profile.goal) { try? context.save() }
    }

    private var statusText: String {
        switch app.ai.status {
        case .ready: "Ready"
        case .notEnabled: "Turned off"
        case .downloading: "Downloading"
        case .unsupportedDevice: "Not supported"
        case .unknown: "Unavailable"
        }
    }

    private func weightRow(_ title: String, kg: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(formatter.unit, value: Binding(get: { (formatter.value(kg.wrappedValue) * 10).rounded() / 10 },
                                                     set: { kg.wrappedValue = formatter.toKg($0) }),
                      format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
            Text(formatter.unit).foregroundStyle(.secondary)
        }
    }

    private func share(_ title: String, _ value: Binding<Double>, _ color: Color) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title)
                Spacer()
                Text(value.wrappedValue.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: 0.05...0.75, step: 0.05).tint(color)
        }
    }

    private func makeExport() -> URL? {
        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
        var csv = "date,meal,name,grams,kcal,protein_g,carbs_g,fat_g,fiber_g,sugar_g,sodium_mg,source\n"
        let iso = ISO8601DateFormatter()
        for e in entries {
            let name = e.name.replacingOccurrences(of: "\"", with: "'")
            csv += "\(iso.string(from: e.date)),\(e.meal.rawValue),\"\(name)\",\(Int(e.grams)),\(Int(e.kcal)),\(e.protein.rounded()),\(e.carbs.rounded()),\(e.fat.rounded()),\(e.fiber.rounded()),\(e.sugar.rounded()),\(Int(e.sodiumMg)),\(e.sourceRaw)\n"
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "dailyhale-log.csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
