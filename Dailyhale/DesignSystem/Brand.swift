import SwiftUI
import SwiftData

/// Dailyhale's mark: a person with arms raised inside an Activity-style calorie ring.
/// Drawn with paths (not SF Symbols) so it can double as the app's logo.
struct BrandMark: View {
    var size: CGFloat = 96
    var progress: Double = 0.78
    var animated = false
    @State private var shown = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.calories.opacity(0.18), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: animated && !shown ? 0 : progress)
                .stroke(Theme.calorieGradient, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            PersonGlyph()
                .fill(LinearGradient(colors: [Theme.caloriesEnd, Theme.accentDeep], startPoint: .top, endPoint: .bottom))
                .padding(size * 0.2)
        }
        .frame(width: size, height: size)
        .onAppear {
            guard animated else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85).delay(0.1)) { shown = true }
        }
        .accessibilityHidden(true)
    }
}

/// The Dailyhale figure: the same proportioned silhouette used by the water gauge.
nonisolated struct PersonGlyph: Shape {
    func path(in rect: CGRect) -> Path { BodySilhouette(build: .male).path(in: rect) }
}

/// The user's photo, or their initials, or the Dailyhale mark.
struct AvatarView: View {
    var profile: Profile?
    var size: CGFloat = 36

    var body: some View {
        Group {
            if let data = profile?.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let initials = profile?.initials, !initials.isEmpty {
                Text(initials)
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Theme.caloriesEnd, Theme.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                PersonGlyph()
                    .fill(.white)
                    .padding(size * 0.16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(LinearGradient(colors: [Theme.caloriesEnd, Theme.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: size > 60 ? 3 : 1))
        .shadow(color: .black.opacity(size > 60 ? 0.18 : 0.08), radius: size > 60 ? 16 : 4, y: size > 60 ? 8 : 2)
        .accessibilityLabel(profile?.name.isEmpty == false ? "Profile, \(profile!.name)" : "Profile")
    }
}

/// "Welcome back" greeting on cold launch. The avatar then glides into its place in the Today header,
/// so the user sees their day within about a second and a half. Tap anywhere to skip.
struct WelcomeOverlay: View {
    var profile: Profile?
    /// Global frame of the header avatar to land on (zero if unknown).
    var target: CGRect
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var phase = 0 // 0 appearing, 1 greeting, 2 leaving
    @State private var started = false

    private let bigSize: CGFloat = 88
    private var hasName: Bool { !(profile?.firstName.isEmpty ?? true) }

    var body: some View {
        GeometryReader { geo in
            let full = geo.frame(in: .global)
            let center = CGPoint(x: full.width / 2, y: full.height / 2 - 30)
            let landing = target == .zero
                ? CGPoint(x: full.width - 40, y: 60)
                : CGPoint(x: target.midX - full.minX, y: target.midY - full.minY)
            let flying = phase == 2 && !reduceMotion
            let landSize = max(target.width, 38)

            ZStack {
                LinearGradient(colors: [Color(.secondarySystemBackground), Color(.systemBackground)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .opacity(phase == 2 ? 0 : 1)

                // Laurels frame the avatar and greeting together, like an award badge.
                ForEach([false, true], id: \.self) { trailing in
                    Image(systemName: trailing ? "laurel.trailing" : "laurel.leading")
                        .font(.system(size: 150, weight: .light))
                        .foregroundStyle(Color(uiColor: .systemGray3))
                        .scaleEffect(phase == 1 ? 1 : 0.8, anchor: trailing ? .leading : .trailing)
                        .rotationEffect(.degrees(phase == 1 ? 0 : (trailing ? -10 : 10)))
                        .opacity(phase == 1 ? 1 : 0)
                        .position(x: center.x + (trailing ? 1 : -1) * 128, y: center.y + 34)
                }

                VStack(spacing: 0) {
                    if hasName {
                        Text("Welcome back")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text(profile!.firstName)
                            .font(.system(size: 30, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    } else {
                        Text("Welcome back")
                            .font(.system(size: 24, weight: .bold))
                    }
                }
                .frame(width: 180)
                .opacity(phase == 1 ? 1 : 0)
                .offset(y: phase == 0 ? 8 : 0)
                .position(x: center.x, y: center.y + bigSize / 2 + (hasName ? 36 : 26))

                AvatarView(profile: profile, size: flying ? landSize : bigSize)
                    .scaleEffect(phase == 0 ? 0.85 : 1)
                    .opacity(phase == 0 ? 0 : (phase == 2 && reduceMotion ? 0 : 1))
                    .position(flying ? landing : center)
            }
            .contentShape(.rect)
            .onTapGesture { finish(fast: true) }
        }
        .ignoresSafeArea()
        // Start only once the app is actually on screen; on a cold launch iOS is still busy before that.
        .task(id: scenePhase) {
            guard scenePhase == .active, !started else { return }
            started = true
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.smooth(duration: 0.35)) { phase = 1 }
            try? await Task.sleep(for: .milliseconds(1000))
            finish(fast: false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Welcome back \(profile?.firstName ?? "")")
    }

    private func finish(fast: Bool) {
        guard phase < 2 else { return }
        withAnimation(.spring(response: fast ? 0.35 : 0.5, dampingFraction: 0.86)) { phase = 2 }
        Task {
            try? await Task.sleep(for: .milliseconds(fast ? 300 : 450))
            onFinish()
        }
    }
}
