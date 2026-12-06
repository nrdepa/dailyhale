import SwiftUI
import SwiftData
import Charts
import HealthKit

struct MindView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query(sort: \MindfulSession.date, order: .reverse) private var sessions: [MindfulSession]
    @Query(sort: \MoodEntry.date, order: .reverse) private var moods: [MoodEntry]
    @Query private var profiles: [Profile]
    @State private var breath: BreathRequest?
    @State private var showMood = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if sizeClass == .regular {
                        EqualRow { breatheCard } trailing: { moodCard }
                    } else {
                        breatheCard
                        moodCard
                    }
                    techniquesShelf
                    if sizeClass == .regular {
                        EqualRow { sleepCard } trailing: { minutesCard }
                    } else {
                        sleepCard
                        minutesCard
                    }
                }
                .padding(.horizontal)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .contentMargins(.bottom, 84, for: .scrollContent)
            .background {
                LinearGradient(colors: [Theme.protein.opacity(0.16), Color(.systemGroupedBackground)], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            }
            .navigationTitle("Mind")
            .profileToolbar()
            .fullScreenCover(item: $breath) { request in
                BreatheSession(minutes: request.minutes, pattern: request.pattern)
            }
            .sheet(isPresented: $showMood) { MoodLogger().presentationDetents([.large]) }
        }
    }

    private var breatheCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                BreatheFlower(scale: 0.8)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Breathe").font(.title3.bold())
                    Text("Slow down and reset.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                ForEach([1, 3, 5, 10], id: \.self) { minutes in
                    Button("\(minutes) min") { breath = BreathRequest(pattern: .calm, minutes: minutes) }
                        .buttonStyle(.glass)
                        .tint(Theme.accent)
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .card(stretch: sizeClass == .regular)
    }

    private var moodCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("State of Mind").font(.title3.bold())
                Spacer()
                Button("Log") { showMood = true }.buttonStyle(.glassProminent).tint(Theme.accent)
            }
            if let last = moods.first {
                HStack(spacing: 12) {
                    MoodOrb(valence: last.valence).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(MoodLogger.title(for: last.valence)).font(.headline)
                        Text((last.labels.isEmpty ? "" : last.labels.joined(separator: ", ") + " · ") + last.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("How are you feeling?")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            let weekStart = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now))!
            let week = moods.filter { $0.date >= weekStart }
            if week.count >= 2 {
                Chart(week) { mood in
                    LineMark(x: .value("Day", mood.date), y: .value("Mood", mood.valence))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(Theme.protein)
                    PointMark(x: .value("Day", mood.date), y: .value("Mood", mood.valence))
                        .foregroundStyle(Theme.protein)
                }
                .chartYScale(domain: -1...1)
                .chartYAxis {
                    AxisMarks(values: [-1, 0, 1]) { value in
                        AxisGridLine()
                        AxisValueLabel { Text(value.as(Double.self) == 1 ? "Pleasant" : value.as(Double.self) == -1 ? "Unpleasant" : "") }
                    }
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                .frame(minHeight: 110, maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                Text("Log a few times this week to see your pattern.").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .card(stretch: sizeClass == .regular)
    }

    private var sleepCard: some View {
        let hours = app.health.lastNightSleepHours
        let bedtime = profiles.first?.sleepHour ?? 22
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "bed.double.fill")
                    .font(.title2).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Theme.fasting.gradient, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sleep").font(.title3.bold())
                    if hours > 0 {
                        Text("\(Int(hours)) hr \(Int((hours - hours.rounded(.down)) * 60)) min last night").font(.subheadline)
                    } else {
                        Text("No sleep data yet").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bedtime").font(.caption).foregroundStyle(.secondary)
                    Text(Reminders.timeText(bedtime * 60)).font(Theme.number(17, weight: .semibold))
                }
                Spacer()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Goal").font(.caption).foregroundStyle(.secondary)
                    Text("7 to 9 hr").font(Theme.number(17, weight: .semibold))
                }
                Spacer()
            }
            Spacer(minLength: 0)
            Button {
                breath = BreathRequest(pattern: .relax, minutes: 2)
            } label: {
                Label("Wind Down", systemImage: "moon.stars.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glass)
            .tint(Theme.fasting)
        }
        .card(stretch: sizeClass == .regular)
    }

    private var techniquesShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Breathing Techniques").font(.title3.bold())
            if sizeClass == .regular {
                HStack(spacing: 12) {
                    ForEach(BreathPattern.allCases) { techniqueCard($0, width: nil) }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(BreathPattern.allCases) { techniqueCard($0, width: 190) }
                    }
                }
                .shelf(inset: 16)
            }
        }
    }

    private func techniqueCard(_ pattern: BreathPattern, width: CGFloat?) -> some View {
        Button { breath = BreathRequest(pattern: pattern, minutes: pattern.defaultMinutes) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: pattern.symbol).font(.title3).foregroundStyle(Theme.protein)
                    Spacer()
                    Text("\(pattern.defaultMinutes) min").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(pattern.title).font(.headline).foregroundStyle(.primary)
                Text(pattern.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                Text(pattern.rhythmText).font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(width: width, height: 150, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(pattern.title), \(pattern.defaultMinutes) minutes. \(pattern.detail)")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(Theme.number(17, weight: .semibold))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var mindfulStreak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: .now)
        if !sessions.contains(where: { cal.isDate($0.date, inSameDayAs: day) }) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while sessions.contains(where: { cal.isDate($0.date, inSameDayAs: day) }) {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    private var minutesCard: some View {
        let cal = Calendar.current
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: cal.startOfDay(for: .now)) }
        let total = sessions.filter { $0.date >= days.first! }.reduce(0) { $0 + $1.minutes }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Mindful Minutes").font(.title3.bold())
                Spacer()
                Text("\(Int(total)) min this week").font(.subheadline).foregroundStyle(.secondary)
            }
            Chart(days, id: \.self) { day in
                BarMark(x: .value("Day", day, unit: .day),
                        y: .value("Minutes", sessions.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.minutes }))
                    .foregroundStyle(Theme.accent.gradient)
                    .clipShape(.rect(cornerRadius: 5))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
            .frame(minHeight: 110, maxHeight: .infinity)
            HStack {
                stat("\(sessions.filter { $0.date >= days.first! }.count)", "sessions")
                Spacer()
                stat("\(mindfulStreak)", "day streak")
                Spacer()
                stat("\(Int(sessions.reduce(0) { $0 + $1.minutes }))", "total min")
            }
        }
        .card(stretch: sizeClass == .regular)
    }
}

/// Breathing techniques with their rhythm in seconds: inhale, hold, exhale, hold.
nonisolated enum BreathPattern: String, CaseIterable, Identifiable, Sendable {
    case calm, box, relax, coherent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calm: "Calm"
        case .box: "Box Breathing"
        case .relax: "4-7-8 Relax"
        case .coherent: "Coherent"
        }
    }

    var detail: String {
        switch self {
        case .calm: "Long exhales slow your heart rate."
        case .box: "Steady focus before a big moment."
        case .relax: "Helps you unwind and fall asleep."
        case .coherent: "Even breaths to balance stress."
        }
    }

    var symbol: String {
        switch self {
        case .calm: "wind"
        case .box: "square"
        case .relax: "moon.stars.fill"
        case .coherent: "waveform.path"
        }
    }

    var rhythm: (inhale: Double, hold: Double, exhale: Double, rest: Double) {
        switch self {
        case .calm: (4, 0, 6, 0)
        case .box: (4, 4, 4, 4)
        case .relax: (4, 7, 8, 0)
        case .coherent: (5.5, 0, 5.5, 0)
        }
    }

    var rhythmText: String {
        let r = rhythm
        return [r.inhale, r.hold, r.exhale, r.rest].filter { $0 > 0 }.map { $0.formatted(.number.precision(.fractionLength(0...1))) }.joined(separator: "-")
    }

    var defaultMinutes: Int {
        switch self {
        case .calm: 3
        case .box: 4
        case .relax: 2
        case .coherent: 5
        }
    }
}

struct BreathRequest: Identifiable {
    var pattern: BreathPattern
    var minutes: Int
    var id: String { "\(pattern.rawValue)-\(minutes)" }
}

// MARK: - Breathe

/// Overlapping petals that open and close with each breath.
struct BreatheFlower: View {
    var scale: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<6, id: \.self) { i in
                    Circle()
                        .fill(LinearGradient(colors: [Theme.protein.opacity(0.55), Theme.water.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        .frame(width: size / 2, height: size / 2)
                        .offset(y: -size / 4 * scale)
                        .rotationEffect(.degrees(Double(i) * 60 + 90 * scale))
                        .blendMode(scheme == .dark ? .plusLighter : .multiply)
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(0.55 + 0.45 * scale)
        }
        .accessibilityHidden(true)
    }
}

struct BreatheSession: View {
    let minutes: Int
    var pattern: BreathPattern = .calm
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inhale = false
    @State private var phaseText = "Breathe in"
    @State private var phaseDuration: Double = 4
    @State private var start = Date.now
    @State private var finished = false


    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.black, Theme.accent.opacity(0.45)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 40) {
                Spacer()
                BreatheFlower(scale: inhale ? 1 : 0.15)
                    .frame(width: 260, height: 260)
                    .animation(reduceMotion ? nil : .easeInOut(duration: phaseDuration), value: inhale)
                Text(pattern.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.6))
                Text(finished ? "Well done" : phaseText)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.6), value: phaseText)
                TimelineView(.periodic(from: start, by: 1)) { timeline in
                    let left = max(0, minutes * 60 - Int(timeline.date.timeIntervalSince(start)))
                    Text(String(format: "%d:%02d", left / 60, left % 60)).font(Theme.number(17, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Button(finished ? "Done" : "End") { end() }
                    .buttonStyle(.glass)
                    .tint(.white)
                    .padding(.bottom, 30)
            }
        }
        .preferredColorScheme(.dark)
        .task { await run() }
    }

    private func run() async {
        start = .now
        let total = Double(minutes * 60)
        let r = pattern.rhythm
        while !Task.isCancelled, !finished, Date.now.timeIntervalSince(start) < total {
            await phase("Breathe in", r.inhale, open: true)
            if r.hold > 0 { await phase("Hold", r.hold, open: true) }
            await phase("Breathe out", r.exhale, open: false)
            if r.rest > 0 { await phase("Hold", r.rest, open: false) }
        }
        if !Task.isCancelled { save(); finished = true }
    }

    private func phase(_ text: String, _ seconds: Double, open: Bool) async {
        guard !Task.isCancelled else { return }
        phaseText = text
        phaseDuration = seconds
        if inhale != open {
            inhale = open
            UIImpactFeedbackGenerator(style: open ? .soft : .light).impactOccurred()
        }
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func end() {
        if !finished { save() }
        dismiss()
    }

    private func save() {
        let elapsed = Date.now.timeIntervalSince(start)
        guard elapsed >= 30 else { return }
        context.insert(MindfulSession(date: start, minutes: max(1, (elapsed / 60).rounded()), kind: pattern.rawValue))
        try? context.save()
        if SharedStore.defaults.bool(forKey: "syncHealth") {
            let health = app.health, begin = start
            Task { await health.saveMindful(start: begin, end: .now) }
        }
    }
}

// MARK: - State of Mind

struct MoodOrb: View {
    var valence: Double

    var body: some View {
        let t = (valence + 1) / 2
        Circle()
            .fill(RadialGradient(colors: [Theme.caloriesEnd.opacity(0.35 + 0.65 * t), Color(uiColor: .systemGray).opacity(1 - t * 0.7)],
                                 center: .topLeading, startRadius: 2, endRadius: 90))
            .overlay(Circle().fill(Theme.accent.opacity(0.85 * t)).blendMode(.multiply))
            .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

struct MoodLogger: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var valence: Double = 0
    @State private var selected: Set<String> = []

    static let labels: [(String, HKStateOfMind.Label)] = [
        ("Happy", .happy), ("Calm", .calm), ("Content", .content), ("Grateful", .grateful), ("Excited", .excited),
        ("Confident", .confident), ("Stressed", .stressed), ("Anxious", .anxious), ("Sad", .sad), ("Drained", .drained),
        ("Overwhelmed", .overwhelmed), ("Irritated", .irritated),
    ]

    static func title(for valence: Double) -> String {
        switch valence {
        case ..<(-0.66): "Very Unpleasant"
        case ..<(-0.2): "Unpleasant"
        case ..<0.2: "Neutral"
        case ..<0.66: "Pleasant"
        default: "Very Pleasant"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    MoodOrb(valence: valence)
                        .frame(width: 150, height: 150)
                        .scaleEffect(0.85 + 0.15 * abs(valence))
                        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: valence)
                        .padding(.top, 20)
                    Text(Self.title(for: valence)).font(.title2.bold()).contentTransition(.opacity)
                    VStack(spacing: 6) {
                        Slider(value: $valence, in: -1...1).tint(Theme.accent)
                        HStack {
                            Text("Very Unpleasant"); Spacer(); Text("Very Pleasant")
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("What best describes this feeling?").font(.headline)
                        FlowLayout(spacing: 8) {
                            ForEach(Self.labels, id: \.0) { name, _ in
                                let on = selected.contains(name)
                                Button {
                                    if on { selected.remove(name) } else { selected.insert(name) }
                                } label: {
                                    Text(name).font(.subheadline.weight(.medium))
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(on ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(.tertiarySystemGroupedBackground)), in: .capsule)
                                        .foregroundStyle(on ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("How are you feeling?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", role: .confirm) {
                        let names = Self.labels.map(\.0).filter { selected.contains($0) }
                        context.insert(MoodEntry(valence: valence, labels: names))
                        try? context.save()
                        Haptics.success()
                        if SharedStore.defaults.bool(forKey: "syncHealth") {
                            let health = app.health, v = valence
                            let hk = Self.labels.filter { selected.contains($0.0) }.map(\.1)
                            Task { await health.saveMood(valence: v, labels: hk, date: .now) }
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

/// Wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width == .infinity ? x : width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
