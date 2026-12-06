import SwiftUI
import SwiftData
import UIKit

// MARK: - Cards

/// A rounded content card. Uses Liquid Glass for floating content, a quiet material otherwise.
struct CardModifier: ViewModifier {
    var padding: CGFloat = 14
    var glass = false
    /// Fill the row height (used for side-by-side cards on wide screens).
    var stretch = false

    func body(content: Content) -> some View {
        if glass {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, maxHeight: stretch ? .infinity : nil, alignment: .topLeading)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
        } else {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, maxHeight: stretch ? .infinity : nil, alignment: .topLeading)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
        }
    }
}

extension View {
    func card(padding: CGFloat = 14, glass: Bool = false, stretch: Bool = false) -> some View {
        modifier(CardModifier(padding: padding, glass: glass, stretch: stretch))
    }
}

struct SectionTitle: View {
    var title: String
    var symbol: String?
    var trailing: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).foregroundStyle(.secondary)
            }
            Text(title).font(.headline)
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

// MARK: - Macros

struct MacroBar: View {
    var title: String
    var value: Double
    var target: Double
    var color: Color

    private var progress: Double { target > 0 ? value / target : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(Int(value.rounded()))").font(Theme.number(17, weight: .bold))
                    .contentTransition(.numericText(value: value))
                Text("/ \(Int(target)) g").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color.gradient)
                        .frame(width: max(6, geo.size.width * min(progress, 1)))
                }
            }
            .frame(height: 7)
            .animation(.spring(response: 0.6, dampingFraction: 0.85), value: progress)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(Int(value)) of \(Int(target)) grams")
    }
}

struct MacroChips: View {
    var nutrients: Nutrients
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            chip("P", nutrients.protein, Theme.protein)
            chip("C", nutrients.carbs, Theme.carbs)
            chip("F", nutrients.fat, Theme.fat)
        }
        .font(compact ? .caption2 : .caption)
    }

    private func chip(_ letter: String, _ grams: Double, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(letter) \(Int(grams.rounded()))g").monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityLabel("\(letter == "P" ? "Protein" : letter == "C" ? "Carbs" : "Fat") \(Int(grams)) grams")
    }
}

// MARK: - Nutrition facts

struct NutrientRow: View {
    var title: String
    var value: Double?
    var unit: String
    var indent = false
    var bold = false

    var body: some View {
        HStack {
            Text(title)
                .font(bold ? .body.weight(.semibold) : .body)
                .padding(.leading, indent ? 16 : 0)
                .foregroundStyle(indent ? .secondary : .primary)
            Spacer()
            Text(value.map { $0.formatted(.number.precision(.fractionLength(0...1))) + " " + unit } ?? "N/A")
                .monospacedDigit()
                .foregroundStyle(bold ? .primary : .secondary)
        }
    }
}

struct EstimateBadge: View {
    var verified: Bool

    var body: some View {
        Label(verified ? "USDA" : "estimate", systemImage: verified ? "checkmark.seal.fill" : "sparkles")
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(verified ? Theme.accent : Theme.accent)
            .background((verified ? Theme.accent : Theme.accent).opacity(0.12), in: .capsule)
            .accessibilityLabel(verified ? "Verified with USDA data" : "AI estimate")
    }
}

// MARK: - Helpers

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        }
    }
}

extension Date {
    var dayTitle: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Today" }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        if cal.isDateInTomorrow(self) { return "Tomorrow" }
        return formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}

/// Formats body weight in the user's unit system.
struct WeightFormatter {
    var units: UnitSystem

    func string(_ kg: Double, decimals: Int = 1) -> String {
        let value = units == .metric ? kg : NutritionMath.kgToLb(kg)
        return value.formatted(.number.precision(.fractionLength(decimals))) + (units == .metric ? " kg" : " lb")
    }

    func value(_ kg: Double) -> Double { units == .metric ? kg : NutritionMath.kgToLb(kg) }
    func toKg(_ value: Double) -> Double { units == .metric ? value : NutritionMath.lbToKg(value) }
    var unit: String { units == .metric ? "kg" : "lb" }
}

// MARK: - Quantity

/// Large amount picker: "−  2 large eggs  +" with quick chips, for counting things the way people do.
struct QuantityControl: View {
    @Binding var quantity: Double
    /// Singular unit, e.g. "large egg", "cup", "serving".
    var unit: String
    var gramsText: String?
    var range: ClosedRange<Double> = 0.25...20

    private var step: Double { quantity < 1 ? 0.25 : (quantity < 3 ? 0.5 : 1) }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 20) {
                stepButton("minus", enabled: quantity > range.lowerBound) {
                    quantity = max(range.lowerBound, quantity - (quantity <= 1 ? 0.25 : (quantity <= 3 ? 0.5 : 1)))
                }
                VStack(spacing: 2) {
                    Text(Measure.quantityText(quantity))
                        .font(Theme.number(44, weight: .bold))
                        .contentTransition(.numericText(value: quantity))
                        .frame(minWidth: 90)
                    Text([Measure.unitText(unit, quantity: quantity), gramsText].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                stepButton("plus", enabled: quantity < range.upperBound) {
                    quantity = min(range.upperBound, quantity + step)
                }
            }
            HStack(spacing: 8) {
                ForEach([0.5, 1, 2, 3, 4], id: \.self) { value in
                    Button {
                        quantity = value
                    } label: {
                        Text(Measure.quantityText(value))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(quantity == value ? Color.white : Color.primary)
                            .background(quantity == value ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(.tertiarySystemFill)), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(Measure.quantityText(value)) \(Measure.unitText(unit, quantity: value))")
                }
            }
        }
        .animation(.snappy, value: quantity)
        .sensoryFeedback(.selection, trigger: quantity)
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(Measure.quantityText(quantity)) \(Measure.unitText(unit, quantity: quantity))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: quantity = min(range.upperBound, quantity + step)
            case .decrement: quantity = max(range.lowerBound, quantity - step)
            @unknown default: break
            }
        }
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 52, height: 52)
                .foregroundStyle(enabled ? Theme.accent : Color.secondary)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(symbol == "plus" ? "More" : "Less")
    }
}

// MARK: - Shelves

extension View {
    /// Apple Music-style horizontal shelf: scrolls edge to edge of its container, with the first item aligned to
    /// the content margin. Pass the container's horizontal padding.
    /// Clipped to its layout bounds so it never scrolls under a side tab rail (closed iPhone Duo) or into a
    /// curved screen corner; scroll views otherwise draw into the safe area.
    func shelf(inset: CGFloat) -> some View {
        self
            .contentMargins(.horizontal, inset, for: .scrollContent)
            .clipShape(.rect) // the scroll view's own (widened) frame, before the negative padding
            .padding(.horizontal, -inset)
    }
}

// MARK: - Profile button

/// The profile avatar in the top-right toolbar, on every tab, like Apple Health and the App Store.
struct ProfileToolbar: ViewModifier {
    @Environment(AppModel.self) private var app
    @Query private var profiles: [Profile]

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { app.showProfile = true } label: {
                    AvatarView(profile: profiles.first, size: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Profile and settings")
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }
}

extension View {
    func profileToolbar() -> some View { modifier(ProfileToolbar()) }
}

/// Two cards side by side with equal heights.
struct EqualRow<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            leading.frame(maxHeight: .infinity, alignment: .top)
            trailing.frame(maxHeight: .infinity, alignment: .top)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
