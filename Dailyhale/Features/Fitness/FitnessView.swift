import SwiftUI
import SwiftData
import Charts

struct FitnessView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var plans: [PlanState]
    @Query private var profiles: [Profile]
    @Query(sort: \WorkoutLog.date, order: .reverse) private var logs: [WorkoutLog]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    @State private var session: PlanDay?
    @State private var editingToday: PlanDay?
    @State private var showPrograms = false
    @State private var showWeek = false
    @State private var showTemplate = false
    @State private var showSetup = false

    private var plan: PlanState? { plans.first }
    private var weightKg: Double { weights.first?.kg ?? profiles.first?.startWeightKg ?? 70 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if sizeClass == .regular {
                        EqualRow { todayCard } trailing: { weekCard }
                        EqualRow { activityCard } trailing: { planCard }
                    } else {
                        activityCard
                        todayCard
                        weekCard
                        planCard
                    }
                    quickStartCard
                    gymGuideCard
                    historyCard
                }
                .padding(.horizontal)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .contentMargins(.bottom, 84, for: .scrollContent)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Fitness")
            .profileToolbar()
            .navigationDestination(for: Equipment.self) { EquipmentView(equipment: $0) }
            .navigationDestination(for: Exercise.self) { ExerciseDetailView(exercise: $0) }
            .task { await app.health.refreshToday() }
            .fullScreenCover(item: $session) { day in
                WorkoutSessionView(day: day, weightKg: weightKg)
            }
            .sheet(item: $editingToday) { day in
                DayEditor(day: day, scopes: [.thisDay, .everyWeek(PlanState.weekdayIndex(.now))]) { edited, scope in
                    save(edited, scope: scope, date: .now)
                }
            }
            .sheet(isPresented: $showPrograms) { ProgramPicker() }
            .sheet(isPresented: $showSetup) { PlanSetupSheet() }
            .sheet(isPresented: $showWeek) { if let plan { WeekEditor(plan: plan) } }
            .sheet(isPresented: $showTemplate) { if let plan { TemplateEditor(plan: plan) } }
        }
    }

    // MARK: Activity

    private var activityCard: some View {
        let h = app.health
        return VStack(alignment: .leading, spacing: 14) {
            Text("Activity").font(.title3.bold())
            HStack(spacing: 10) {
                metric("Steps", h.todaySteps.formatted(.number.precision(.fractionLength(0))), "figure.walk", Theme.protein)
                metric("Move", "\(Int(h.todayActiveKcal)) kcal", "flame.fill", Theme.calories)
                metric("Exercise", "\(Int(h.todayExerciseMinutes)) min", "figure.run", Theme.carbs)
                metric("Distance", Volume.imperial ? (h.todayDistanceKm * 0.621371).formatted(.number.precision(.fractionLength(1))) + " mi" : h.todayDistanceKm.formatted(.number.precision(.fractionLength(1))) + " km", "location.fill", Theme.water)
            }
            if !h.weekSteps.isEmpty {
                Chart(h.weekSteps, id: \.0) { day, steps in
                    BarMark(x: .value("Day", day, unit: .day), y: .value("Steps", steps))
                        .foregroundStyle(Theme.accent.gradient)
                        .clipShape(.rect(cornerRadius: 4))
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                .chartYAxis(.hidden)
                .frame(height: 70)
            } else if !h.isAvailable || !SharedStore.defaults.bool(forKey: "syncHealth") {
                Text("Connect Apple Health in your profile.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .card(stretch: sizeClass == .regular)
    }

    private func metric(_ title: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(color)
            Text(value).font(Theme.number(16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Today

    @ViewBuilder private var todayCard: some View {
        if let plan {
            let day = plan.day(for: .now)
            let doneToday = logs.contains { Calendar.current.isDateInToday($0.date) }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Today's Workout").font(.title3.bold())
                    Spacer()
                    if !day.isRest {
                        Button("Adjust") { editingToday = day }.font(.subheadline.weight(.medium))
                    }
                }
                HStack(spacing: 14) {
                    Image(systemName: day.isRest ? "bed.double.fill" : day.kind.symbol)
                        .font(.title)
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .background((day.isRest ? Theme.fasting : Theme.calories).gradient, in: .rect(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(day.title).font(.headline)
                        if day.isRest {
                            Text("Rest day").font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text("\(day.exercises.count) exercises · \(day.minutes) min · about \(Int(day.estimatedKcal(weightKg: weightKg))) kcal")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                if !day.isRest && sizeClass == .regular {
                    VStack(spacing: 0) {
                        ForEach(day.exercises.prefix(4)) { item in
                            if let exercise = item.exercise {
                                HStack {
                                    Text(exercise.name).font(.subheadline)
                                    Spacer()
                                    Text("\(item.sets) × \(item.reps)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 7)
                                if item.id != day.exercises.prefix(4).last?.id { Divider() }
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                if !day.isRest {
                    Button {
                        session = day
                    } label: {
                        Label(doneToday ? "Do It Again" : "Start Workout", systemImage: "play.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.calories)
                } else {
                    Button { session = PlanDay(title: "Recovery Walk", kind: .walk, minutes: 20, exercises: [.init("brisk-walk", sets: 1, reps: "20 min")]) } label: {
                        Label("Start a Walk", systemImage: "figure.walk").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.glass)
                }
                if doneToday {
                    Label("Completed today", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
                }
            }
            .card(stretch: sizeClass == .regular)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Get a Plan").font(.title3.bold())
                Text("Tell us what equipment you have.").font(.subheadline).foregroundStyle(.secondary)
                Button { showSetup = true } label: {
                    Text("Build My Plan").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
            }
            .card(stretch: sizeClass == .regular)
        }
    }

    // MARK: Week

    @ViewBuilder private var weekCard: some View {
        if let plan {
            let dates = plan.weekDates(of: .now)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("This Week").font(.title3.bold())
                    Spacer()
                    Button("Rearrange") { showWeek = true }.font(.subheadline.weight(.medium))
                }
                ForEach(dates, id: \.self) { date in
                    let day = plan.day(for: date)
                    let done = logs.contains { Calendar.current.isDate($0.date, inSameDayAs: date) }
                    HStack(spacing: 12) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated)))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Calendar.current.isDateInToday(date) ? Theme.accent : .secondary)
                            .frame(width: 40, alignment: .leading)
                        Image(systemName: day.isRest ? "moon.zzz.fill" : day.kind.symbol)
                            .foregroundStyle(day.isRest ? Theme.accent : Theme.calories)
                            .frame(width: 24)
                        Text(day.title).font(.subheadline)
                        Spacer()
                        if done {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                        } else if !day.isRest {
                            Text("\(day.minutes) min").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card(stretch: sizeClass == .regular)
        }
    }

    // MARK: Plan

    @ViewBuilder private var planCard: some View {
        if let plan, let program = plan.program {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your Plan").font(.title3.bold())
                Text(program.name + (plan.isCustomized ? " (customized)" : "")).font(.headline)
                Text("\(program.trainingDays) days a week · " + (plan.equipment.isEmpty ? "Full gym"
                     : plan.equipment.compactMap(Equipment.init(rawValue:)).map(\.title).joined(separator: ", ")))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                HStack {
                    Button("Equipment") { showSetup = true }.buttonStyle(.glass)
                    Button("Customize") { showTemplate = true }.buttonStyle(.glass)
                    Button("All Plans") { showPrograms = true }.buttonStyle(.glass)
                }
                .font(.subheadline.weight(.medium))
            }
            .card(stretch: sizeClass == .regular)
        }
    }

    // MARK: Quick start

    private var quickStartCard: some View {
        let quick: [PlanDay] = [
            PlanDay(title: "Yoga Flow", kind: .yoga, minutes: 20, exercises: [.init("sun-salutation"), .init("warrior-two"), .init("tree-pose"), .init("childs-pose"), .init("savasana")]),
            PlanDay(title: "HIIT", kind: .hiit, minutes: 20, exercises: [.init("burpee"), .init("mountain-climber"), .init("kb-swing")]),
            PlanDay(title: "Pilates Core", kind: .pilates, minutes: 20, exercises: [.init("hundred"), .init("roll-up"), .init("plank"), .init("glute-bridge")]),
            PlanDay(title: "Mobility", kind: .mobility, minutes: 15, exercises: [.init("cat-cow"), .init("worlds-greatest"), .init("pigeon")]),
            PlanDay(title: "Treadmill Run", kind: .cardio, minutes: 30, exercises: [.init("treadmill-run")]),
            PlanDay(title: "Walk", kind: .walk, minutes: 30, exercises: [.init("brisk-walk")]),
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Quick Workouts").font(.title3.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(quick) { day in
                        Button { session = day } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: day.kind.symbol).font(.title2).foregroundStyle(.white)
                                Spacer(minLength: 0)
                                Text(day.title).font(.headline).foregroundStyle(.white)
                                Text("\(day.minutes) min").font(.caption).foregroundStyle(.white.opacity(0.85))
                            }
                            .padding(14)
                            .frame(width: 130, height: 130, alignment: .leading)
                            .background(gradient(for: day.kind), in: .rect(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start \(day.title), \(day.minutes) minutes")
                    }
                }
            }
            .shelf(inset: 16)
        }
        .padding(.vertical, 4)
    }

    /// Workout-app style: every tile shares the accent, so the type icon and title carry the meaning.
    private func gradient(for kind: WorkoutKind) -> LinearGradient {
        LinearGradient(colors: [Theme.caloriesEnd, Theme.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: Gym guide

    private var gymGuideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Gym Guide").font(.title3.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: sizeClass == .regular ? 5 : 3), spacing: 10) {
                ForEach(Equipment.allCases.filter { !ExerciseLibrary.exercises(for: $0).isEmpty }) { equipment in
                    NavigationLink(value: equipment) {
                        VStack(spacing: 8) {
                            Image(systemName: equipment.symbol).font(.title2).foregroundStyle(Theme.accent).frame(height: 30)
                            Text(equipment.title).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .background(Color(.tertiarySystemGroupedBackground), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card()
    }

    // MARK: History

    @ViewBuilder private var historyCard: some View {
        if !logs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("History").font(.title3.bold())
                ForEach(logs.prefix(6)) { log in
                    HStack(spacing: 12) {
                        Image(systemName: (WorkoutKind(rawValue: log.kindRaw) ?? .strength).symbol)
                            .foregroundStyle(Theme.calories)
                            .frame(width: 34, height: 34)
                            .background(Theme.calories.opacity(0.12), in: .circle)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(log.title).font(.body.weight(.medium))
                            Text(log.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(Int(log.minutes)) min").font(Theme.number(15, weight: .semibold))
                            Text("\(Int(log.kcal)) kcal").font(.caption).foregroundStyle(.secondary)
                        }
                        if log.savedToHealth {
                            Image(systemName: "heart.fill").font(.caption).foregroundStyle(Theme.accent).accessibilityLabel("Saved to Health")
                        }
                    }
                }
            }
            .card()
        }
    }

    private func save(_ day: PlanDay, scope: DayEditor.Scope, date: Date) {
        guard let plan else { return }
        switch scope {
        case .thisDay: plan.setDay(day, for: date)
        case .everyWeek(let weekday): plan.setTemplateDay(day, weekday: weekday)
        }
        try? context.save()
        Haptics.success()
    }
}

// MARK: - Gym guide screens

struct EquipmentView: View {
    let equipment: Equipment

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: equipment.symbol)
                        .font(.system(size: 40))
                        .foregroundStyle(Theme.accent)
                    Text(equipment.guide).font(.body)
                }
                .padding(.vertical, 6)
            } header: {
                Text("How to Use It")
            }
            Section("Exercises") {
                ForEach(ExerciseLibrary.exercises(for: equipment)) { exercise in
                    NavigationLink(value: exercise) { ExerciseRow(exercise: exercise) }
                }
            }
        }
        .navigationTitle(equipment.title)
    }
}

struct ExerciseRow: View {
    var exercise: Exercise

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: exercise.symbol)
                .foregroundStyle(Theme.accent)
                .frame(width: 32, height: 32)
                .background(Theme.accent.opacity(0.12), in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                Text("\(exercise.sets) × \(exercise.reps) · \(exercise.muscles)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

struct ExerciseDetailView: View {
    let exercise: Exercise

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: exercise.symbol)
                        .font(.system(size: 34))
                        .foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                        .background(Theme.calories.gradient, in: .rect(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(exercise.muscles).font(.subheadline.weight(.medium))
                        Text("\(exercise.kind.title) · \(exercise.equipment.title)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                LabeledContent("Sets", value: "\(exercise.sets)")
                LabeledContent("Reps", value: exercise.reps)
                if exercise.restSeconds > 0 { LabeledContent("Rest between sets", value: "\(exercise.restSeconds) s") }
            }
            Section("How to Do It") {
                ForEach(Array(exercise.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Theme.accent, in: .circle)
                        Text(step)
                    }
                    .padding(.vertical, 2)
                }
            }
            Section("Tip") {
                Label(exercise.tips, systemImage: "lightbulb.fill").symbolRenderingMode(.multicolor)
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
