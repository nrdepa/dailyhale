import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit
import SwiftData

@main
struct DailyhaleWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WaterControl()
        FastingLiveActivity()
    }
}

// MARK: - Timeline

struct TodayEntry: TimelineEntry {
    var date: Date
    var summary: DaySummary
}

struct TodayWidgetConfig: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Today"
    static let description = IntentDescription("Calories and macros left today.")
}

struct TodayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, summary: .placeholder)
    }

    func snapshot(for configuration: TodayWidgetConfig, in context: Context) async -> TodayEntry {
        context.isPreview ? placeholder(in: context) : await entry()
    }

    func timeline(for configuration: TodayWidgetConfig, in context: Context) async -> Timeline<TodayEntry> {
        let current = await entry()
        // Refresh at midnight so the day rolls over, and hourly otherwise.
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        let next = min(midnight, Date.now.addingTimeInterval(3600))
        return Timeline(entries: [current], policy: .after(next))
    }

    private func entry() async -> TodayEntry {
        let summary = await MainActor.run { SharedStore.container.mainContext.summary() }
        return TodayEntry(date: .now, summary: summary)
    }
}

// MARK: - Today widget

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "app.dailyhale.today", intent: TodayWidgetConfig.self, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Calories left, macros and water at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    var entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    private var s: DaySummary { entry.summary }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: min(s.progress, 1)) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                Text("\(Int(max(s.remaining, 0)))").font(.system(.body, design: .rounded).weight(.bold))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(max(s.remaining, 0))) kcal left").font(.headline).widgetAccentable()
                Text("P \(Int(s.eaten.protein))/\(Int(s.plan.macros.protein)) · C \(Int(s.eaten.carbs)) · F \(Int(s.eaten.fat))")
                    .font(.caption).monospacedDigit()
                ProgressView(value: min(s.progress, 1))
            }
        case .accessoryInline:
            Text("\(Int(max(s.remaining, 0))) kcal left · \(Volume.text(s.waterMl))")
        case .systemMedium:
            HStack(spacing: 16) {
                ring
                VStack(alignment: .leading, spacing: 8) {
                    macro("Protein", s.eaten.protein, s.plan.macros.protein, Theme.protein)
                    macro("Carbs", s.eaten.carbs, s.plan.macros.carbs, Theme.carbs)
                    macro("Fat", s.eaten.fat, s.plan.macros.fat, Theme.fat)
                    HStack {
                        Label(Volume.text(s.waterMl), systemImage: "drop.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(Theme.water)
                        Spacer()
                        Button(intent: AddWaterIntent(milliliters: 250)) {
                            Image(systemName: "plus").font(.caption.weight(.bold))
                        }
                        .tint(Theme.water)
                    }
                }
            }
        default:
            VStack(spacing: 6) {
                ring
                Text("Dailyhale").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }

    private var ring: some View {
        ZStack {
            ProgressRing(progress: s.progress, lineWidth: 11, style: Theme.calorieGradient)
            VStack(spacing: 0) {
                Text("\(Int(abs(s.remaining)))")
                    .font(.system(size: 24, weight: .heavy, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.6)
                Text(s.remaining >= 0 ? "left" : "over").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(10)
        }
        .widgetURL(URL(string: "dailyhale://log"))
    }

    private func macro(_ title: String, _ value: Double, _ target: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(color)
                Spacer()
                Text("\(Int(value))/\(Int(target))g").font(.caption2).monospacedDigit().foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.18))
                    Capsule().fill(color).frame(width: max(4, geo.size.width * min(value / max(target, 1), 1)))
                }
            }
            .frame(height: 5)
        }
    }
}

// MARK: - Control Center

struct WaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "app.dailyhale.water") {
            ControlWidgetButton(action: AddWaterIntent(milliliters: 250)) {
                Label("Log Water", systemImage: "drop.fill")
            }
        }
        .displayName("Log Water")
        .description("Add a glass of water to Dailyhale.")
    }
}

// MARK: - Fasting Live Activity

struct FastingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FastingAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "moon.zzz.fill").font(.title2).foregroundStyle(Theme.fasting)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fasting").font(.headline)
                    Text("Ends \(context.state.end.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(timerInterval: Date.now...max(context.state.end, Date.now), countsDown: true)
                    .font(.system(.title2, design: .rounded).weight(.bold)).monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
            }
            .padding()
            .activityBackgroundTint(Theme.fasting.opacity(0.15))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Fasting", systemImage: "moon.zzz.fill").foregroundStyle(Theme.fasting)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date.now...max(context.state.end, Date.now), countsDown: true)
                        .monospacedDigit().frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(timerInterval: context.state.start...context.state.end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .tint(Theme.fasting)
                }
            } compactLeading: {
                Image(systemName: "moon.zzz.fill").foregroundStyle(Theme.fasting)
            } compactTrailing: {
                Text(timerInterval: Date.now...max(context.state.end, Date.now), countsDown: true)
                    .monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "moon.zzz.fill").foregroundStyle(Theme.fasting)
            }
        }
    }
}
