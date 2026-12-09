import SwiftUI
import SwiftData

/// Miso, the reading cat, at the top of Progress. Quizzes earn the coins;
/// the rules are `ReadingPet`'s. Meals are the only thing stored, on the
/// phone, because coins are counted from the quiz history itself.
struct ReadingPetCard: View {
    @Query(filter: #Predicate<LearningEvent> { $0.kind == "quizPassed" })
    private var passes: [LearningEvent]
    @AppStorage("readingPet.meals") private var meals = 0
    @AppStorage("readingPet.lastFed") private var lastFedStamp: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
    @State private var bounce: CGFloat = 1

    private var lastFed: Date? {
        lastFedStamp > 0 ? Date(timeIntervalSince1970: lastFedStamp) : nil
    }

    private var coins: Int {
        ReadingPet.coins(passes.map { .init(concept: $0.conceptName, date: $0.date) },
                         meals: meals, calendar: .current)
    }

    var body: some View {
        let stage = ReadingPet.stage(meals: meals)
        let mood = ReadingPet.mood(lastFed: lastFed, now: .now, calendar: .current)
        HStack(alignment: .center, spacing: 14) {
            cat(stage: stage, mood: mood)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Miso")
                        .scaledFont(17, weight: .heavy)
                        .foregroundStyle(Theme.textPrimary)
                    Text(stageName(stage))
                        .scaledFont(11, weight: .bold)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.newTint, in: Capsule())
                }
                Text(moodLine(mood))
                    .scaledFont(12.5)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.69),
                                                      Color(red: 0.96, green: 0.78, blue: 0.26),
                                                      Color(red: 0.79, green: 0.56, blue: 0.11)],
                                             center: UnitPoint(x: 0.35, y: 0.3),
                                             startRadius: 0, endRadius: 10))
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                    Text(coins == 1 ? "1 coin" : "\(coins) coins")
                        .scaledFont(13, weight: .bold)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    Button(action: feed) {
                        Text("Feed · \(ReadingPet.mealCost)")
                            .scaledFont(13, weight: .bold)
                            .foregroundStyle(coins >= ReadingPet.mealCost ? .white : Theme.textTertiary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(coins >= ReadingPet.mealCost ? Theme.stateLearningText : Theme.newTint,
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(coins < ReadingPet.mealCost)
                    .accessibilityIdentifier("feedPet")
                    .accessibilityHint(coins < ReadingPet.mealCost
                                       ? "Needs \(ReadingPet.mealCost) coins. Pass a quiz to earn them."
                                       : "Spends \(ReadingPet.mealCost) coins.")
                }
                Text("Pass a quiz to earn coins — each concept pays once a day.")
                    .scaledFont(11)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .techPulseCard()
        .sensoryFeedback(.success, trigger: meals)
        .accessibilityIdentifier("readingPet")
    }

    /// Body by stage and face by mood, drawn on one 240-point grid so any
    /// face sits on any body. A bigger stage takes more of the box.
    private func cat(stage: ReadingPet.Stage, mood: ReadingPet.Mood) -> some View {
        let size: CGFloat = switch stage {
        case .kitten: 106
        case .young: 112
        case .cat: 118
        case .big: 124
        }
        return ZStack {
            Image(bodyAsset(stage)).resizable().scaledToFit()
            Image(faceAsset(mood)).resizable().scaledToFit()
        }
        .frame(width: size, height: size)
        .scaleEffect(x: bounce, y: (breathing ? 1.025 : 1) * bounce, anchor: .bottom)
        .frame(width: 124, height: 124, alignment: .bottom)
        .accessibilityElement()
        .accessibilityLabel("Miso, \(stageName(stage).lowercased()), \(moodWord(mood))")
        .onAppear {
            guard !reduceMotion, mood != .asleep else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }

    private func feed() {
        guard coins >= ReadingPet.mealCost else { return }
        meals += 1
        lastFedStamp = Date.now.timeIntervalSince1970
        guard !reduceMotion else { return }
        bounce = 1.12
        withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { bounce = 1 }
    }

    private func bodyAsset(_ stage: ReadingPet.Stage) -> String {
        switch stage {
        case .kitten: "miso-body-kitten"
        case .young: "miso-body-young"
        case .cat: "miso-body-cat"
        case .big: "miso-body-big"
        }
    }

    private func faceAsset(_ mood: ReadingPet.Mood) -> String {
        switch mood {
        case .happy: "miso-face-happy"
        case .hungry: "miso-face-hungry"
        case .asleep: "miso-face-asleep"
        }
    }

    private func stageName(_ stage: ReadingPet.Stage) -> String {
        switch stage {
        case .kitten: "Kitten"
        case .young: "Young cat"
        case .cat: "Cat"
        case .big: "Big cat"
        }
    }

    private func moodWord(_ mood: ReadingPet.Mood) -> String {
        switch mood {
        case .happy: "happy"
        case .hungry: "hungry"
        case .asleep: "asleep"
        }
    }

    private func moodLine(_ mood: ReadingPet.Mood) -> String {
        switch mood {
        case .happy: "Happy — fed today."
        case .hungry where lastFed == nil: "Hungry for a first meal."
        case .hungry: "Hungry — a meal would help."
        case .asleep: "Asleep — a meal wakes Miso up."
        }
    }
}
