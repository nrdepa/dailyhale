import SwiftUI
import SwiftData
import Charts
import CoreMotion
import UserNotifications

struct WaterView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query private var profiles: [Profile]
    @Query private var weekWater: [WaterEntry]
    @Query private var weekFood: [FoodEntry]
    @State private var customDrink: Drink?
    @State private var lastAdded: WaterEntry?

    init() {
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now))!
        _weekWater = Query(filter: #Predicate<WaterEntry> { $0.date >= start }, sort: \.date, order: .reverse)
        _weekFood = Query(filter: #Predicate<FoodEntry> { $0.date >= start })
    }

    private var profile: Profile? { profiles.first }
    private var goal: Double { profile?.waterGoalMl ?? 2500 }
    private var cup: Double { profile?.cupSizeMl ?? 250 }

    private func total(on day: Date) -> Double {
        let cal = Calendar.current
        return weekWater.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.ml }
            + weekFood.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.waterMl }
    }

    private var today: Double { total(on: .now) }
    private var todayEntries: [WaterEntry] { weekWater.filter { Calendar.current.isDateInToday($0.date) } }

    private var streak: Int {
        let cal = Calendar.current
        var count = 0
        var day = cal.startOfDay(for: .now)
        if total(on: day) < goal { day = cal.date(byAdding: .day, value: -1, to: day)! }
        while count < 7, total(on: day) >= goal {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if sizeClass == .regular {
                        EqualRow { hero.card(stretch: true) } trailing: { historyCard }
                        drinksCard
                        todayCard
                    } else {
                        hero
                        drinksCard
                        todayCard
                        historyCard
                    }
                }
                .padding(.horizontal)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .contentMargins(.bottom, 84, for: .scrollContent)
            .background {
                LinearGradient(colors: [Theme.water.opacity(0.22), Color(.systemGroupedBackground)], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            }
            .navigationTitle("Water")
            .profileToolbar()
            .sheet(item: $customDrink) { drink in
                CustomAmountSheet(drink: drink, initial: cup) { ml in add(drink, ml) }
                    .presentationDetents([.height(340)])
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        let progress = min(today / max(goal, 1), 1)
        return HStack(spacing: 28) {
            WaterGauge(level: progress, build: profile?.sex == .male ? .male : .female)
                .frame(width: 112, height: 112 / BodySilhouette.aspect)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(progress.formatted(.percent.precision(.fractionLength(0))))
                    .font(Theme.number(52, weight: .bold))
                    .foregroundStyle(Theme.water)
                    .contentTransition(.numericText(value: progress))
                Text(Volume.progress(today, of: goal))
                    .font(.headline)
                Text(today >= goal ? "Goal reached" : "\(Volume.text(goal - today)) to go")
                    .font(.subheadline).foregroundStyle(.secondary)
                if streak > 0 {
                    Label("\(streak)-day streak", systemImage: "flame.fill")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                }
                Button {
                    add(.water, cup)
                } label: {
                    Label(Volume.text(cup), systemImage: "plus").font(.headline).padding(.horizontal, 4)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.water)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Hydration \(Int(progress * 100)) percent, \(Int(today)) of \(Int(goal)) milliliters")
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: today)
    }

    // MARK: Drinks

    private var drinksCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Drinks").font(.headline)
                Spacer()
                Menu {
                    Picker("Cup size", selection: Binding(get: { cup }, set: { profile?.cupSizeMl = $0; try? context.save() })) {
                        ForEach(Volume.cupPresets, id: \.self) { Text(Volume.text($0)).tag($0) }
                    }
                } label: {
                    Text("\(Volume.text(cup)) cup")
                        .font(.subheadline.weight(.medium))
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Drink.allCases) { drink in
                        Button { add(drink, cup) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: drink.symbol)
                                    .font(.title3)
                                    .foregroundStyle(Theme.water)
                                    .frame(width: 54, height: 54)
                                    .background(Theme.water.opacity(0.12), in: .circle)
                                Text(drink.title)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .frame(height: 32, alignment: .top)
                            }
                            .frame(width: 70)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            ForEach([150.0, 250, 330, 500], id: \.self) { ml in
                                Button(Volume.text(ml)) { add(drink, ml) }
                            }
                            Button("Custom Amount", systemImage: "slider.horizontal.3") { customDrink = drink }
                        }
                        .accessibilityLabel("Add \(drink.title)")
                        .accessibilityHint("Touch and hold for other sizes")
                    }
                }
            }
            .shelf(inset: 14)
        }
        .card()
        .clipShape(.rect(cornerRadius: 22))
    }

    // MARK: Today

    @ViewBuilder private var todayCard: some View {
        if !todayEntries.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Today").font(.headline)
                ForEach(todayEntries) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: entry.drink.symbol)
                            .foregroundStyle(Theme.water)
                            .frame(width: 34, height: 34)
                            .background(Theme.water.opacity(0.12), in: .circle)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.label).font(.body.weight(.medium))
                            Text(entry.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(Volume.text(entry.pouredMl)).font(Theme.number(16, weight: .semibold))
                            let kcal = entry.drink.kcalPer100ml * entry.pouredMl / 100
                            if kcal >= 5 {
                                Text("\(Int(kcal.rounded())) kcal").font(.caption2).foregroundStyle(.secondary)
                            } else if Volume.text(entry.pouredMl) != Volume.text(entry.ml) {
                                Text("counts \(Volume.text(entry.ml))").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        Button(role: .destructive) {
                            withAnimation { FoodLogger.deleteDrink(entry, context: context) }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(entry.label)")
                    }
                }
            }
            .card()
        }
    }

    // MARK: History

    private var historyCard: some View {
        let cal = Calendar.current
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: cal.startOfDay(for: .now)) }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Last 7 days").font(.headline)
            Chart {
                ForEach(days, id: \.self) { day in
                    BarMark(x: .value("Day", day, unit: .day), y: .value(Volume.unit, Volume.display(total(on: day))))
                        .foregroundStyle(total(on: day) >= goal ? AnyShapeStyle(Theme.water.gradient) : AnyShapeStyle(Theme.water.opacity(0.45)))
                        .clipShape(.rect(cornerRadius: 6))
                }
                RuleMark(y: .value("Goal", Volume.display(goal)))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
            .frame(minHeight: 150, maxHeight: .infinity)
        }
        .card(stretch: sizeClass == .regular)
    }

    private func hourText(_ hour: Int) -> String {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)!.formatted(date: .omitted, time: .shortened)
    }

    private func add(_ drink: Drink, _ ml: Double) {
        FoodLogger.addDrink(drink, volumeMl: ml, date: app.logDate, context: context, health: app.health)
        if let profile, today + ml * drink.hydration >= goal { Task { await HydrationReminders.update(for: profile, goalReached: true) } }
    }
}

// MARK: - Water gauge

/// A body silhouette (matching the user's sex) that fills with animated water from the Metal shader.
/// Tilting the phone sloshes the surface.
struct WaterGauge: View {
    var level: Double
    var build: BodySilhouette.Build = .female
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var motion = TiltMotion()
    @State private var shownLevel: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { timeline in
            let time = Float(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))
            GeometryReader { geo in
                ZStack {
                    BodySilhouette(build: build).fill(scheme == .dark ? Theme.water.opacity(0.22) : Theme.water.opacity(0.10))
                    Rectangle()
                        .colorEffect(ShaderLibrary.waterFill(
                            .float2(geo.size),
                            .float(reduceMotion ? 0 : time),
                            .float(Float(shownLevel)),
                            .color(Theme.water),
                            .color(Theme.water.opacity(0.75)),
                            .float(Float(motion.tilt))))
                        .clipShape(BodySilhouette(build: build))
                    BodySilhouette(build: build).stroke(Theme.water.opacity(scheme == .dark ? 0.6 : 0.3), lineWidth: 1)
                }
            }
        }
        .onAppear {
            motion.start()
            withAnimation(.spring(response: 1.1, dampingFraction: 0.8)) { shownLevel = level }
        }
        .onDisappear { motion.stop() }
        .onChange(of: level) { _, new in
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7)) { shownLevel = new }
        }
    }
}

/// Smoothed left/right tilt from the gyroscope, -1...1.
@Observable
final class TiltMotion {
    private(set) var tilt: Double = 0
    @ObservationIgnored private let manager = CMMotionManager()

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            let target = max(-1, min(1, data.gravity.x * 1.6))
            self.tilt += (target - self.tilt) * 0.12
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }
}

struct CustomAmountSheet: View {
    var drink: Drink
    var initial: Double
    var onAdd: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var ml: Double = 250

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Label(drink.title, systemImage: drink.symbol).font(.headline).foregroundStyle(Theme.water)
                Text(Volume.text(ml)).font(Theme.number(48, weight: .heavy)).contentTransition(.numericText(value: ml))
                Slider(value: $ml, in: 50...1500, step: Volume.imperial ? Volume.mlPerFlOz : 10).tint(Theme.water)
                Text("Counts \(Volume.text(ml * drink.hydration)) toward hydration")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("Custom amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", role: .confirm) { onAdd(ml); dismiss() } }
            }
            .onAppear { ml = initial }
        }
    }
}

// MARK: - Reminders

enum HydrationReminders {
    static let category = "HYDRATION"
    static let logAction = "LOG_CUP"
    private static let prefix = "hydration-"

    static func registerCategory() {
        let log = UNNotificationAction(identifier: logAction, title: "Log a cup", options: [])
        let category = UNNotificationCategory(identifier: category, actions: [log], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// Schedules one-off reminders for the next 7 days (iOS allows 64 pending). Reminders for today are
    /// skipped once the goal is reached. Called on launch and whenever settings or intake change.
    static func update(for profile: Profile, goalReached: Bool = false) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard profile.waterRemindersOn else { return }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }

        let cal = Calendar.current
        let step = Int(max(profile.waterReminderHours, 1) * 60)
        let first = profile.wakeHour * 60 + step
        let last = profile.sleepHour * 60
        let cup = Volume.text(profile.cupSizeMl)
        let today = cal.startOfDay(for: .now)

        for dayOffset in 0..<7 {
            if dayOffset == 0 && goalReached { continue }
            guard let day = cal.date(byAdding: .day, value: dayOffset, to: today) else { continue }
            for minutes in stride(from: first, through: last, by: step) {
                guard let fire = cal.date(byAdding: .minute, value: minutes, to: day), fire > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Time for some water"
                content.body = "A \(cup) glass keeps you on track."
                content.sound = .default
                content.categoryIdentifier = category
                let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let id = "\(prefix)\(Int(fire.timeIntervalSince1970))"
                try? await center.add(UNNotificationRequest(identifier: id, content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }
}
