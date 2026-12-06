import SwiftUI
import SwiftData
import FoundationModels

/// On-device nutrition coach: a weekly review plus a chat that can look up real USDA values.
struct CoachView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query private var recentEntries: [FoodEntry]

    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var session: LanguageModelSession?
    @State private var streaming = false
    @State private var review: String?
    @State private var reviewLoading = false
    @FocusState private var inputFocused: Bool

    var embedded = false

    init(embedded: Bool = false) {
        self.embedded = embedded
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: .now)!
        _recentEntries = Query(filter: #Predicate<FoodEntry> { $0.date >= cutoff }, sort: \.date)
    }

    private let starters = [
        "How much protein should I eat?",
        "A high-protein Indian dinner under 600 kcal",
        "Healthy snacks under 200 calories",
        "Is my weight-loss pace safe?",
    ]

    var body: some View {
        MaybeStack(embedded: embedded) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        reviewCard
                        if messages.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Ask anything").font(.headline)
                                ForEach(starters, id: \.self) { starter in
                                    Button { send(starter) } label: {
                                        HStack {
                                            Text(starter).multilineTextAlignment(.leading)
                                            Spacer()
                                            Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                                        }
                                        .font(.subheadline)
                                        .padding(14)
                                        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        ForEach(messages) { message in
                            ChatBubble(message: message).id(message.id)
                        }
                    }
                    .padding()
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.last?.text) {
                    if let id = messages.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Coach")
            .toolbar {
                if !messages.isEmpty {
                    Button("New chat", systemImage: "square.and.pencil") {
                        messages = []
                        session = nil
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { composer }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField(app.ai.isReady ? "Ask your coach…" : "Turn on Apple Intelligence to chat", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit { send(input) }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
            Button { send(input) } label: {
                Image(systemName: streaming ? "ellipsis" : "arrow.up")
                    .font(.body.weight(.bold))
                    .frame(width: 44, height: 44)
                    .symbolEffect(.variableColor.iterative, isActive: streaming)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .tint(Theme.accent)
            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || streaming || !app.ai.isReady)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Weekly review", systemImage: "sparkles.rectangle.stack")
                    .font(.headline).foregroundStyle(Theme.accent)
                Spacer()
                if reviewLoading { ProgressView() }
            }
            if let review {
                Text(review).font(.subheadline)
            } else {
                Text("A private summary of your last 7 days, written on your device.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button("Write my review") { Task { await loadReview() } }
                    .buttonStyle(.glass)
                    .disabled(!app.ai.isReady || reviewLoading || recentEntries.isEmpty)
                if recentEntries.isEmpty {
                    Text("Log a few meals first.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .card(glass: true)
    }

    // MARK: Logic

    private var todayContext: String {
        let summary = context.summary()
        guard let profile = profiles.first else { return "" }
        return """
            Goal: \(profile.goal.title), target \(Int(summary.plan.calories)) kcal/day, protein \(Int(summary.plan.macros.protein)) g. \
            Eaten today: \(Int(summary.eaten.kcal)) kcal, \(Int(summary.eaten.protein)) g protein. \
            Weight \(Int(weights.last?.kg ?? profile.startWeightKg)) kg, goal \(Int(profile.goalWeightKg)) kg, pace \(profile.pacePercent)%/week.
            """
    }

    private func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !streaming, app.ai.isReady else { return }
        input = ""
        messages.append(ChatMessage(role: .user, text: text))
        let reply = ChatMessage(role: .coach, text: "")
        messages.append(reply)
        streaming = true
        let session = self.session ?? app.ai.makeCoachSession(context: todayContext)
        self.session = session
        Task {
            defer { streaming = false }
            do {
                for try await snapshot in session.streamResponse(to: text) {
                    update(reply.id, text: snapshot.content)
                }
            } catch {
                update(reply.id, text: NutritionAI.coachMessage(for: error))
            }
        }
    }

    private func update(_ id: UUID, text: String) {
        if let index = messages.firstIndex(where: { $0.id == id }) { messages[index].text = text }
    }

    private func loadReview() async {
        reviewLoading = true
        defer { reviewLoading = false }
        let byDay = Dictionary(grouping: recentEntries, by: { Calendar.current.startOfDay(for: $0.date) })
        let days = byDay.keys.sorted().map { day -> String in
            let items = byDay[day] ?? []
            let kcal = items.reduce(0) { $0 + $1.kcal }
            let protein = items.reduce(0) { $0 + $1.protein }
            return "\(day.formatted(.dateTime.weekday(.abbreviated))): \(Int(kcal)) kcal, \(Int(protein)) g protein, foods: \(items.prefix(6).map(\.name).joined(separator: ", "))"
        }
        let summary = todayContext + "\nLast 7 days:\n" + days.joined(separator: "\n")
        review = try? await app.ai.weeklyReview(summary: summary)
        if review == nil { review = "Couldn't write a review right now. Try again later." }
    }
}

struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, coach }
    let id = UUID()
    var role: Role
    var text: String
}

private struct ChatBubble: View {
    var message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 48) }
            Group {
                if message.text.isEmpty {
                    ProgressView().padding(.vertical, 4)
                } else {
                    Text(LocalizedStringKey(message.text))
                        .textSelection(.enabled)
                }
            }
            .font(.body)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .foregroundStyle(message.role == .user ? .white : .primary)
            .background {
                if message.role == .user {
                    RoundedRectangle(cornerRadius: 22).fill(Theme.accent.gradient)
                } else {
                    RoundedRectangle(cornerRadius: 22).fill(Color(.secondarySystemGroupedBackground))
                }
            }
            if message.role == .coach { Spacer(minLength: 48) }
        }
    }
}
