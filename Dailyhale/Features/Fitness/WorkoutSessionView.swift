import SwiftUI
import SwiftData

private struct SetRecord: Codable, Hashable {
    var done = false
    var reps = ""
    var weight = ""
}

private struct LoggedExercise: Codable {
    var exerciseID: String
    var sets: [SetRecord]
}

/// A live workout: elapsed time, set tracking, rest timer, then a summary saved to Dailyhale and Apple Health.
struct WorkoutSessionView: View {
    let day: PlanDay
    let weightKg: Double

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date.now
    @State private var records: [[SetRecord]] = []
    @State private var restEnds: Date?
    @State private var showSummary = false
    @State private var expanded: String?

    private var completedSets: Int { records.flatMap { $0 }.filter(\.done).count }
    private var totalSets: Int { records.flatMap { $0 }.count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TimelineView(.periodic(from: start, by: 1)) { timeline in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Elapsed").font(.caption).foregroundStyle(.secondary)
                                Text(elapsed(timeline.date)).font(Theme.number(40, weight: .heavy)).foregroundStyle(Theme.calories)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Sets").font(.caption).foregroundStyle(.secondary)
                                Text("\(completedSets)/\(totalSets)").font(Theme.number(24, weight: .bold))
                            }
                        }
                    }
                    if let restEnds {
                        TimelineView(.periodic(from: .now, by: 1)) { timeline in
                            let left = max(0, Int(restEnds.timeIntervalSince(timeline.date)))
                            HStack {
                                Label(left > 0 ? "Rest \(left / 60):\(String(format: "%02d", left % 60))" : "Rest done. Next set!",
                                      systemImage: left > 0 ? "timer" : "bell.fill")
                                    .font(.headline)
                                    .foregroundStyle(left > 0 ? Theme.water : Theme.accent)
                                Spacer()
                                Button("Skip") { self.restEnds = nil }.buttonStyle(.glass)
                            }
                        }
                    }
                }

                ForEach(Array(day.exercises.enumerated()), id: \.element.id) { index, item in
                    if let exercise = item.exercise, records.indices.contains(index) {
                        Section {
                            Button {
                                withAnimation { expanded = expanded == exercise.id ? nil : exercise.id }
                            } label: {
                                HStack {
                                    ExerciseRow(exercise: exercise).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: expanded == exercise.id ? "chevron.up" : "info.circle").foregroundStyle(Theme.accent)
                                }
                            }
                            if expanded == exercise.id {
                                ForEach(Array(exercise.steps.enumerated()), id: \.offset) { n, step in
                                    Text("\(n + 1). \(step)").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            ForEach(records[index].indices, id: \.self) { setIndex in
                                HStack(spacing: 12) {
                                    Button {
                                        records[index][setIndex].done.toggle()
                                        if records[index][setIndex].done {
                                            Haptics.success()
                                            if item.restSeconds > 0 { restEnds = .now.addingTimeInterval(Double(item.restSeconds)) }
                                        }
                                    } label: {
                                        Image(systemName: records[index][setIndex].done ? "checkmark.circle.fill" : "circle")
                                            .font(.title2)
                                            .foregroundStyle(records[index][setIndex].done ? Theme.accent : .secondary)
                                            .contentTransition(.symbolEffect(.replace))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Set \(setIndex + 1) \(records[index][setIndex].done ? "done" : "not done")")
                                    Text("Set \(setIndex + 1)").font(.subheadline.weight(.medium))
                                    Spacer()
                                    TextField(item.reps, text: $records[index][setIndex].reps)
                                        .keyboardType(.numbersAndPunctuation)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 80)
                                    if exercise.kind == .strength {
                                        TextField("kg", text: $records[index][setIndex].weight)
                                            .keyboardType(.decimalPad)
                                            .multilineTextAlignment(.trailing)
                                            .frame(width: 56)
                                    }
                                }
                            }
                        } header: {
                            Text("\(item.sets) × \(item.reps)")
                        }
                    }
                }
            }
            .navigationTitle(day.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("End", role: .confirm) { showSummary = true }
                }
            }
            .sheet(isPresented: $showSummary) {
                summary.presentationDetents([.medium])
            }
            .onAppear {
                start = .now
                records = day.exercises.map { Array(repeating: SetRecord(), count: max($0.sets, 1)) }
                expanded = day.exercises.first?.exerciseID
            }
        }
        .interactiveDismissDisabled()
    }

    private var minutes: Double { max(1, Date.now.timeIntervalSince(start) / 60) }

    private var kcal: Double {
        let mets = day.exercises.compactMap { $0.exercise?.met }
        let met = mets.isEmpty ? 4 : mets.reduce(0, +) / Double(mets.count)
        return (met * weightKg * minutes / 60).rounded()
    }

    private var summary: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 52)).foregroundStyle(Theme.accent).symbolEffect(.bounce)
                Text("Nice work").font(.title.bold())
                HStack(spacing: 30) {
                    stat("\(Int(minutes))", "minutes")
                    stat("\(Int(kcal))", "kcal")
                    stat("\(completedSets)", "sets")
                }
                Button {
                    finish()
                } label: {
                    Text(SharedStore.defaults.bool(forKey: "syncHealth") ? "Save to Apple Health" : "Save Workout")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.calories)
            }
            .padding()
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(Theme.number(30, weight: .heavy))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func elapsed(_ now: Date) -> String {
        let s = Int(now.timeIntervalSince(start))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    private func finish() {
        let end = Date.now
        let detail = zip(day.exercises, records).map { LoggedExercise(exerciseID: $0.exerciseID, sets: $1) }
        let log = WorkoutLog(date: start, title: day.title, kindRaw: day.kind.rawValue, minutes: minutes.rounded(), kcal: kcal,
                             detailData: try? JSONEncoder().encode(detail))
        context.insert(log)
        try? context.save()
        Haptics.success()
        if SharedStore.defaults.bool(forKey: "syncHealth") {
            let health = app.health
            let type = day.kind.healthType
            let begin = start, burned = kcal
            Task {
                if await health.saveWorkout(type: type, start: begin, end: end, kcal: burned) {
                    log.savedToHealth = true
                    try? context.save()
                }
                await health.refreshToday()
            }
        }
        showSummary = false
        dismiss()
    }
}
