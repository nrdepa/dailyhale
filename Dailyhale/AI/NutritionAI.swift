import Foundation
import FoundationModels
import CoreGraphics
import Vision
import Observation

/// A meal estimate the user can review, edit and save.
struct MealDraft: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var items: [Ingredient]
    var meal: MealSlot = .suggested()
    var source: EntrySource = .ai
    var photo: Data?
    var note: String = ""

    var total: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }
    var grams: Double { items.reduce(0) { $0 + $1.grams } }
    var verifiedShare: Double {
        let kcal = total.kcal
        guard kcal > 0 else { return 0 }
        return items.filter(\.verified).reduce(0) { $0 + $1.nutrients.kcal } / kcal
    }
}

/// All AI in Dailyhale runs through Apple Intelligence: on-device by default (free, private, offline).
/// Photo understanding uses the on-device model when it supports vision, otherwise Apple's
/// Private Cloud Compute model, which is also free and keeps data private.
@Observable
final class NutritionAI {
    enum Status: Equatable {
        case ready
        case notEnabled
        case downloading
        case unsupportedDevice
        case unknown
    }

    enum AIError: LocalizedError {
        case unavailable
        case nothingRecognized

        var errorDescription: String? {
            switch self {
            case .unavailable: "Apple Intelligence isn't available right now."
            case .nothingRecognized: "Dailyhale couldn't find any food in that. Try adding a few words."
            }
        }
    }

    /// Plain-language text for any AI error, for the Log sheet and meal review.
    static func message(for error: Error) -> String {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal:
                return "Couldn't estimate that one. Try describing the food another way, or search for it."
            case .contextSizeExceeded:
                return "That's a lot at once. Try one meal at a time."
            case .unsupportedLanguageOrLocale:
                return "Try describing the meal in English."
            default:
                return "Apple Intelligence is busy. Try again in a moment."
            }
        }
        return (error as? LocalizedError)?.errorDescription ?? "Something went wrong. Try again."
    }

    /// Plain-language text for a coach error. A blocked request gets a kind pointer to a professional.
    static func coachMessage(for error: Error) -> String {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal:
                return "I can't help with that one. For big changes to how you eat, a doctor or registered dietitian is the best person to ask."
            default: break
            }
        }
        return "Sorry, I couldn't answer that. Try asking another way."
    }

    private(set) var status: Status = .unknown
    private(set) var canSeePhotos = false
    private var sessions: [UUID: LanguageModelSession] = [:]
    private let database: FoodDatabase

    init(database: FoodDatabase = .shared) {
        self.database = database
        refreshStatus()
    }

    var isReady: Bool { status == .ready }

    func refreshStatus() {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: status = .ready
        case .unavailable(.appleIntelligenceNotEnabled): status = .notEnabled
        case .unavailable(.modelNotReady): status = .downloading
        case .unavailable(.deviceNotEligible): status = .unsupportedDevice
        default: status = .unknown
        }
        canSeePhotos = model.capabilities.contains(.vision) || PrivateCloudComputeLanguageModel().isAvailable
    }

    /// True when photo analysis would run on Apple's Private Cloud Compute instead of on device.
    var photosUseCloud: Bool {
        !SystemLanguageModel.default.capabilities.contains(.vision) && PrivateCloudComputeLanguageModel().isAvailable
    }

    func prewarm() {
        guard isReady else { return }
        LanguageModelSession(model: .default, instructions: Self.mealInstructions).prewarm()
    }

    // MARK: - Meal estimation

    /// Safety rules shared by every prompt (Foundation Models acceptable use: no dangerous output in medical domains,
    /// nothing that promotes self-harm, including disordered eating).
    /// Guardrails for advice (coach, suggestions, weekly review). Worded gently on purpose: blunt terms trip the
    /// model's own safety filter and make it refuse ordinary requests. Meal and label parsing don't include this,
    /// since they only turn food into numbers and never give advice.
    static let safety = """
        Keep all advice balanced, gentle and realistic. Never suggest eating fewer than 1,200 calories a day \
        (1,500 for men), fasting for more than 24 hours, or skipping meals to make up for eating more. If someone \
        mentions a health condition, pregnancy, or that they are struggling, keep your reply short and kind and \
        suggest they talk with a doctor or someone they trust. You are not a doctor. Do not use em dashes.
        """

    /// Greedy decoding: the same meal description gives the same items every time.
    static let steady = GenerationOptions(samplingMode: .greedy)

    static let mealInstructions = """
        You are Dailyhale, a precise nutrition assistant. Turn what the user ate into a list of foods with realistic \
        edible weights in grams. Rules:
        - If the meal is a well-known dish (biryani, pad thai, lasagna, burrito, ramen, sushi roll, curry), list the \
        dish as ONE item with the dish name, and list sides and drinks separately.
        - Otherwise split the meal into its components (e.g. toast, butter, eggs).
        - Only include foods the user mentioned or that are clearly visible. Never invent extras: add oil, butter, \
        dressing or sugar only when the user says so or the item is plainly fried/dressed in a photo.
        - Keep item names faithful to what the user said; do not add words like "with butter" on your own.
        - Keep the user's own amounts and units: "two eggs" is quantity 2, unit "large egg"; "a bowl of dal" is 1 bowl.
        - Use typical portion sizes when amounts are missing (1 cup cooked rice ≈ 158 g, 1 large egg ≈ 50 g, \
        1 slice bread ≈ 30 g, a restaurant curry ≈ 350 g, a latte ≈ 350 g).
        - Estimate kcal, protein, carbs and fat for each item for its weight.
        """

    /// Estimates a meal from a description and/or a photo, then grounds each item in the USDA database.
    func estimate(text: String, image: CGImage? = nil, photoData: Data? = nil) async throws -> MealDraft {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var session: LanguageModelSession
        let response: AIMeal

        if let image {
            let onDevice = SystemLanguageModel.default
            let note = trimmed.isEmpty ? "" : "The user adds: \(trimmed)"
            if onDevice.capabilities.contains(.vision) {
                session = LanguageModelSession(model: onDevice, instructions: Self.mealInstructions)
            } else if PrivateCloudComputeLanguageModel().isAvailable {
                session = LanguageModelSession(model: PrivateCloudComputeLanguageModel(), instructions: Self.mealInstructions)
            } else {
                // Fall back to on-device image classification, then reason over the labels as text.
                let labels = try await Self.foodLabels(in: image)
                guard isReady, !(labels.isEmpty && trimmed.isEmpty) else { throw AIError.nothingRecognized }
                session = LanguageModelSession(model: onDevice, instructions: Self.mealInstructions)
                response = try await session.respond(
                    to: "A meal photo shows: \(labels.joined(separator: ", ")). \(note) Estimate the meal.",
                    generating: AIMeal.self).content
                return try await finish(response, session: session, photo: photoData, source: .photo)
            }
            response = try await session.respond(generating: AIMeal.self) {
                "Identify every food and drink in this photo and estimate edible grams from the plate size. \(note)"
                Attachment(image)
            }.content
            return try await finish(response, session: session, photo: photoData, source: .photo)
        }

        guard isReady else { throw AIError.unavailable }
        guard !trimmed.isEmpty else { throw AIError.nothingRecognized }
        session = LanguageModelSession(model: .default, instructions: Self.mealInstructions)
        response = try await session.respond(to: "I ate: \(trimmed)", generating: AIMeal.self, options: Self.steady).content
        return try await finish(response, session: session, photo: nil, source: .ai)
    }

    /// Applies a follow-up correction ("add butter", "half portion") to an existing draft.
    func revise(_ draft: MealDraft, instruction: String) async throws -> MealDraft {
        guard isReady else { throw AIError.unavailable }
        let session = sessions[draft.id] ?? LanguageModelSession(model: .default, instructions: Self.mealInstructions)
        let current = draft.items.map { "\($0.name): \($0.amountText)" }.joined(separator: "; ")
        let response = try await session.respond(
            to: "The meal is currently: \(current). Correction from the user: \(instruction). Return the full corrected meal.",
            generating: AIMeal.self, options: Self.steady).content
        var updated = try await finish(response, session: session, photo: draft.photo, source: draft.source)
        updated.id = draft.id
        updated.meal = draft.meal
        sessions[draft.id] = session
        return updated
    }

    private func finish(_ meal: AIMeal, session: LanguageModelSession, photo: Data?, source: EntrySource) async throws -> MealDraft {
        guard !meal.items.isEmpty else { throw AIError.nothingRecognized }
        var items: [Ingredient] = []
        for item in meal.items {
            items.append(await ground(item))
        }
        let draft = MealDraft(title: meal.title, items: items, source: source, photo: photo)
        sessions[draft.id] = session
        return draft
    }

    /// Replaces the model's own numbers with USDA values when a confident match exists. When the user gave a
    /// household amount ("2 eggs"), the USDA measured weight for that unit replaces the model's gram guess.
    func ground(_ item: AIItem) async -> Ingredient {
        let aiNutrients = NutritionMath.reconciled(
            Nutrients(kcal: item.kcal, protein: item.protein, carbs: item.carbs, fat: item.fat))
        let hint = item.grams > 0 ? aiNutrients.kcal / item.grams * 100 : nil
        let unit = item.unit.trimmingCharacters(in: .whitespaces).lowercased()
        let quantity = item.quantity > 0 ? item.quantity : 1
        if let match = await database.bestMatch(for: item.name, kcalPer100Hint: hint) {
            var grams = item.grams
            if unit != "g", let portion = await database.portion(matching: unit, foodID: match.id) {
                grams = (portion.grams * quantity).rounded()
            }
            return Ingredient(name: item.name.capitalizedFirst, grams: grams.rounded(),
                              nutrients: match.nutrients(forGrams: grams), foodRef: match.ref, matchName: match.name,
                              quantity: unit == "g" ? nil : quantity, unit: unit == "g" ? nil : unit)
        }
        return Ingredient(name: item.name.capitalizedFirst, grams: item.grams.rounded(), nutrients: aiNutrients, foodRef: nil,
                          quantity: unit == "g" ? nil : quantity, unit: unit == "g" ? nil : unit)
    }

    func forget(_ draftID: UUID) { sessions[draftID] = nil }

    // MARK: - Nutrition labels

    func parseLabel(text: String) async throws -> AILabel {
        guard isReady else { throw AIError.unavailable }
        let session = LanguageModelSession(model: .default, instructions:
            "Extract the values from this nutrition facts label text. Use numbers per serving. Use 0 when a value is missing.")
        return try await session.respond(to: text, generating: AILabel.self).content
    }

    // MARK: - Coach

    func suggestions(remaining: Nutrients, preferences: String) async throws -> [AISuggestion] {
        guard isReady else { throw AIError.unavailable }
        let session = LanguageModelSession(model: .default, instructions:
            "You are a friendly, practical nutrition coach. Suggest simple, balanced, realistic meals people can actually make or buy. If little or no budget remains, suggest a light, nourishing option rather than skipping food. " + Self.safety)
        let prompt = """
            Remaining today: \(Int(remaining.kcal)) kcal, \(Int(remaining.protein)) g protein, \
            \(Int(remaining.carbs)) g carbs, \(Int(remaining.fat)) g fat. \(preferences)
            Suggest 3 options that fit.
            """
        return try await session.respond(to: prompt, generating: AISuggestions.self).content.ideas
    }

    /// A short, encouraging, data-grounded review written on device.
    func weeklyReview(summary: String) async throws -> String {
        guard isReady else { throw AIError.unavailable }
        let session = LanguageModelSession(model: .default, instructions: """
            You are Dailyhale's coach. Write 3 short bullet points (under 20 words each) reviewing the user's week: one win, \
            one pattern to watch, one specific tip for next week. Be warm and concrete. Celebrate consistency, not restriction. \
            Never give medical advice.
            """ + "\n" + Self.safety)
        return try await session.respond(to: summary).content
    }

    /// Starts a chat session for nutrition questions; it can look up real USDA values.
    func makeCoachSession(context: String) -> LanguageModelSession {
        LanguageModelSession(model: .default, tools: [FoodLookupTool()], instructions: """
            You are Dailyhale's nutrition coach. Answer briefly, warmly and practically, in plain sentences.
            Rules:
            - For any specific food or dish, call lookupFood with the exact name the user used.
            - Only describe ingredients that lookupFood lists for that exact dish. If it reports no exact entry, \
            say so and give an estimate based on how the dish is traditionally made, clearly labeled as an estimate.
            - Never invent ingredients. Regional dishes differ: for example Hyderabadi biryani has no potatoes, \
            while Kolkata biryani does.
            - Give calories per typical serving as well as per 100 g when you can.
            - Do not use em dashes. Never diagnose or give medical advice; suggest a professional for medical issues.
            - Keep answers short and practical, and point people back to their own day and goals.
            \(Self.safety)
            Context about the user today: \(context)
            """)
    }

    // MARK: - Vision fallback

    static func foodLabels(in image: CGImage) async throws -> [String] {
        let request = ClassifyImageRequest()
        let observations = try await request.perform(on: image)
        return observations
            .filter { $0.confidence > 0.15 }
            .prefix(8)
            .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
