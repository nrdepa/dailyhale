import Foundation
import SwiftData

nonisolated struct PlanExercise: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var exerciseID: String
    var sets: Int
    var reps: String
    var restSeconds: Int

    init(_ exerciseID: String, sets: Int? = nil, reps: String? = nil) {
        let base = ExerciseLibrary.byID[exerciseID]
        self.exerciseID = exerciseID
        self.sets = sets ?? base?.sets ?? 3
        self.reps = reps ?? base?.reps ?? "10"
        self.restSeconds = base?.restSeconds ?? 60
    }

    var exercise: Exercise? { ExerciseLibrary.byID[exerciseID] }
}

nonisolated struct PlanDay: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var kind: WorkoutKind
    var minutes: Int
    var exercises: [PlanExercise]

    var isRest: Bool { exercises.isEmpty }

    static func rest(_ title: String = "Rest and Recover") -> PlanDay {
        PlanDay(title: title, kind: .walk, minutes: 0, exercises: [])
    }

    /// Calories estimated from MET values: MET x kg x hours, spread across the exercises.
    func estimatedKcal(weightKg: Double) -> Double {
        guard !exercises.isEmpty, minutes > 0 else { return 0 }
        let met = exercises.compactMap { $0.exercise?.met }.reduce(0, +) / Double(max(exercises.count, 1))
        return (met * weightKg * Double(minutes) / 60).rounded()
    }
}

nonisolated struct Program: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var summary: String
    var level: String
    var bestFor: [GoalType]
    /// Seven days, Monday first.
    var week: [PlanDay]

    var trainingDays: Int { week.filter { !$0.isRest }.count }
}

nonisolated enum Programs {
    static let all: [Program] = [
        Program(id: "full-body-3", name: "Full-Body Foundations", summary: "Three full-body gym sessions a week. Ideal if you're new to lifting.",
                level: "Beginner", bestFor: [.lose, .maintain, .gain], week: [
                    PlanDay(title: "Full Body A", kind: .strength, minutes: 50, exercises: [.init("worlds-greatest"), .init("goblet-squat"), .init("db-bench"), .init("lat-pulldown"), .init("rdl"), .init("plank")]),
                    .rest("Active Recovery Walk"),
                    PlanDay(title: "Full Body B", kind: .strength, minutes: 50, exercises: [.init("worlds-greatest"), .init("leg-press"), .init("db-shoulder-press"), .init("seated-cable-row"), .init("glute-bridge"), .init("plank")]),
                    .rest(),
                    PlanDay(title: "Full Body C", kind: .strength, minutes: 50, exercises: [.init("worlds-greatest"), .init("walking-lunge"), .init("push-up"), .init("db-row"), .init("leg-curl"), .init("face-pull")]),
                    PlanDay(title: "Yoga Flow", kind: .yoga, minutes: 25, exercises: [.init("sun-salutation"), .init("warrior-two"), .init("pigeon"), .init("savasana")]),
                    .rest(),
                ]),
        Program(id: "fat-loss-4", name: "Lean and Fit", summary: "Strength plus conditioning four days a week to lose fat and keep muscle.",
                level: "Intermediate", bestFor: [.lose], week: [
                    PlanDay(title: "Lower Body Strength", kind: .strength, minutes: 50, exercises: [.init("back-squat"), .init("rdl"), .init("walking-lunge"), .init("leg-curl"), .init("plank")]),
                    PlanDay(title: "Intervals", kind: .hiit, minutes: 30, exercises: [.init("bike-intervals"), .init("kb-swing"), .init("mountain-climber")]),
                    PlanDay(title: "Upper Body Strength", kind: .strength, minutes: 50, exercises: [.init("bench-press"), .init("barbell-row"), .init("db-shoulder-press"), .init("lat-pulldown"), .init("triceps-pushdown")]),
                    .rest("Rest and Walk"),
                    PlanDay(title: "Metabolic Circuit", kind: .hiit, minutes: 35, exercises: [.init("burpee"), .init("goblet-squat"), .init("push-up"), .init("kb-swing"), .init("rowing", sets: 1, reps: "10 min")]),
                    PlanDay(title: "Incline Walk and Mobility", kind: .cardio, minutes: 40, exercises: [.init("incline-walk"), .init("cat-cow"), .init("worlds-greatest")]),
                    .rest(),
                ]),
        Program(id: "ppl-6", name: "Push Pull Legs", summary: "A classic six-day split to build muscle and strength.",
                level: "Advanced", bestFor: [.gain, .maintain], week: [
                    PlanDay(title: "Push", kind: .strength, minutes: 60, exercises: [.init("bench-press"), .init("overhead-press"), .init("db-bench"), .init("lateral-raise"), .init("triceps-pushdown")]),
                    PlanDay(title: "Pull", kind: .strength, minutes: 60, exercises: [.init("deadlift"), .init("pull-up"), .init("barbell-row"), .init("face-pull"), .init("db-curl")]),
                    PlanDay(title: "Legs", kind: .strength, minutes: 60, exercises: [.init("back-squat"), .init("leg-press"), .init("rdl"), .init("leg-extension"), .init("leg-curl")]),
                    PlanDay(title: "Push", kind: .strength, minutes: 55, exercises: [.init("db-shoulder-press"), .init("chest-press-machine"), .init("push-up"), .init("lateral-raise"), .init("triceps-pushdown")]),
                    PlanDay(title: "Pull", kind: .strength, minutes: 55, exercises: [.init("lat-pulldown"), .init("seated-cable-row"), .init("db-row"), .init("band-pull-apart"), .init("db-curl")]),
                    PlanDay(title: "Legs", kind: .strength, minutes: 55, exercises: [.init("smith-squat"), .init("hip-thrust"), .init("walking-lunge"), .init("leg-curl"), .init("plank")]),
                    .rest(),
                ]),
        Program(id: "home-3", name: "Home and Bodyweight", summary: "No gym needed. Three short sessions with a mat and a band.",
                level: "Beginner", bestFor: [.lose, .maintain], week: [
                    PlanDay(title: "Bodyweight Strength", kind: .strength, minutes: 30, exercises: [.init("push-up"), .init("glute-bridge"), .init("band-pull-apart"), .init("plank"), .init("mountain-climber")]),
                    .rest("Brisk Walk"),
                    PlanDay(title: "Cardio Circuit", kind: .hiit, minutes: 25, exercises: [.init("burpee"), .init("mountain-climber"), .init("glute-bridge")]),
                    .rest(),
                    PlanDay(title: "Strength and Core", kind: .strength, minutes: 30, exercises: [.init("push-up"), .init("glute-bridge"), .init("hundred"), .init("plank")]),
                    PlanDay(title: "Yoga Flow", kind: .yoga, minutes: 25, exercises: [.init("sun-salutation"), .init("tree-pose"), .init("cobra"), .init("savasana")]),
                    .rest(),
                ]),
        Program(id: "yoga-daily", name: "Daily Yoga and Mobility", summary: "Gentle daily practice for flexibility, balance and calm.",
                level: "All levels", bestFor: [.maintain, .lose], week: (0..<7).map { day in
                    day == 6 ? PlanDay(title: "Restorative", kind: .yoga, minutes: 15, exercises: [.init("childs-pose"), .init("cat-cow"), .init("savasana")])
                             : PlanDay(title: day % 2 == 0 ? "Sun Flow" : "Balance and Hips", kind: .yoga, minutes: 25,
                                       exercises: day % 2 == 0 ? [.init("sun-salutation"), .init("downward-dog"), .init("warrior-two"), .init("savasana")]
                                                              : [.init("cat-cow"), .init("tree-pose"), .init("pigeon"), .init("hundred"), .init("savasana")])
                }),
    ]

    /// Picks a program from goal, days per week and equipment.
    static func recommended(for goal: GoalType, days: Int, equipment: Set<Equipment>) -> Program {
        let gym: Set<Equipment> = [.barbell, .cable, .machine, .smith, .dumbbell]
        let hasGym = !equipment.isDisjoint(with: gym)
        if !hasGym { return all.first { $0.id == "home-3" }! }
        switch days {
        case ...3: return all.first { $0.id == "full-body-3" }!
        case 4: return goal == .gain ? all.first { $0.id == "ppl-6" }! : all.first { $0.id == "fat-loss-4" }!
        default: return goal == .lose ? all.first { $0.id == "fat-loss-4" }! : all.first { $0.id == "ppl-6" }!
        }
    }

    static func recommended(for goal: GoalType) -> Program {
        switch goal {
        case .lose: all[1]
        case .gain: all[2]
        case .maintain: all[0]
        }
    }
}

extension PlanState {
    static let dayKey: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var program: Program? { Programs.all.first { $0.id == programID } }

    var availableEquipment: Set<Equipment> {
        equipment.isEmpty ? Set(Equipment.allCases) : Set(equipment.compactMap(Equipment.init(rawValue:)))
    }

    /// The program's week with every exercise swapped for one the user's equipment allows.
    var adaptedProgramWeek: [PlanDay] {
        let have = availableEquipment
        return (program?.week ?? Array(repeating: .rest(), count: 7)).map { day in
            guard !day.isRest else { return day }
            var seen = Set<String>()
            var adapted = day
            adapted.exercises = day.exercises.compactMap { item in
                guard let swap = ExerciseLibrary.substitute(item.exerciseID, available: have), seen.insert(swap).inserted else { return nil }
                if swap == item.exerciseID { return item }
                return PlanExercise(swap)
            }
            return adapted.exercises.isEmpty ? .rest() : adapted
        }
    }

    var template: [PlanDay] {
        get {
            if let templateData, let week = try? JSONDecoder().decode([PlanDay].self, from: templateData), week.count == 7 { return week }
            return adaptedProgramWeek
        }
        set { templateData = try? JSONEncoder().encode(newValue) }
    }

    var overrides: [String: PlanDay] {
        get { overridesData.flatMap { try? JSONDecoder().decode([String: PlanDay].self, from: $0) } ?? [:] }
        set { overridesData = try? JSONEncoder().encode(newValue) }
    }

    /// Index 0 = Monday.
    static func weekdayIndex(_ date: Date) -> Int {
        (Calendar(identifier: .gregorian).component(.weekday, from: date) + 5) % 7
    }

    func day(for date: Date) -> PlanDay {
        overrides[Self.dayKey.string(from: date)] ?? template[Self.weekdayIndex(date)]
    }

    var isCustomized: Bool { templateData != nil }

    func setDay(_ day: PlanDay, for date: Date) {
        var all = overrides
        all[Self.dayKey.string(from: date)] = day
        overrides = all
    }

    func setTemplateDay(_ day: PlanDay, weekday: Int) {
        var week = template
        week[weekday] = day
        template = week
        // A plan-wide edit replaces any single-day change for that weekday from today on.
        var all = overrides
        for (key, _) in all {
            if let date = Self.dayKey.date(from: key), date >= Calendar.current.startOfDay(for: .now), Self.weekdayIndex(date) == weekday {
                all[key] = nil
            }
        }
        overrides = all
    }

    /// Rearranges the current week (Monday...Sunday) as single-day changes.
    func setWeek(_ days: [PlanDay], weekOf date: Date) {
        let cal = Calendar(identifier: .gregorian)
        let monday = cal.date(byAdding: .day, value: -Self.weekdayIndex(date), to: cal.startOfDay(for: date))!
        var all = overrides
        for (i, day) in days.enumerated() {
            let d = cal.date(byAdding: .day, value: i, to: monday)!
            all[Self.dayKey.string(from: d)] = day
        }
        overrides = all
    }

    func weekDates(of date: Date) -> [Date] {
        let cal = Calendar(identifier: .gregorian)
        let monday = cal.date(byAdding: .day, value: -Self.weekdayIndex(date), to: cal.startOfDay(for: date))!
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }
}
