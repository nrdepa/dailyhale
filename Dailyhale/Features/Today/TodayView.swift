import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var profiles: [Profile]
    @State private var showCalendar = false
    /// Top safe area. On iPhone Duo's open screen the status bar sits in the side column, so this is near zero.
    @State private var topInset: CGFloat = 50

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    header
                    WeekStrip(selected: $app.selectedDate)
                    DayContent(date: app.selectedDate, wide: sizeClass == .regular)
                    if UIDevice.current.userInterfaceIdiom != .pad { moreLinks }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
                .frame(maxWidth: sizeClass == .regular ? 1100 : .infinity)
                .frame(maxWidth: .infinity)
            }
            .contentMargins(.bottom, 84, for: .scrollContent)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
            .background { TodayBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .task { await app.health.refreshToday() }
        }
    }

    /// Grouped rows to Trends and Coach (these are sidebar tabs on iPad and the unfolded iPhone Duo).
    private var moreLinks: some View {
        VStack(spacing: 0) {
            NavigationLink { InsightsView(embedded: true) } label: {
                linkRow("Trends", detail: nil, symbol: "chart.line.uptrend.xyaxis", color: Theme.accent)
            }
            .tint(.primary)
            Divider().padding(.leading, 60)
            NavigationLink { CoachView(embedded: true) } label: {
                linkRow("Coach", detail: nil, symbol: "sparkles", color: Theme.accent)
            }
            .tint(.primary)
        }
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
    }

    private func linkRow(_ title: String, detail: String?, symbol: String, color: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color.gradient, in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }

    /// Health-style header: date caption, large title, and the profile avatar the welcome animation lands on.
    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Calendar.current.isDateInToday(app.selectedDate) ? "Today" : app.selectedDate.dayTitle)
                    .font(.largeTitle.bold())
                    .contentTransition(.opacity)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { showCalendar = true } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 38, height: 38)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Choose day")
            .popover(isPresented: $showCalendar, arrowEdge: .top) {
                DatePicker("Day", selection: Bindable(app).selectedDate, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .frame(width: 320)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        Button("Today") { app.selectedDate = .now; showCalendar = false }
                            .font(.subheadline.weight(.semibold))
                            .padding([.top, .trailing], 18)
                            .opacity(Calendar.current.isDateInToday(app.selectedDate) ? 0 : 1)
                    }
                    .presentationCompactAdaptation(.sheet)
                    .presentationDetents([.height(440)])
                    .onChange(of: app.selectedDate) { showCalendar = false }
            }
            Button { app.showProfile = true } label: {
                AvatarView(profile: profiles.first, size: 38)
                    .opacity(app.showWelcome ? 0 : 1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { app.avatarFrame = $0 }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile and settings")
        }
        // Match the breathing room a large title gets under a status bar when there's no status bar above us.
        .padding(.top, topInset < 24 ? 28 : 8)
    }
}

/// Full-bleed warm gradient behind the top of Today. It runs under the status bar and the iPhone Duo's sensor
/// column, the way Apple Music's backgrounds fill the whole display.
struct TodayBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.6, 0.45], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ], colors: scheme == .dark ? [
                // Dark: carmine only. Amber over black reads as brown.
                Theme.calories.opacity(0.24), Theme.caloriesEnd.opacity(0.16), Theme.calories.opacity(0.10),
                Theme.calories.opacity(0.07), Theme.caloriesEnd.opacity(0.04), .clear,
                .clear, .clear, .clear,
            ] : [
                Theme.calories.opacity(0.22), Theme.caloriesEnd.opacity(0.18), Theme.carbs.opacity(0.16),
                Theme.caloriesEnd.opacity(0.12), Theme.calories.opacity(0.08), Theme.carbs.opacity(0.06),
                .clear, .clear, .clear,
            ])
            .frame(height: 420)
        }
        .ignoresSafeArea()
    }
}

/// Everything for one day. A separate view so the @Query can be bound to the date.
private struct DayContent: View {
    let date: Date
    let wide: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var entries: [FoodEntry]
    @Query private var water: [WaterEntry]
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    init(date: Date, wide: Bool) {
        self.date = date
        self.wide = wide
        let start = Calendar.current.startOfDay(for: date)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end }, sort: \.date)
        _water = Query(filter: #Predicate<WaterEntry> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    private var profile: Profile? { profiles.first }

    private var summary: DaySummary {
        let plan = profile?.plan(currentWeightKg: weights.first?.kg) ?? .fallback
        let eaten = entries.reduce(Nutrients.zero) { $0 + $1.nutrients }
        let waterMl = water.reduce(0) { $0 + $1.ml } + entries.reduce(0) { $0 + $1.waterMl }
        let caffeine = water.reduce(0) { $0 + $1.caffeineMg } + eaten.caffeineMg
        let exercise = (profile?.addExerciseCalories ?? false) && Calendar.current.isDateInToday(date) ? app.health.todayActiveKcal : 0
        return DaySummary(date: date, eaten: eaten, waterMl: waterMl, caffeineMg: caffeine, plan: plan, exerciseKcal: exercise)
    }

    var body: some View {
        let summary = summary
        if wide {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    CalorieHeroCard(summary: summary)
                    MacroCard(summary: summary)
                    HydrationCard(summary: summary, date: date)
                    FastingCard()
                }
                .frame(maxWidth: 420)
                VStack(spacing: 12) {
                    meals
                    InsightCard(summary: summary, entries: entries)
                }
            }
        } else {
            VStack(spacing: 12) {
                CalorieHeroCard(summary: summary)
                MacroCard(summary: summary)
                meals
                HydrationCard(summary: summary, date: date)
                FastingCard()
                InsightCard(summary: summary, entries: entries)
            }
        }
    }

    private var meals: some View {
        VStack(spacing: 12) {
            ForEach(MealSlot.allCases) { slot in
                MealSection(slot: slot, entries: entries.filter { $0.meal == slot })
            }
        }
    }
}

// MARK: - Week strip

struct WeekStrip: View {
    @Binding var selected: Date
    private let cal = Calendar.current

    private var days: [Date] {
        let today = cal.startOfDay(for: .now)
        return (-6...0).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(days, id: \.self) { day in
                let isSelected = cal.isDate(day, inSameDayAs: selected)
                Button {
                    withAnimation(.snappy) { selected = day }
                    Haptics.tap()
                } label: {
                    VStack(spacing: 4) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                        Text(day.formatted(.dateTime.day()))
                            .font(Theme.number(17, weight: .semibold))
                            .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 16).fill(Theme.accent.gradient)
                        } else if cal.isDateInToday(day) {
                            RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1.5)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.dayTitle)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Calories

struct CalorieHeroCard: View {
    var summary: DaySummary

    var body: some View {
        HStack(spacing: 20) {
            ZStack {
                ProgressRing(progress: summary.progress, lineWidth: 16, style: Theme.calorieGradient)
                VStack(spacing: 0) {
                    Text(abs(summary.remaining).kcalText)
                        .font(Theme.number(34, weight: .heavy))
                        .contentTransition(.numericText(value: summary.remaining))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(summary.remaining >= 0 ? "kcal left" : "kcal over")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(summary.remaining >= 0 ? Color.secondary : Theme.accent)
                }
                .padding(18)
            }
            .frame(width: 150, height: 150)

            VStack(alignment: .leading, spacing: 14) {
                stat("Eaten", summary.eaten.kcal, symbol: "fork.knife", color: Theme.calories)
                stat("Budget", summary.budget, symbol: "target", color: Theme.accent)
                if summary.exerciseKcal > 0 {
                    stat("Active", summary.exerciseKcal, symbol: "flame.fill", color: Theme.accent)
                } else {
                    stat("Maintenance", summary.plan.maintenance, symbol: "scalemass", color: .secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .card(padding: 20)
        .animation(.snappy, value: summary.eaten.kcal)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ title: String, _ value: Double, symbol: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value.kcalText).font(Theme.number(19, weight: .semibold))
                    .contentTransition(.numericText(value: value))
            }
        }
    }
}

struct MacroCard: View {
    var summary: DaySummary

    var body: some View {
        HStack(spacing: 14) {
            MacroBar(title: "Protein", value: summary.eaten.protein, target: summary.plan.macros.protein, color: Theme.protein)
            MacroBar(title: "Carbs", value: summary.eaten.carbs, target: summary.plan.macros.carbs, color: Theme.carbs)
            MacroBar(title: "Fat", value: summary.eaten.fat, target: summary.plan.macros.fat, color: Theme.fat)
        }
        .card()
    }
}

// MARK: - Meals

struct MealSection: View {
    var slot: MealSlot
    var entries: [FoodEntry]
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var editing: FoodEntry?

    private var total: Double { entries.reduce(0) { $0 + $1.kcal } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label {
                    Text(slot.title)
                } icon: {
                    Image(systemName: slot.symbol).foregroundStyle(slotColor)
                }
                .font(.headline)
                Spacer()
                if total > 0 {
                    Text("\(total.kcalText) kcal").font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Button {
                    app.openComposer(meal: slot)
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Add to \(slot.title)")
            }

            if !entries.isEmpty {
                ForEach(entries) { entry in
                    Button { editing = entry } label: { EntryRow(entry: entry) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit", systemImage: "pencil") { editing = entry }
                            Button("Log again", systemImage: "arrow.clockwise") { duplicate(entry) }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                withAnimation { FoodLogger.delete(entry, context: context, health: app.health) }
                            }
                        }
                    if entry.id != entries.last?.id { Divider() }
                }
            }
        }
        .card()
        .sheet(item: $editing) { EntryEditor(entry: $0) }
    }

    private var slotColor: Color { .secondary }

    private func duplicate(_ entry: FoodEntry) {
        let copy = FoodEntry(date: app.logDate, meal: entry.meal, name: entry.name, detail: entry.detail, grams: entry.grams,
                             nutrients: entry.nutrients, waterMl: entry.waterMl, source: entry.source,
                             isEstimate: entry.isEstimate, foodRef: entry.foodRef, ingredients: entry.ingredients)
        context.insert(copy)
        try? context.save()
        Haptics.success()
    }
}

struct EntryRow: View {
    var entry: FoodEntry

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name).font(.body.weight(.medium)).lineLimit(1)
                    if entry.isEstimate {
                        Image(systemName: "sparkles").font(.caption2).foregroundStyle(Theme.accent)
                            .accessibilityLabel("Estimate")
                    }
                }
                // Show macros only when they fit on the same line as the amount.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if !entry.detail.isEmpty { Text(entry.detail).lineLimit(1).fixedSize() }
                        MacroChips(nutrients: entry.nutrients, compact: true).fixedSize()
                    }
                    Text(entry.detail.isEmpty ? "P \(Int(entry.protein))g · C \(Int(entry.carbs))g · F \(Int(entry.fat))g" : entry.detail)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(entry.kcal.kcalText).font(Theme.number(17, weight: .semibold))
        }
        .contentShape(.rect)
        .padding(.vertical, 2)
    }

    @ViewBuilder private var thumbnail: some View {
        if let data = entry.photo, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 10))
        } else {
            Image(systemName: symbol)
                .font(.callout)
                .foregroundStyle(Theme.accent)
                .frame(width: 40, height: 40)
                .background(Theme.accent.opacity(0.12), in: .rect(cornerRadius: 10))
        }
    }

    private var symbol: String {
        switch entry.source {
        case .barcode: "barcode"
        case .photo: "camera.fill"
        case .label: "doc.text.viewfinder"
        case .ai: "sparkles"
        case .quickAdd: "bolt.fill"
        case .pantry: "clock.arrow.circlepath"
        default: "leaf.fill"
        }
    }
}

// MARK: - Hydration

struct HydrationCard: View {
    var summary: DaySummary
    var date: Date
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]

    private var progress: Double { min(summary.waterMl / max(summary.plan.waterMl, 1), 1) }
    private var cup: Double { profiles.first?.cupSizeMl ?? 250 }

    var body: some View {
        HStack(spacing: 14) {
            Button { app.selectedTab = .water } label: {
                HStack(spacing: 14) {
                    ZStack {
                        ProgressRing(progress: progress, lineWidth: 6, style: Theme.water.gradient)
                        Image(systemName: "drop.fill").font(.subheadline).foregroundStyle(Theme.water)
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Water").font(.headline).foregroundStyle(.primary)
                        Text(Volume.progress(summary.waterMl, of: summary.plan.waterMl))
                            .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                            .contentTransition(.numericText(value: summary.waterMl))
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens Water")
            Button {
                FoodLogger.addDrink(.water, volumeMl: cup, date: app.logDate, context: context, health: app.health)
            } label: {
                Label(Volume.text(cup), systemImage: "plus").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glass)
            .tint(Theme.water)
            .accessibilityLabel("Add \(Int(cup)) milliliters of water")
        }
        .card()
        .animation(.snappy, value: summary.waterMl)
    }
}
