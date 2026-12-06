import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query private var entries: [FoodEntry]
    @Query private var profiles: [Profile]
    @State private var range: Int = 90
    @State private var showWeightSheet = false

    var embedded = false

    init(embedded: Bool = false) {
        self.embedded = embedded
        let cutoff = Calendar.current.date(byAdding: .day, value: -400, to: .now)!
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= cutoff })
    }

    private var profile: Profile? { profiles.first }
    private var units: UnitSystem { profile?.units ?? .metric }
    private var formatter: WeightFormatter { WeightFormatter(units: units) }

    private var dailyIntake: [Date: Double] {
        Dictionary(grouping: entries, by: { Calendar.current.startOfDay(for: $0.date) })
            .mapValues { $0.reduce(0) { $0 + $1.kcal } }
    }

    private var trend: [(Date, Double)] { NutritionMath.weightTrend(weights.map { ($0.date, $0.kg) }) }

    var body: some View {
        MaybeStack(embedded: embedded) {
            ScrollView {
                Group {
                    if sizeClass == .regular {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(spacing: 12) { weightCard; caloriesCard; maintenanceCard }
                            VStack(spacing: 12) { goalCard; statsCard; macroCard }
                        }
                    } else {
                        VStack(spacing: 12) {
                            weightCard; goalCard; caloriesCard; statsCard; maintenanceCard; macroCard
                        }
                    }
                }
                .padding()
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .contentMargins(.bottom, 84, for: .scrollContent)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Trends")
            .toolbar {
                Button { showWeightSheet = true } label: { Label("Log weight", systemImage: "scalemass") }
            }
            .sheet(isPresented: $showWeightSheet) {
                LogWeightSheet(units: units, last: weights.last?.kg ?? profile?.startWeightKg ?? 70)
                    .presentationDetents([.height(320)])
            }
            .task {
                await importHealthWeights()
                updateAdaptiveTDEE()
            }
        }
    }

    // MARK: Weight

    private var visibleWeights: [WeightEntry] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -range, to: .now)!
        return weights.filter { $0.date >= cutoff }
    }

    private var weightCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weight trend").font(.headline)
                    if let current = trend.last?.1 {
                        Text(formatter.string(current)).font(Theme.number(34, weight: .heavy))
                    } else {
                        Text("No weigh-ins yet").font(.title3).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let start = profile?.startWeightKg, let current = trend.last?.1 {
                    let delta = current - start
                    Label(formatter.string(abs(delta)), systemImage: delta <= 0 ? "arrow.down.right" : "arrow.up.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(delta <= 0 ? Theme.accent : Theme.accent)
                }
            }
            Picker("Range", selection: $range) {
                Text("30D").tag(30); Text("90D").tag(90); Text("1Y").tag(365)
            }
            .pickerStyle(.segmented)

            let cutoff = Calendar.current.date(byAdding: .day, value: -range, to: .now)!
            Chart {
                ForEach(visibleWeights) { w in
                    PointMark(x: .value("Date", w.date), y: .value("Weight", formatter.value(w.kg)))
                        .foregroundStyle(Theme.weight.opacity(0.35))
                        .symbolSize(24)
                }
                ForEach(trend.filter { $0.0 >= cutoff }, id: \.0) { point in
                    LineMark(x: .value("Date", point.0), y: .value("Trend", formatter.value(point.1)))
                        .foregroundStyle(Theme.weight.gradient)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                }
                if let goal = profile?.goalWeightKg, profile?.goal != .maintain {
                    RuleMark(y: .value("Goal", formatter.value(goal)))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Goal").font(.caption2).foregroundStyle(.secondary)
                        }
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 200)
            .overlay {
                if visibleWeights.count < 2 {
                    Text("Weigh in a few times a week to see your trend").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Goal", symbol: "flag.checkered")
            if let profile {
                let current = trend.last?.1 ?? profile.startWeightKg
                let totalChange = profile.goalWeightKg - profile.startWeightKg
                let done = current - profile.startWeightKg
                let progress = totalChange == 0 ? 1 : min(max(done / totalChange, 0), 1)
                HStack(spacing: 18) {
                    ZStack {
                        ProgressRing(progress: progress, lineWidth: 12, style: Theme.accent.gradient)
                        Text(progress.formatted(.percent.precision(.fractionLength(0)))).font(Theme.number(18, weight: .bold))
                    }
                    .frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Start", value: formatter.string(profile.startWeightKg))
                        LabeledContent("Goal", value: formatter.string(profile.goalWeightKg))
                        if let eta = NutritionMath.goalETA(currentKg: current, goalKg: profile.goalWeightKg, pacePercent: profile.pacePercent) {
                            LabeledContent("On pace for", value: eta.formatted(.dateTime.month(.abbreviated).day().year()))
                        } else if profile.goal != .maintain {
                            Text("Goal reached 🎉").font(.headline).foregroundStyle(Theme.accent)
                        }
                    }
                    .font(.subheadline)
                }
            }
        }
        .card()
    }

    // MARK: Calories

    private var last14: [(Date, Double)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return (0..<14).reversed().compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return (day, dailyIntake[day] ?? 0)
        }
    }

    private var caloriesCard: some View {
        let target = profile?.plan(currentWeightKg: weights.last?.kg).calories ?? 2000
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Calories · 14 days", symbol: "flame", trailing: "target \(target.kcalText)")
            Chart {
                ForEach(last14, id: \.0) { day, kcal in
                    BarMark(x: .value("Day", day, unit: .day), y: .value("kcal", kcal))
                        .foregroundStyle(kcal > target * 1.1 ? AnyShapeStyle(Theme.accent.gradient) : AnyShapeStyle(Theme.calories.gradient))
                        .clipShape(.rect(cornerRadius: 5))
                }
                RuleMark(y: .value("Target", target))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .frame(height: 180)
        }
        .card()
    }

    private var statsCard: some View {
        let logged = last14.suffix(7).filter { $0.1 > 0 }
        let avg = logged.isEmpty ? 0 : logged.reduce(0) { $0 + $1.1 } / Double(logged.count)
        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "This week", symbol: "calendar")
            HStack(spacing: 12) {
                stat("\(streak)", "day streak", "flame.fill", Theme.accent)
                stat(avg.kcalText, "avg kcal", "chart.bar.fill", Theme.calories)
                stat("\(logged.count)/7", "days logged", "checkmark.circle.fill", Theme.accent)
            }
        }
        .card()
    }

    private var streak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: .now)
        if (dailyIntake[day] ?? 0) == 0 { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while (dailyIntake[day] ?? 0) > 0 {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    private func stat(_ value: String, _ label: String, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).font(Theme.number(20, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.08), in: .rect(cornerRadius: 16))
    }

    private var maintenanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Your real maintenance", symbol: "brain.head.profile")
            if let profile {
                let plan = profile.plan(currentWeightKg: weights.last?.kg)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(plan.maintenance.kcalText).font(Theme.number(30, weight: .heavy))
                    Text("kcal / day").foregroundStyle(.secondary)
                }
                Text(plan.usingAdaptive
                     ? "Learned from your logs and weight trend. Your target updates automatically."
                     : "Formula estimate for now. After ~2 weeks of logging and weigh-ins, Dailyhale learns your true number.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private var macroCard: some View {
        let recent = entries.filter { $0.date >= Calendar.current.date(byAdding: .day, value: -7, to: .now)! }
        let p = recent.reduce(0) { $0 + $1.protein } * 4
        let c = recent.reduce(0) { $0 + $1.carbs } * 4
        let f = recent.reduce(0) { $0 + $1.fat } * 9
        let total = max(p + c + f, 1)
        let data: [(String, Double, Color)] = [("Protein", p / total, Theme.protein), ("Carbs", c / total, Theme.carbs), ("Fat", f / total, Theme.fat)]
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Macro split · 7 days", symbol: "chart.pie")
            HStack(spacing: 20) {
                Chart(data, id: \.0) { item in
                    SectorMark(angle: .value("Share", item.1), innerRadius: .ratio(0.62), angularInset: 2)
                        .foregroundStyle(item.2)
                        .cornerRadius(4)
                }
                .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(data, id: \.0) { item in
                        HStack {
                            Circle().fill(item.2).frame(width: 9, height: 9)
                            Text(item.0)
                            Spacer()
                            Text(item.1.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
            }
            .opacity(recent.isEmpty ? 0.3 : 1)
        }
        .card()
    }

    // MARK: Data upkeep

    private func importHealthWeights() async {
        guard SharedStore.defaults.bool(forKey: "syncHealth") else { return }
        let since = Calendar.current.date(byAdding: .day, value: -180, to: .now)!
        let samples = await app.health.weights(since: since)
        let existing = Set(weights.map { Calendar.current.startOfDay(for: $0.date) })
        for (date, kg) in samples where !existing.contains(Calendar.current.startOfDay(for: date)) {
            context.insert(WeightEntry(date: date, kg: kg, fromHealth: true))
        }
        try? context.save()
    }

    private func updateAdaptiveTDEE() {
        guard let profile else { return }
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -28, to: .now)!
        var points: [NutritionMath.DayPoint] = []
        var day = cal.startOfDay(for: start)
        let weightByDay = Dictionary(weights.map { (cal.startOfDay(for: $0.date), $0.kg) }, uniquingKeysWith: { a, _ in a })
        while day < cal.startOfDay(for: .now) {
            points.append(.init(date: day, weightKg: weightByDay[day], intakeKcal: dailyIntake[day]))
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        let formula = NutritionMath.tdee(bmr: NutritionMath.bmr(sex: profile.sex, weightKg: weights.last?.kg ?? profile.startWeightKg,
                                                               heightCm: profile.heightCm, age: profile.age), activity: profile.activity)
        profile.adaptiveTDEE = NutritionMath.adaptiveTDEE(days: points, prior: formula)
        try? context.save()
    }
}

struct LogWeightSheet: View {
    var units: UnitSystem
    @State var last: Double
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double = 0
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    TextField("Weight", value: $value, format: .number.precision(.fractionLength(1)))
                        .keyboardType(.decimalPad)
                        .font(Theme.number(48, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize()
                    Text(WeightFormatter(units: units).unit).font(.title2.weight(.semibold)).foregroundStyle(.secondary)
                }
                HStack(spacing: 24) {
                    Button { value -= 0.1 } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                        .buttonStyle(.glass).buttonBorderShape(.circle)
                    Button { value += 0.1 } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                        .buttonStyle(.glass).buttonBorderShape(.circle)
                }
                DatePicker("Date", selection: $date, in: ...Date.now).padding(.horizontal)
            }
            .padding()
            .navigationTitle("Log weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        FoodLogger.logWeight(kg: WeightFormatter(units: units).toKg(value), date: date, context: context, health: app.health)
                        dismiss()
                    }
                    .disabled(value <= 0)
                }
            }
            .onAppear { value = (WeightFormatter(units: units).value(last) * 10).rounded() / 10 }
        }
    }
}
