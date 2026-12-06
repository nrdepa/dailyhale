import AppIntents
import SwiftData
import WidgetKit

/// Compiled into both the app and the widget extension so interactive widgets and Control Center can run it.
struct AddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let description = IntentDescription("Adds water to today's hydration in Dailyhale.")

    @Parameter(title: "Amount (ml)", default: 250, inclusiveRange: (50, 2000))
    var milliliters: Int

    init() {}
    init(milliliters: Int) { self.milliliters = milliliters }

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$milliliters) ml of water")
    }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.container.mainContext
        context.insert(WaterEntry(ml: Double(milliliters)))
        try context.save()
        WidgetCenter.shared.reloadAllTimelines()
        let summary = context.summary()
        return .result(dialog: "Added \(Volume.text(Double(milliliters))). You're at \(Volume.progress(summary.waterMl, of: summary.plan.waterMl)) today.")
    }
}
