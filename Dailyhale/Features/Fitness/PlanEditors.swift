import SwiftUI
import SwiftData

/// Edit one workout day. The scope decides whether the change applies to one date or to that weekday every week.
struct DayEditor: View {
    enum Scope: Hashable {
        case thisDay
        case everyWeek(Int)

        var title: String {
            switch self {
            case .thisDay: "Just This Day"
            case .everyWeek(let weekday): "Every \(Calendar(identifier: .gregorian).weekdaySymbols[(weekday + 1) % 7])"
            }
        }
    }

    @State var day: PlanDay
    var scopes: [Scope]
    var onSave: (PlanDay, Scope) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scope: Scope = .thisDay
    @State private var showPicker = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Workout name", text: $day.title)
                    Picker("Type", selection: $day.kind) {
                        ForEach(WorkoutKind.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    Stepper("Duration: \(day.minutes) min", value: $day.minutes, in: 0...180, step: 5)
                }
                Section {
                    ForEach($day.exercises) { $item in
                        if let exercise = item.exercise {
                            VStack(alignment: .leading, spacing: 8) {
                                ExerciseRow(exercise: exercise)
                                HStack {
                                    Stepper("\(item.sets) sets", value: $item.sets, in: 1...10).fixedSize()
                                    Spacer()
                                    TextField("Reps", text: $item.reps)
                                        .multilineTextAlignment(.trailing)
                                        .frame(maxWidth: 110)
                                        .textFieldStyle(.roundedBorder)
                                }
                                .font(.subheadline)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .onDelete { day.exercises.remove(atOffsets: $0) }
                    .onMove { day.exercises.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add Exercise", systemImage: "plus") { showPicker = true }
                } header: {
                    Text("Exercises")
                } footer: {
                    Text("Remove every exercise to make this a rest day.")
                }
                if scopes.count > 1 {
                    Section("Apply To") {
                        Picker("Apply to", selection: $scope) {
                            ForEach(scopes, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Edit Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        if day.isRest { day.minutes = 0 }
                        onSave(day, scope)
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePicker { picked in day.exercises.append(PlanExercise(picked.id)) }
            }
            .onAppear { scope = scopes.first ?? .thisDay }
        }
    }
}

/// Reorder or swap the days of the current week only.
struct WeekEditor: View {
    let plan: PlanState
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var days: [PlanDay] = []
    @State private var editingIndex: Int?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                        Button { editingIndex = index } label: {
                            HStack(spacing: 12) {
                                Text(weekdayName(index)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
                                Image(systemName: day.isRest ? "moon.zzz.fill" : day.kind.symbol)
                                    .foregroundStyle(day.isRest ? Theme.accent : Theme.calories).frame(width: 24)
                                Text(day.title).foregroundStyle(.primary)
                                Spacer()
                                if !day.isRest { Text("\(day.minutes) min").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .onMove { days.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Drag to move workouts to different days. Changes apply to this week only.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("This Week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        plan.setWeek(days, weekOf: .now)
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                }
            }
            .sheet(item: Binding(get: { editingIndex.map { IndexBox(index: $0) } }, set: { editingIndex = $0?.index })) { box in
                DayEditor(day: days[box.index], scopes: [.thisDay]) { edited, _ in days[box.index] = edited }
            }
            .onAppear { days = plan.weekDates(of: .now).map { plan.day(for: $0) } }
        }
    }

    private func weekdayName(_ index: Int) -> String {
        Calendar(identifier: .gregorian).shortWeekdaySymbols[(index + 1) % 7]
    }
}

private struct IndexBox: Identifiable { var index: Int; var id: Int { index } }

/// Customize the whole weekly plan going forward.
struct TemplateEditor: View {
    let plan: PlanState
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editingIndex: Int?
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(0..<7, id: \.self) { index in
                        let day = plan.template[index]
                        Button { editingIndex = index } label: {
                            HStack(spacing: 12) {
                                Text(Calendar(identifier: .gregorian).weekdaySymbols[(index + 1) % 7]).foregroundStyle(.primary)
                                Spacer()
                                Text(day.title).foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                        }
                    }
                } footer: {
                    Text("Changes here repeat every week from now on.")
                }
                if plan.isCustomized {
                    Section {
                        Button("Reset to Original Plan", role: .destructive) { confirmReset = true }
                    }
                }
            }
            .navigationTitle("Customize Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", role: .confirm) { dismiss() } }
            }
            .sheet(item: Binding(get: { editingIndex.map { IndexBox(index: $0) } }, set: { editingIndex = $0?.index })) { box in
                DayEditor(day: plan.template[box.index], scopes: [.everyWeek(box.index)]) { edited, _ in
                    plan.setTemplateDay(edited, weekday: box.index)
                    try? context.save()
                }
            }
            .confirmationDialog("Reset your plan?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset Plan", role: .destructive) {
                    plan.templateData = nil
                    try? context.save()
                }
            } message: {
                Text("Your weekly changes will be replaced by the original \(plan.program?.name ?? "plan").")
            }
        }
    }
}

struct ProgramPicker: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var plans: [PlanState]
    @Query private var profiles: [Profile]

    var body: some View {
        NavigationStack {
            List {
                ForEach(Programs.all) { program in
                    let recommended = Programs.recommended(for: profiles.first?.goal ?? .lose).id == program.id
                    Button {
                        if let plan = plans.first {
                            plan.programID = program.id
                            plan.templateData = nil
                            plan.overridesData = nil
                            plan.startDate = .now
                        } else {
                            context.insert(PlanState(programID: program.id))
                        }
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(program.name).font(.headline).foregroundStyle(.primary)
                                if recommended {
                                    Text("Recommended").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Theme.accent.opacity(0.15), in: .capsule).foregroundStyle(Theme.accent)
                                }
                                Spacer()
                                if plans.first?.programID == program.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                            }
                            Text(program.summary).font(.subheadline).foregroundStyle(.secondary)
                            Text("\(program.level) · \(program.trainingDays) days a week").font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .tint(.primary)
                }
            }
            .navigationTitle("Plans")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } } }
        }
    }
}

struct ExercisePicker: View {
    var onPick: (Exercise) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [Exercise] {
        query.isEmpty ? ExerciseLibrary.all : ExerciseLibrary.all.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.muscles.localizedCaseInsensitiveContains(query) || $0.equipment.title.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(WorkoutKind.allCases) { kind in
                    let items = filtered.filter { $0.kind == kind }
                    if !items.isEmpty {
                        Section(kind.title) {
                            ForEach(items) { exercise in
                                Button { onPick(exercise); dismiss() } label: { ExerciseRow(exercise: exercise).foregroundStyle(.primary) }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Exercises, muscles, equipment")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } } }
        }
    }
}

/// "What do you have?" Builds a plan from the user's equipment, goal and available days.
struct PlanSetupSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var plans: [PlanState]
    @Query private var profiles: [Profile]
    @State private var selected: Set<Equipment> = []
    @State private var days = 3

    private let choices: [Equipment] = [.dumbbell, .barbell, .bench, .cable, .machine, .smith, .kettlebell, .band, .pullUpBar,
                                        .treadmill, .bike, .rower, .elliptical]
    private var fullGym: Bool { Set(choices).isSubset(of: selected) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(get: { fullGym }, set: { selected = $0 ? Set(choices) : [] })) {
                        Label("Full Gym", systemImage: "building.2.fill")
                    }
                    .tint(Theme.accent)
                    ForEach(choices) { item in
                        Button {
                            if selected.contains(item) { selected.remove(item) } else { selected.insert(item) }
                        } label: {
                            HStack {
                                Label(item.title, systemImage: item.symbol).foregroundStyle(.primary)
                                Spacer()
                                if selected.contains(item) { Image(systemName: "checkmark").foregroundStyle(Theme.accent).fontWeight(.semibold) }
                            }
                        }
                        .tint(.primary)
                        .accessibilityAddTraits(selected.contains(item) ? .isSelected : [])
                    }
                } header: {
                    Text("What Do You Have?")
                } footer: {
                    Text("Bodyweight and a mat are always included.")
                }
                Section("Days per Week") {
                    Picker("Days", selection: $days) {
                        ForEach(2...6, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    let program = Programs.recommended(for: profiles.first?.goal ?? .lose, days: days, equipment: selected)
                    LabeledContent("Your Plan", value: program.name)
                }
            }
            .navigationTitle("Build Your Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Create", role: .confirm) { create() } }
            }
            .onAppear {
                if let plan = plans.first {
                    selected = plan.equipment.isEmpty ? Set(choices) : Set(plan.equipment.compactMap(Equipment.init(rawValue:)))
                    days = plan.daysPerWeek > 0 ? plan.daysPerWeek : (plan.program?.trainingDays ?? 3)
                } else {
                    selected = Set(choices)
                }
            }
        }
    }

    private func create() {
        let program = Programs.recommended(for: profiles.first?.goal ?? .lose, days: days, equipment: selected)
        let plan = plans.first ?? {
            let new = PlanState(programID: program.id)
            context.insert(new)
            return new
        }()
        plan.programID = program.id
        // An empty list means a full gym.
        plan.equipment = fullGym ? [] : selected.map(\.rawValue).sorted()
        plan.daysPerWeek = days
        plan.templateData = nil
        plan.overridesData = nil
        plan.startDate = .now
        try? context.save()
        Haptics.success()
        Task { await Reminders.refresh(context: context) }
        dismiss()
    }
}
