import SwiftUI

/// Dailyhale's design tokens: one accent (Porsche-inspired Carmine Red) on Apple's neutral system grays,
/// in the restrained style of Apple's Workout and Fitness apps.
/// Nonisolated: every token is an immutable, Sendable value, so views can read them from any context.
nonisolated enum Theme {
    /// Carmine Red. Deeper in light mode, slightly brighter in dark mode for contrast.
    static let accent = Color(light: Color(red: 0.66, green: 0.04, blue: 0.11), dark: Color(red: 0.88, green: 0.17, blue: 0.22))
    static let accentDeep = Color(light: Color(red: 0.50, green: 0.02, blue: 0.08), dark: Color(red: 0.70, green: 0.08, blue: 0.14))
    static let calories = accent
    static let caloriesEnd = Color(light: Color(red: 0.82, green: 0.16, blue: 0.20), dark: Color(red: 1.0, green: 0.36, blue: 0.38))
    // Data colors chosen to sit well with Carmine and stay distinct from Apple Health and Fitness.
    /// Protein: deep teal, Carmine's complement.
    static let protein = Color(light: Color(red: 0.11, green: 0.50, blue: 0.48), dark: Color(red: 0.31, green: 0.75, blue: 0.70))
    /// Carbs: warm amber.
    static let carbs = Color(light: Color(red: 0.80, green: 0.53, blue: 0.12), dark: Color(red: 0.95, green: 0.71, blue: 0.29))
    /// Fat: muted plum.
    static let fat = Color(light: Color(red: 0.48, green: 0.31, blue: 0.60), dark: Color(red: 0.71, green: 0.56, blue: 0.82))
    /// Water: slate blue.
    static let water = Color(light: Color(red: 0.16, green: 0.42, blue: 0.70), dark: Color(red: 0.38, green: 0.62, blue: 0.90))
    static let caffeine = Color(uiColor: .secondaryLabel)
    static let fasting = Color(light: Color(red: 0.30, green: 0.30, blue: 0.52), dark: Color(red: 0.58, green: 0.58, blue: 0.85))
    static let weight = accent

    static var calorieGradient: AngularGradient {
        AngularGradient(colors: [accentDeep, caloriesEnd, accentDeep], center: .center)
    }

    static func number(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

extension Color {
    /// Dynamic light/dark color. The provider runs on SwiftUI's render thread, so it must not be main-actor isolated.
    nonisolated init(light: Color, dark: Color) {
        #if canImport(UIKit)
        let lightColor = UIColor(light)
        let darkColor = UIColor(dark)
        self.init(uiColor: Self.dynamic(light: lightColor, dark: darkColor))
        #else
        self = light
        #endif
    }

    #if canImport(UIKit)
    nonisolated private static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light }
    }
    #endif
}

/// Animated progress ring. Overflows past 100% draw a second lap in a deeper tone.
struct ProgressRing<Style: ShapeStyle>: View {
    var progress: Double
    var lineWidth: CGFloat = 14
    var style: Style
    var track: Color = .primary.opacity(0.08)

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(style, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: lineWidth * 0.55, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: progress)
        .accessibilityElement()
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}

extension Double {
    var kcalText: String { formatted(.number.precision(.fractionLength(0))) }
    var gramsText: String { self < 10 && self > 0 ? formatted(.number.precision(.fractionLength(0...1))) + " g" : formatted(.number.precision(.fractionLength(0))) + " g" }
}

/// App details.
enum AppInfo {
    static let name = "Dailyhale"
    static let developer = "Nikhil Reddy Depa"
    static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
