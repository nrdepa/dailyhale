import SwiftUI

/// The full privacy policy, shown in the app so it never depends on a website.
/// Keep this in step with AppStore/PRIVACY.md, which is the copy to host for App Store Connect.
struct PrivacyPolicyView: View {
    private let sections: [(title: String, body: String)] = [
        ("Summary", "\(AppInfo.name) has no accounts, no ads and no analytics. The developer does not collect any of your data."),
        ("What Stays on Your Device", "Your profile, the food and drinks you log, workouts, fasting, mindful minutes and mood check-ins stay on this device and in its encrypted backup. \(AppInfo.name) never syncs them to iCloud or sends them to the developer."),
        ("Apple Health", "If you turn on Apple Health, \(AppInfo.name) asks permission for each type of data. It reads steps, activity, weight, height, age, sex and sleep to suggest a plan and show your activity. It saves the food, water, caffeine, weight, workouts, mindful minutes and State of Mind you log. Health data is never used for advertising, never shared with third parties and never stored in iCloud by \(AppInfo.name). You can change access in Settings, Health, Data Access & Devices."),
        ("Apple Intelligence", "Meal estimates, label reading and Coach run on your device. If your device can't analyze photos on device, \(AppInfo.name) asks before sending a meal photo to Apple's Private Cloud Compute. Apple doesn't store that photo or make it available to anyone, including the developer."),
        ("Open Food Facts", "When you scan a barcode or search packaged foods, the barcode number or search words are sent to openfoodfacts.org to look up the product. Nothing that identifies you is sent."),
        ("Camera, Microphone and Photos", "The camera is used only to scan barcodes and labels or take meal photos. The microphone and speech recognition are used only while you dictate a meal. Photos you pick are used only to analyze that meal."),
        ("Notifications", "Reminders are scheduled on your device. Turn each one off in Profile, under Notifications."),
        ("Deleting Your Data", "Use Delete All Data in Profile, or delete the app. Data saved to Apple Health stays there until you remove it in the Health app."),
        ("Children", "\(AppInfo.name) is not directed to children under 13."),
    ]

    var body: some View {
        List {
            ForEach(sections, id: \.title) { section in
                Section(section.title) {
                    Text(section.body)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { PrivacyPolicyView() }
}
