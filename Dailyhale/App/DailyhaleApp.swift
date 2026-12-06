import SwiftUI
import SwiftData
import UserNotifications

@main
struct DailyhaleApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppModel()

    init() {
        #if DEBUG
        DemoData.seedIfRequested(SharedStore.container.mainContext)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(Theme.accent)
        }
        .modelContainer(SharedStore.container)
    }
}

/// Handles the "Log a cup" action on hydration reminders without opening the app.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        HydrationReminders.registerCategory()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == HydrationReminders.logAction else { return }
        await MainActor.run {
            let context = SharedStore.container.mainContext
            let cup = context.profile().cupSizeMl
            FoodLogger.addDrink(.water, volumeMl: cup, date: .now, context: context, health: nil)
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [Profile]
    @AppStorage("continueWithoutAI") private var continueWithoutAI = false

    var body: some View {
        ZStack {
            Group {
                if let profile = profiles.first, profile.onboarded {
                    if app.ai.status == .ready || continueWithoutAI {
                        MainTabView()
                    } else {
                        AIRequiredView(continueAnyway: { continueWithoutAI = true })
                    }
                } else {
                    OnboardingView()
                }
            }
            if app.showWelcome, let profile = profiles.first, profile.onboarded {
                WelcomeOverlay(profile: profile, target: app.avatarFrame) {
                    app.showWelcome = false
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .animation(.smooth, value: profiles.first?.onboarded)
        .onAppear {
            // Greet returning users only. A brand-new user goes straight from setup to Today.
            if profiles.first?.onboarded != true { app.showWelcome = false }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                app.ai.refreshStatus()
                Task { await app.health.refreshToday() }
                if profiles.first?.onboarded == true {
                    FastingSchedule.autoStartIfNeeded(context: context)
                    Task { await Reminders.refresh(context: context) }
                }
                if SharedStore.defaults.bool(forKey: "openComposer") {
                    SharedStore.defaults.set(false, forKey: "openComposer")
                    app.openComposer()
                }
            default:
                break
            }
        }
        .onOpenURL { url in
            if url.host() == "log" { app.openComposer() }
            if url.host() == "water" { app.selectedTab = .water }
        }
    }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var app
    private let isPad = UIDevice.current.userInterfaceIdiom == .pad

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.selectedTab) {
            Tab("Today", systemImage: "flame.fill", value: AppTab.today) {
                TodayView()
            }
            Tab("Fitness", systemImage: "figure.run", value: AppTab.fitness) {
                FitnessView()
            }
            Tab("Water", systemImage: "drop.fill", value: AppTab.water) {
                WaterView()
            }
            Tab("Mind", systemImage: "brain.head.profile.fill", value: AppTab.mind) {
                MindView()
            }
            // iPad gets these in its sidebar. On iPhone (including iPhone Duo) they open from Today,
            // so the tab bar keeps Apple's five-tab maximum.
            if isPad {
                Tab("Trends", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.trends) {
                    InsightsView()
                }
                Tab("Coach", systemImage: "sparkles", value: AppTab.coach) {
                    CoachView()
                }
            }
            Tab(value: AppTab.search, role: .search) {
                FoodSearchView()
            }
        }
        .modifier(TabStyle(isPad: isPad))
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: app.selectedTab == .today) {
            QuickLogBar()
        }
        .sheet(item: $app.composer) { request in
            LogComposerView(request: request)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $app.showProfile) {
            SettingsView()
        }
    }
}

/// Floating "log a meal" bar that sits above the tab bar on iPhone.
struct QuickLogBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        HStack(spacing: 14) {
            Button { app.openComposer(.text) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                    Text(placement == .inline ? "Log" : "Log a meal…")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log a meal")

            Button { app.openComposer(.camera) } label: { Image(systemName: "camera.fill") }
                .accessibilityLabel("Log with photo")
            Button { app.openComposer(.barcode) } label: { Image(systemName: "barcode.viewfinder") }
                .accessibilityLabel("Scan barcode")
            if placement != .inline {
                Button { app.openComposer(.voice) } label: { Image(systemName: "mic.fill") }
                    .accessibilityLabel("Log by voice")
            }
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, 16)
    }
}

/// Shown when Apple Intelligence is off or unsupported.
struct AIRequiredView: View {
    @Environment(AppModel.self) private var app
    var continueAnyway: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "apple.intelligence")
                .font(.system(size: 72))
                .foregroundStyle(LinearGradient(colors: [.orange, .pink, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                .symbolEffect(.breathe)
            VStack(spacing: 10) {
                Text(title).font(.title.weight(.bold)).multilineTextAlignment(.center)
                Text(message).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal)
            if app.ai.status == .notEnabled {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Open Settings").font(.headline).frame(maxWidth: 320).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
            }
            if app.ai.status == .downloading {
                ProgressView("Downloading Apple Intelligence…")
            }
            Spacer()
            Button("Continue with limited features", action: continueAnyway)
                .font(.subheadline)
            Text("Search, barcode scanning and tracking work without AI.")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.bottom)
        }
        .padding()
    }

    private var title: String {
        switch app.ai.status {
        case .notEnabled: "Turn on Apple Intelligence"
        case .downloading: "Almost ready"
        case .unsupportedDevice: "Dailyhale's AI needs Apple Intelligence"
        default: "Apple Intelligence unavailable"
        }
    }

    private var message: String {
        switch app.ai.status {
        case .notEnabled: "Dailyhale's meal recognition runs privately on your iPhone with Apple Intelligence. It's free, with no account. Turn it on in Settings › Apple Intelligence & Siri."
        case .downloading: "Your device is downloading the Apple Intelligence model. This happens once and usually takes a few minutes on Wi-Fi."
        case .unsupportedDevice: "AI logging requires iPhone 15 Pro or later, or an iPad with M1 or later."
        default: "Try again in a moment."
        }
    }
}

/// Wraps content in a NavigationStack unless it is pushed inside another one.
struct MaybeStack<Content: View>: View {
    var embedded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        if embedded { content } else { NavigationStack { content } }
    }
}

/// Sidebar on iPad; a bottom tab bar on iPhone so content can use the full width, including on iPhone Duo.
private struct TabStyle: ViewModifier {
    var isPad: Bool

    func body(content: Content) -> some View {
        if isPad { content.tabViewStyle(.sidebarAdaptable) } else { content.tabViewStyle(.tabBarOnly) }
    }
}
