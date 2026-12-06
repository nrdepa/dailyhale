import AppIntents
import SwiftData
import WidgetKit

/// "Hey Siri, log a meal in Dailyhale": estimates with Apple Intelligence and logs without opening the app.
struct LogMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Meal"
    static let description = IntentDescription("Describe what you ate and Dailyhale logs it with Apple Intelligence.")

    @Parameter(title: "What did you eat?", requestValueDialog: "What did you eat?")
    var meal: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$meal)")
    }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        let ai = NutritionAI()
        guard ai.isReady else {
            return .result(value: 0, dialog: "Apple Intelligence isn't available, so open Dailyhale to log this from the database.")
        }
        let context = SharedStore.container.mainContext
        let draft = try await ai.estimate(text: meal)
        FoodLogger.save(draft, date: .now, context: context, health: nil)
        let summary = context.summary()
        let kcal = Int(draft.total.kcal.rounded())
        return .result(value: kcal,
                       dialog: "Logged \(draft.title), about \(kcal) calories. \(Int(max(summary.remaining, 0))) left today.")
    }
}

struct CaloriesLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Calories Left Today"
    static let description = IntentDescription("Tells you how many calories and how much protein you have left today.")

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        let summary = SharedStore.container.mainContext.summary()
        let left = Int(summary.remaining.rounded())
        let protein = Int(max(summary.plan.macros.protein - summary.eaten.protein, 0))
        let dialog: IntentDialog = left >= 0
            ? "You have \(left) calories and \(protein) grams of protein left today."
            : "You're \(-left) calories over today's budget."
        return .result(value: left, dialog: dialog)
    }
}

struct LogWeightIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Weight"
    static let description = IntentDescription("Records your body weight in Dailyhale.")

    @Parameter(title: "Weight", requestValueDialog: "How much do you weigh?")
    var weight: Measurement<UnitMass>

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let kg = weight.converted(to: .kilograms).value
        FoodLogger.logWeight(kg: kg, date: .now, context: SharedStore.container.mainContext, health: nil)
        return .result(dialog: "Logged \(weight.formatted(.measurement(width: .abbreviated, usage: .personWeight))).")
    }
}

struct StartFastIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a Fast"
    static let description = IntentDescription("Starts your intermittent fasting timer.")

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.container.mainContext
        if let active = context.activeFast() {
            return .result(dialog: "You're already fasting. It ends at \(active.plannedEnd.formatted(date: .omitted, time: .shortened)).")
        }
        let fast = FastingSession(plannedHours: context.profile().fastingHours)
        context.insert(fast)
        try context.save()
        FastingLiveActivity.start(fast)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Fast started. It ends at \(fast.plannedEnd.formatted(date: .omitted, time: .shortened)).")
    }
}

struct OpenLoggerIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Food Logger"
    static let description = IntentDescription("Opens Dailyhale ready to log food.")
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        SharedStore.defaults.set(true, forKey: "openComposer")
        return .result()
    }
}

struct DailyhaleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogMealIntent(), phrases: [
            "Log a meal in \(.applicationName)",
            "Log food in \(.applicationName)",
            "Track what I ate with \(.applicationName)",
        ], shortTitle: "Log a Meal", systemImageName: "fork.knife")
        AppShortcut(intent: CaloriesLeftIntent(), phrases: [
            "How many calories do I have left in \(.applicationName)",
            "Calories left in \(.applicationName)",
        ], shortTitle: "Calories Left", systemImageName: "flame")
        AppShortcut(intent: AddWaterIntent(), phrases: [
            "Log water in \(.applicationName)",
            "Add water in \(.applicationName)",
        ], shortTitle: "Log Water", systemImageName: "drop.fill")
        AppShortcut(intent: LogWeightIntent(), phrases: [
            "Log my weight in \(.applicationName)",
        ], shortTitle: "Log Weight", systemImageName: "scalemass")
        AppShortcut(intent: StartFastIntent(), phrases: [
            "Start a fast in \(.applicationName)",
        ], shortTitle: "Start Fast", systemImageName: "moon.zzz")
    }
}
