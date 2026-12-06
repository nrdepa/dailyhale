import Foundation
import SwiftData
import UserNotifications

/// Every scheduled notification in Dailyhale, rebuilt from the user's settings whenever they change or the app opens.
/// Uses one-off notifications for the next 7 days where content depends on the day (workouts), and repeating ones otherwise.
@MainActor
enum Reminders {
    private static let prefixes = ["fast-", "meal-", "workout-", "weigh-"]

    static func refresh(context: ModelContext) async {
        let profile = context.profile()
        let plan = try? context.fetch(FetchDescriptor<PlanState>()).first
        await HydrationReminders.update(for: profile)

        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
            .filter { id in prefixes.contains { id.hasPrefix($0) } && id != "fast-end" }
        center.removePendingNotificationRequests(withIdentifiers: pending)

        let wantsAny = profile.fastingScheduleOn || profile.mealRemindersOn || profile.workoutRemindersOn || profile.weighInRemindersOn
        guard wantsAny, (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }

        if profile.fastingScheduleOn {
            let start = profile.fastingStartMinutes
            let end = (start + Int(profile.fastingHours * 60)) % (24 * 60)
            await daily("fast-start", at: start, title: "Time to start your fast",
                        body: "\(Int(profile.fastingHours)) hours. Your eating window opens at \(timeText(end)).")
            await daily("fast-window", at: end, title: "Your eating window is open",
                        body: "Fast complete. Nicely done.")
        }
        if profile.mealRemindersOn {
            await daily("meal-breakfast", at: 9 * 60, title: "Log breakfast", body: "Tap to add what you ate.")
            await daily("meal-lunch", at: 13 * 60, title: "Log lunch", body: "Tap to add what you ate.")
            await daily("meal-dinner", at: 20 * 60 + 30, title: "Log dinner", body: "Tap to add what you ate.")
        }
        if profile.workoutRemindersOn, let plan {
            let cal = Calendar.current
            for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: .now)),
                      let fire = cal.date(byAdding: .minute, value: profile.workoutReminderMinutes, to: day), fire > .now else { continue }
                let workout = plan.day(for: day)
                guard !workout.isRest else { continue }
                await once("workout-\(Int(day.timeIntervalSince1970))", at: fire, title: "Today: \(workout.title)",
                           body: "\(workout.exercises.count) exercises · \(workout.minutes) min")
            }
        }
        if profile.weighInRemindersOn {
            let content = make("Weekly weigh-in", "Step on the scale before breakfast for the most accurate trend.")
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 7, minute: 30, weekday: 2), repeats: true)
            try? await center.add(UNNotificationRequest(identifier: "weigh-weekly", content: content, trigger: trigger))
        }
    }

    /// A one-off "fast complete" alert for a fast that's running now.
    static func scheduleFastEnd(at date: Date, hours: Double) async {
        let center = UNUserNotificationCenter.current()
        guard date > .now, (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        await once("fast-end", at: date, title: "Fast complete", body: "You fasted \(Int(hours)) hours. Your eating window is open.")
    }

    static func cancelFastEnd() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["fast-end"])
    }

    static func timeText(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    // MARK: Helpers

    private static func make(_ title: String, _ body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        return content
    }

    private static func daily(_ id: String, at minutes: Int, title: String, body: String) async {
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minutes / 60 % 24, minute: minutes % 60), repeats: true)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: make(title, body), trigger: trigger))
    }

    private static func once(_ id: String, at date: Date, title: String, body: String) async {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: make(title, body), trigger: trigger))
    }
}

/// Starts the scheduled fast automatically if the app opens during the fasting window and none is running.
@MainActor
enum FastingSchedule {
    static func autoStartIfNeeded(context: ModelContext) {
        let profile = context.profile()
        guard profile.fastingScheduleOn, context.activeFast() == nil else { return }
        let cal = Calendar.current
        let now = Date.now
        // The most recent scheduled start (today or yesterday).
        guard var start = cal.date(byAdding: .minute, value: profile.fastingStartMinutes, to: cal.startOfDay(for: now)) else { return }
        if start > now { start = cal.date(byAdding: .day, value: -1, to: start)! }
        let end = start.addingTimeInterval(profile.fastingHours * 3600)
        guard now < end else { return }
        // Don't restart a fast the user already ended in this window.
        let recent = (try? context.fetch(FetchDescriptor<FastingSession>(predicate: #Predicate { $0.start >= start }))) ?? []
        guard recent.isEmpty else { return }
        let fast = FastingSession(start: start, plannedHours: profile.fastingHours)
        context.insert(fast)
        try? context.save()
        FastingLiveActivity.start(fast)
        Task { await Reminders.scheduleFastEnd(at: end, hours: profile.fastingHours) }
    }
}
