import SwiftUI
import SwiftData
import PhotosUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @State private var step = 0
    @State private var draft = ProfileDraft()

    private let steps = 8
    @State private var connecting = false
    @State private var photoItem: PhotosPickerItem?
    @State private var pickingPhoto = false

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 {
                HStack {
                    Button { withAnimation(.snappy) { step -= 1 } } label: {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 36, height: 36)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Back")
                    ProgressView(value: Double(step), total: Double(steps))
                        .tint(Theme.accent)
                        .padding(.horizontal, 8)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }

            GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    content
                }
                .frame(minHeight: step == 0 ? geo.size.height - 100 : 0, alignment: .center)
                .padding(.horizontal, 24)
                .padding(.top, step == 0 ? 60 : 24)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .scrollDismissesKeyboard(.interactively)
            }

            Group {
                if step == 2 && draft.fromHealth.isEmpty {
                    Button("Not Now", action: next)
                        .font(.headline)
                        .frame(maxWidth: 520, minHeight: 50)
                } else {
                    Button(action: next) {
                        Text(buttonTitle).font(.headline).frame(maxWidth: 520).padding(.vertical, 8)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .background(
            LinearGradient(colors: [Theme.accent.opacity(0.18), Color(.systemGroupedBackground)], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
    }

    private var buttonTitle: String {
        switch step {
        case 0: "Get started"
        case steps - 1: "Start tracking"
        default: "Continue"
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 0: welcome
        case 1: nameStep
        case 2: healthStep
        case 3: goalStep
        case 4: bodyStep
        case 5: activityStep
        case 6: paceStep
        default: planStep
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 28) {
            BrandMark(size: 88, animated: true)
            VStack(alignment: .leading, spacing: 10) {
                Text("Dailyhale").font(.system(size: 52, weight: .heavy, design: .rounded))
                Text("Food, fitness, water and mind. In one place.")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 18) {
                feature("sparkles", "Log any meal", "Type it, say it or snap it.")
                feature("figure.strengthtraining.traditional", "Train with a plan", "Gym, yoga and home workouts.")
                feature("drop.fill", "Water and mind", "Hydration, breathing and mood.")
                feature("lock.fill", "Free and private", "No ads, no account, no subscription.")
            }
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            header("What should we call you?", "Optional. Only you can see it.")
            HStack {
                Spacer()
                Button { pickingPhoto = true } label: {
                    ZStack {
                        if let data = draft.photo, let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Image(systemName: "camera.fill")
                                .font(.title)
                                .foregroundStyle(Theme.accent)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Theme.accent.opacity(0.12))
                        }
                    }
                    .frame(width: 120, height: 120)
                    .clipShape(.circle)
                    .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 3))
                    .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(draft.photo == nil ? "Add a photo" : "Change photo")
                .photosPicker(isPresented: $pickingPhoto, selection: $photoItem, matching: .images)
                Spacer()
            }
            TextField("First name", text: $draft.name)
                .font(.title2.weight(.semibold))
                .textContentType(.givenName)
                .submitLabel(.continue)
                .padding()
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    }
        .onChange(of: photoItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                draft.photo = image.thumbnailData(maxSide: 400)
            }
        }
    }

    private var healthStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            header("Use your Health details?", "We'll suggest a plan from your height, weight, age and steps.")
            HStack {
                Spacer()
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 80))
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(Theme.accent)
                Spacer()
            }
            .padding(.vertical, 8)
            if draft.fromHealth.isEmpty {
                VStack(spacing: 12) {
                    Button {
                        Task { await connectHealth() }
                    } label: {
                        HStack {
                            if connecting { ProgressView().tint(.white) }
                            Text("Connect Apple Health").font(.headline)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                    .disabled(!app.health.isAvailable || connecting)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Connected", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Theme.accent)
                    ForEach(draft.fromHealth.sorted(), id: \.self) { item in
                        Label(item, systemImage: "heart.fill").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if draft.fromHealth.count < 3 {
                        Text("Anything Health didn't have, you can enter on the next screens.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .card(glass: true)
            }
        }
    }

    private func connectHealth() async {
        connecting = true
        defer { connecting = false }
        guard await app.health.requestAuthorization() else { return }
        draft.syncHealth = true
        let s = await app.health.profileSuggestion()
        var found: [String] = []
        if let h = s.heightCm, h > 100 { draft.heightCm = h; found.append("Height") }
        if let w = s.weightKg, w > 30 { draft.weightKg = w; found.append("Weight") }
        if let b = s.birthDate { draft.birthDate = b; found.append("Age") }
        if let sex = s.sex { draft.sex = sex; found.append("Sex") }
        if let steps = s.averageSteps {
            draft.activity = switch steps {
            case ..<5000: .sedentary
            case ..<7500: .light
            case ..<10000: .moderate
            case ..<12500: .active
            default: .athlete
            }
            draft.suggestedActivity = draft.activity
            found.append("Activity from \(Int(steps).formatted()) average daily steps")
        }
        if s.heightCm != nil && s.weightKg != nil { draft.applyGoalSuggestion() }
        draft.fromHealth = Set(found.isEmpty ? ["No details found in Health yet"] : found)
        Haptics.success()
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            header("What's your goal?", "You can change it later.")
            ForEach(GoalType.allCases) { goal in
                choice(selected: draft.goal == goal, symbol: goal.symbol, title: goal.title, detail: goalDetail(goal),
                       suggested: draft.suggestedGoal == goal) {
                    draft.goal = goal
                }
            }
        }
    }

    private func goalDetail(_ goal: GoalType) -> String {
        switch goal {
        case .lose: "Lose fat steadily while keeping muscle"
        case .maintain: "Eat well and stay where you are"
        case .gain: "Gain lean mass with a small surplus"
        }
    }

    private var bodyStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            header("About you", draft.fromHealth.contains("Weight") ? "From Apple Health." : "Used to calculate your daily target.")
            Picker("Units", selection: $draft.units) {
                Text("Metric").tag(UnitSystem.metric)
                Text("Imperial").tag(UnitSystem.imperial)
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 8) {
                Text("Sex").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Picker("Sex", selection: $draft.sex) {
                    ForEach(BiologicalSex.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            DatePicker("Birthday", selection: $draft.birthDate,
                       in: Calendar.current.date(byAdding: .year, value: -100, to: .now)!...Calendar.current.date(byAdding: .year, value: -13, to: .now)!,
                       displayedComponents: .date)
                .font(.headline)

            measurement(title: "Height", value: $draft.heightDisplay, unit: draft.units == .metric ? "cm" : "in",
                        range: draft.units == .metric ? 120...230 : 47...90)
            measurement(title: "Current weight", value: $draft.weightDisplay, unit: draft.units == .metric ? "kg" : "lb",
                        range: draft.units == .metric ? 35...250 : 77...550)
        }
    }

    private func measurement(title: String, value: Binding<Double>, unit: String, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField("0", value: value, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .font(Theme.number(36, weight: .bold))
                    .fixedSize()
                Text(unit).font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if unit == "in" {
                    let total = Int(value.wrappedValue.rounded())
                    Text("\(total / 12) ft \(total % 12) in")
                        .font(.headline).foregroundStyle(Theme.accent)
                }
            }
            Slider(value: value, in: range, step: unit == "kg" || unit == "lb" ? 0.5 : 1)
        }
        .card(glass: true)
    }

    private var activityStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            header("How active are you?", "Not counting workouts.")
            ForEach(ActivityLevel.allCases) { level in
                choice(selected: draft.activity == level, symbol: activitySymbol(level), title: level.title, detail: level.detail,
                       suggested: draft.suggestedActivity == level) {
                    draft.activity = level
                }
            }
        }
    }

    private func activitySymbol(_ level: ActivityLevel) -> String {
        switch level {
        case .sedentary: "chair.lounge.fill"
        case .light: "figure.walk"
        case .moderate: "figure.run"
        case .active: "figure.highintensity.intervaltraining"
        case .athlete: "trophy.fill"
        }
    }

    @ViewBuilder private var paceStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            if draft.goal == .maintain {
                header("Macro style", "")
            } else {
                header(draft.goal == .lose ? "Target and pace" : "Target weight", "")
                measurement(title: "Goal weight", value: $draft.goalWeightDisplay, unit: draft.units == .metric ? "kg" : "lb",
                            range: draft.units == .metric ? 35...250 : 77...550)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Weekly pace").font(.headline)
                        Spacer()
                        Text("\(WeightFormatter(units: draft.units).string(draft.weightKg * draft.pacePercent / 100, decimals: 2)) / week")
                            .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.accent)
                    }
                    Slider(value: $draft.pacePercent, in: 0.25...1.0, step: 0.05)
                    Text(paceLabel).font(.caption).foregroundStyle(.secondary)
                }
                .card(glass: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Macro style").font(.headline)
                Picker("Macros", selection: $draft.macroPreset) {
                    ForEach(MacroPreset.allCases.filter { $0 != .custom }) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var paceLabel: String {
        switch draft.pacePercent {
        case ..<0.4: "Gentle, easiest to sustain"
        case ..<0.75: "Recommended, steady progress"
        default: "Aggressive, expect more hunger"
        }
    }

    private var planStep: some View {
        let plan = draft.previewPlan
        let eta = NutritionMath.goalETA(currentKg: draft.weightKg, goalKg: draft.goalWeightKg, pacePercent: draft.pacePercent)
        return VStack(alignment: .leading, spacing: 20) {
            header("Your plan", "It adapts as your weight changes.")
            VStack(spacing: 6) {
                Text(plan.calories.kcalText).font(Theme.number(64, weight: .heavy)).foregroundStyle(Theme.calorieGradient)
                Text("calories per day").font(.headline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .card(padding: 24, glass: true)

            HStack(spacing: 12) {
                planMacro("Protein", plan.macros.protein, Theme.protein)
                planMacro("Carbs", plan.macros.carbs, Theme.carbs)
                planMacro("Fat", plan.macros.fat, Theme.fat)
            }
            VStack(alignment: .leading, spacing: 10) {
                LabeledContent("Maintenance (estimated)", value: "\(plan.maintenance.kcalText) kcal")
                LabeledContent("Basal metabolic rate", value: "\(plan.bmr.kcalText) kcal")
                if draft.goal != .maintain, let eta {
                    LabeledContent("Reach \(WeightFormatter(units: draft.units).string(draft.goalWeightKg))",
                                   value: eta.formatted(.dateTime.month(.wide).year()))
                }
            }
            .font(.subheadline)
            .card(glass: true)

            if app.health.isAvailable && draft.fromHealth.isEmpty {
                Toggle(isOn: $draft.syncHealth) {
                    Label("Sync with Apple Health", systemImage: "heart.fill")
                }
                .tint(Theme.accent)
                .card(glass: true)
            }
            Text("Not medical advice. Check with your doctor before big changes.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func planMacro(_ title: String, _ grams: Double, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(Int(grams)) g").font(Theme.number(22, weight: .bold))
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(color.opacity(0.12), in: .rect(cornerRadius: 18))
    }

    // MARK: Building blocks

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.largeTitle.weight(.bold))
            if !subtitle.isEmpty { Text(subtitle).font(.body).foregroundStyle(.secondary) }
        }
    }

    private func choice(selected: Bool, symbol: String, title: String, detail: String, suggested: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
            Haptics.tap()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(selected ? .white : Theme.accent)
                    .frame(width: 48, height: 48)
                    .background(selected ? AnyShapeStyle(Theme.accent.gradient) : AnyShapeStyle(Theme.accent.opacity(0.12)), in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).font(.headline)
                        if suggested {
                            Text("Suggested").font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Theme.accent.opacity(0.15), in: .capsule)
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Theme.accent : Color.secondary.opacity(0.4))
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22).strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func next() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if step == 3, draft.goal == .maintain { draft.goalWeightKg = draft.weightKg }
        if step < steps - 1 {
            withAnimation(.snappy) { step += 1 }
            return
        }
        finish()
    }

    private func finish() {
        let profile = context.profile()
        draft.apply(to: profile)
        profile.onboarded = true
        context.insert(WeightEntry(kg: draft.weightKg))
        try? context.save()
        SharedStore.defaults.set(draft.syncHealth, forKey: "syncHealth")
        if draft.syncHealth && draft.fromHealth.isEmpty { Task { await app.health.requestAuthorization() } }
        Haptics.success()
    }
}

/// Onboarding inputs, stored metric internally.
struct ProfileDraft {
    var fromHealth: Set<String> = []
    var suggestedGoal: GoalType?
    var suggestedActivity: ActivityLevel?
    var name = ""
    var photo: Data?
    var goal: GoalType = .lose
    var sex: BiologicalSex = .female
    var birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now)!
    var heightCm: Double = 168
    var weightKg: Double = 75
    var goalWeightKg: Double = 68
    var activity: ActivityLevel = .light
    var pacePercent: Double = 0.5
    var macroPreset: MacroPreset = .balanced
    var units: UnitSystem = Locale.current.measurementSystem == .us ? .imperial : .metric
    var syncHealth = true

    var heightDisplay: Double {
        get { units == .metric ? heightCm.rounded() : (heightCm / 2.54).rounded() }
        set { heightCm = units == .metric ? newValue : newValue * 2.54 }
    }
    var weightDisplay: Double {
        get { WeightFormatter(units: units).value(weightKg) }
        set { weightKg = WeightFormatter(units: units).toKg(newValue) }
    }
    var goalWeightDisplay: Double {
        get { WeightFormatter(units: units).value(goalWeightKg) }
        set { goalWeightKg = WeightFormatter(units: units).toKg(newValue) }
    }

    var age: Int { Calendar.current.dateComponents([.year], from: birthDate, to: .now).year ?? 30 }

    var previewPlan: DailyPlan {
        let bmr = NutritionMath.bmr(sex: sex, weightKg: weightKg, heightCm: heightCm, age: age)
        let tdee = NutritionMath.tdee(bmr: bmr, activity: activity)
        let calories = NutritionMath.dailyTarget(maintenance: tdee, goal: goal, pacePercent: pacePercent,
                                                 weightKg: weightKg, sex: sex, bmr: bmr)
        let macros = NutritionMath.macroTargets(calories: calories, split: macroPreset.split, weightKg: weightKg, goal: goal)
        return DailyPlan(bmr: bmr.rounded(), maintenance: tdee.rounded(), calories: calories, macros: macros,
                         waterMl: 2500, caffeineMg: 400, usingAdaptive: false)
    }

    /// Suggests a goal and target from BMI: lose above 25, gain below 18.5, otherwise maintain.
    mutating func applyGoalSuggestion() {
        let meters = heightCm / 100
        guard meters > 1 else { return }
        let bmi = weightKg / (meters * meters)
        switch bmi {
        case 25...:
            goal = .lose
            goalWeightKg = max(24.9 * meters * meters, weightKg * 0.9).rounded()
        case ..<18.5:
            goal = .gain
            goalWeightKg = (20 * meters * meters).rounded()
        default:
            goal = .maintain
            goalWeightKg = weightKg
        }
        suggestedGoal = goal
        pacePercent = 0.5
    }

    func apply(to profile: Profile) {
        profile.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.photo = photo
        profile.goal = goal
        profile.sex = sex
        profile.birthDate = birthDate
        profile.heightCm = heightCm
        profile.startWeightKg = weightKg
        profile.goalWeightKg = goal == .maintain ? weightKg : goalWeightKg
        profile.activity = activity
        profile.pacePercent = pacePercent
        profile.macroPreset = macroPreset
        profile.units = units
        profile.syncHealth = syncHealth
        profile.waterGoalMl = (weightKg * 33).rounded(to: 250)
    }
}

extension Double {
    func rounded(to step: Double) -> Double { (self / step).rounded() * step }
}
