import SwiftUI
import SwiftData
import ActivityKit
import WidgetKit

// MARK: - Fasting

struct FastingCard: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<FastingSession> { $0.end == nil }, sort: \FastingSession.start, order: .reverse)
    private var active: [FastingSession]
    @Query private var profiles: [Profile]
    @State private var showSchedule = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(progress: active.first?.progress(at: timeline.date) ?? 0, lineWidth: 6, style: Theme.fasting.gradient)
                    Image(systemName: "moon.fill").font(.subheadline).foregroundStyle(Theme.fasting)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    if let fast = active.first {
                        Text(remaining(fast, now: timeline.date)).font(Theme.number(17, weight: .semibold))
                        Text("Fasting until \(fast.plannedEnd.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("Fasting").font(.headline)
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let fast = active.first {
                    Button("End") { end(fast) }.buttonStyle(.glass)
                } else {
                    Button("Start") { start() }.buttonStyle(.glassProminent).tint(Theme.fasting)
                }
            }
            .contentShape(.rect)
            .onTapGesture { showSchedule = true }
        }
        .card()
        .sheet(isPresented: $showSchedule) {
            if let profile = profiles.first { FastingScheduleSheet(profile: profile).presentationDetents([.medium, .large]) }
        }
        .accessibilityHint("Double-tap to set your fasting schedule")
    }

    private var hours: Double { profiles.first?.fastingHours ?? 16 }

    private var subtitle: String {
        guard let profile = profiles.first else { return "" }
        let plan = "\(Int(profile.fastingHours)):\(24 - Int(profile.fastingHours))"
        return profile.fastingScheduleOn ? "\(plan) · starts \(Reminders.timeText(profile.fastingStartMinutes))" : "\(plan) · tap to schedule"
    }

    private func remaining(_ fast: FastingSession, now: Date) -> String {
        let left = fast.plannedEnd.timeIntervalSince(now)
        if left <= 0 { return "Fast complete" }
        let h = Int(left) / 3600, m = (Int(left) % 3600) / 60
        return "\(h)h \(m)m left"
    }

    private func start() {
        let fast = FastingSession(plannedHours: hours)
        context.insert(fast)
        try? context.save()
        Haptics.success()
        FastingLiveActivity.start(fast)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await Reminders.scheduleFastEnd(at: fast.plannedEnd, hours: fast.plannedHours) }
    }

    private func end(_ fast: FastingSession) {
        fast.end = .now
        try? context.save()
        Haptics.success()
        FastingLiveActivity.endAll()
        Reminders.cancelFastEnd()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct FastingScheduleSheet: View {
    @Bindable var profile: Profile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private let plans: [(hours: Double, note: String)] = [(12, "Gentle"), (14, "Beginner"), (16, "Most popular"), (18, "Advanced"), (20, "Warrior"), (23, "One meal a day")]

    private var startBinding: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: profile.fastingStartMinutes / 60, minute: profile.fastingStartMinutes % 60, second: 0, of: .now) ?? .now
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            profile.fastingStartMinutes = (c.hour ?? 20) * 60 + (c.minute ?? 0)
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Plan") {
                    ForEach(plans, id: \.hours) { plan in
                        Button {
                            profile.fastingHours = plan.hours
                        } label: {
                            HStack {
                                Text("\(Int(plan.hours)):\(24 - Int(plan.hours))").font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(.primary)
                                Text(plan.note).foregroundStyle(.secondary)
                                Spacer()
                                if profile.fastingHours == plan.hours { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accent) }
                            }
                        }
                        .tint(.primary)
                    }
                }
                Section {
                    Toggle("Daily Schedule", isOn: $profile.fastingScheduleOn).tint(Theme.accent)
                    if profile.fastingScheduleOn {
                        DatePicker("Fast Starts", selection: startBinding, displayedComponents: .hourAndMinute)
                        LabeledContent("Eating Window Opens",
                                       value: Reminders.timeText(profile.fastingStartMinutes + Int(profile.fastingHours * 60)))
                    }
                } footer: {
                    Text((profile.fastingScheduleOn ? "You'll be reminded when your fast starts and ends. " : "") + "Fasting isn't right for everyone. Skip it if you're pregnant, under 18, have diabetes or a history of disordered eating, and check with a doctor first.")
                }
            }
            .navigationTitle("Fasting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) {
                        try? context.save()
                        Task { await Reminders.refresh(context: context) }
                        dismiss()
                    }
                }
            }
        }
    }
}

enum FastingLiveActivity {
    static func start(_ fast: FastingSession) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = FastingAttributes.ContentState(start: fast.start, end: fast.plannedEnd)
        _ = try? Activity.request(attributes: FastingAttributes(plannedHours: fast.plannedHours),
                                  content: .init(state: state, staleDate: fast.plannedEnd.addingTimeInterval(3600)))
    }

    static func endAll() {
        Task {
            for activity in Activity<FastingAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

// MARK: - Insight

struct InsightCard: View {
    var summary: DaySummary
    var entries: [FoodEntry]
    @Environment(AppModel.self) private var app
    @State private var ideas: [AISuggestion] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("What fits next", systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
                Spacer()
                if app.ai.isReady {
                    Button {
                        Task { await load() }
                    } label: {
                        if loading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }
                    .disabled(loading)
                    .accessibilityLabel("New ideas")
                }
            }
            Text(headline).font(.subheadline).foregroundStyle(.secondary)

            if !ideas.isEmpty {
                ForEach(ideas, id: \.name) { idea in
                    Button {
                        app.openComposer(prefill: idea.name)
                    } label: {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(idea.name).font(.subheadline.weight(.semibold))
                                Text(idea.why).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 0) {
                                Text("\(Int(idea.kcal))").font(Theme.number(15, weight: .semibold))
                                Text("\(Int(idea.protein))g P").font(.caption2).foregroundStyle(Theme.protein)
                            }
                        }
                        .padding(12)
                        .background(Theme.accent.opacity(0.08), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            } else if app.ai.isReady && !loading {
                Button("Suggest Meals") { Task { await load() } }
                    .buttonStyle(.glass)
                    .font(.subheadline.weight(.medium))
            }
            if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
        }
        .card()
    }

    private var headline: String {
        let left = summary.remaining
        let proteinLeft = summary.plan.macros.protein - summary.eaten.protein
        if entries.isEmpty { return "Log a meal to get ideas." }
        if left < 0 { return "\(Int(-left)) kcal over today." }
        if proteinLeft > 30 { return "\(Int(left)) kcal and \(Int(proteinLeft)) g protein left." }
        return "\(Int(left)) kcal left. On track."
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        let remaining = Nutrients(kcal: max(summary.remaining, 0),
                                  protein: max(summary.plan.macros.protein - summary.eaten.protein, 0),
                                  carbs: max(summary.plan.macros.carbs - summary.eaten.carbs, 0),
                                  fat: max(summary.plan.macros.fat - summary.eaten.fat, 0))
        let recent = entries.suffix(5).map(\.name).joined(separator: ", ")
        do {
            let result = try await app.ai.suggestions(remaining: remaining, preferences: recent.isEmpty ? "" : "Already eaten today: \(recent).")
            withAnimation(.snappy) { ideas = result }
        } catch {
            self.error = "Couldn't get ideas right now."
        }
    }
}

// MARK: - Entry editor

struct EntryEditor: View {
    @Bindable var entry: FoodEntry
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var scale: Double = 1
    @State private var original: Nutrients = .zero
    @State private var originalGrams: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $entry.name)
                    Picker("Meal", selection: Binding(get: { entry.meal }, set: { entry.meal = $0 })) {
                        ForEach(MealSlot.allCases) { Text($0.title).tag($0) }
                    }
                    DatePicker("Time", selection: $entry.date)
                }

                Section("Amount") {
                    QuantityControl(quantity: $scale, unit: "serving",
                                    gramsText: originalGrams > 0 ? "\(Int(originalGrams * scale)) g" : nil, range: 0.25...10)
                        .padding(.vertical, 6)
                }

                Section("Nutrition") {
                    let n = original.scaled(scale)
                    NutrientRow(title: "Calories", value: n.kcal, unit: "kcal", bold: true)
                    NutrientRow(title: "Protein", value: n.protein, unit: "g")
                    NutrientRow(title: "Carbs", value: n.carbs, unit: "g")
                    NutrientRow(title: "Fiber", value: n.fiber, unit: "g", indent: true)
                    NutrientRow(title: "Sugar", value: n.sugar, unit: "g", indent: true)
                    NutrientRow(title: "Fat", value: n.fat, unit: "g")
                    NutrientRow(title: "Sodium", value: n.sodiumMg, unit: "mg")
                    if n.caffeineMg > 0 { NutrientRow(title: "Caffeine", value: n.caffeineMg, unit: "mg") }
                }

                if !entry.ingredients.isEmpty {
                    Section("Ingredients") {
                        ForEach(entry.ingredients) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name)
                                    if let match = item.matchName {
                                        Text(match).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text("\(Int(item.grams * scale)) g · \(Int(item.nutrients.kcal * scale)) kcal")
                                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                }

                Section {
                    Button("Delete entry", role: .destructive) {
                        FoodLogger.delete(entry, context: context, health: app.health)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { context.rollback(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        if scale != 1 {
                            entry.nutrients = original.scaled(scale)
                            entry.grams = originalGrams * scale
                            entry.waterMl *= scale
                            entry.ingredients = entry.ingredients.map { item in
                                var copy = item
                                copy.grams *= scale
                                copy.nutrients = copy.nutrients.scaled(scale)
                                return copy
                            }
                        }
                        FoodLogger.update(entry, context: context, health: app.health)
                        dismiss()
                    }
                }
            }
            .onAppear {
                original = entry.nutrients
                originalGrams = entry.grams
            }
        }
    }
}
