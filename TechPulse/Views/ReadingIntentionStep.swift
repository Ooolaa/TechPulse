import SwiftUI

/// Onboarding's third step, and the same control Settings shows: when reading
/// happens, and what the reader already does that it follows.
///
/// The routine is offered as suggestions rather than asked for blank, because
/// naming your own habit cold is harder than recognising one — and "something
/// else" is there because the four are a starting point, not the list.
struct ReadingIntentionStep: View {
    @Binding var intention: ReadingIntention
    /// Onboarding shows the whole step; Settings shows it under its own header.
    var showsHeading = true

    @State private var isWritingOwn = false
    @FocusState private var writingFocused: Bool

    private var time: Binding<Date> {
        Binding(
            get: {
                var components = DateComponents()
                components.hour = intention.hour
                components.minute = intention.minute
                return Calendar.current.date(from: components) ?? .now
            },
            set: { newValue in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                intention.hour = components.hour ?? 21
                intention.minute = components.minute ?? 0
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsHeading {
                Text("When do you read?")
                    .scaledFont(26, weight: .heavy, relativeTo: .title2)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, 22)
                Text("A habit sticks to one you already have. We'll nudge you then — and stay quiet on days you've already read.")
                    .scaledFont(14)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(3)
                    .padding(.top, 8)
            }

            FlowLayout(spacing: 8) {
                ForEach(ReadingIntention.suggestedRoutines, id: \.routine) { suggestion in
                    let routine = suggestion.routine
                    routineChip(routine.prefix(1).uppercased() + routine.dropFirst(),
                                isSelected: !isWritingOwn && intention.routine == routine) {
                        isWritingOwn = false
                        // Carries the hour with it — see `adopt`. A routine
                        // that did not move the clock is how "after my morning
                        // coffee" came to mean 9pm.
                        intention.adopt(routine: routine)
                    }
                }
                routineChip("Something else…", isSelected: isWritingOwn) {
                    isWritingOwn = true
                    // The reader's own words carry no hour we know, so the
                    // clock is left where it is for them to set.
                    intention.routine = ""
                    intention.isOn = true
                    writingFocused = true
                }
            }
            .padding(.top, showsHeading ? 18 : 4)

            if isWritingOwn {
                TextField("after the school run", text: Binding(
                    get: { intention.routine ?? "" },
                    set: { intention.routine = $0 }
                ))
                .focused($writingFocused)
                .scaledFont(15)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.cardBorder, lineWidth: 1))
                .padding(.top, 10)
                .accessibilityIdentifier("customRoutineField")
            }

            DatePicker("At", selection: time, displayedComponents: .hourAndMinute)
                .scaledFont(15, weight: .semibold)
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 14)
                .accessibilityIdentifier("intentionTime")

            if showsHeading { preview.padding(.top, 22) }
        }
    }

    /// What will actually arrive, in the shape it will arrive in — built from
    /// the same `ReadingReminder.copy` the notification uses, so the promise on
    /// screen cannot drift from the one the reader gets.
    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You'll see")
                .scaledFont(12, weight: .bold)
                .kerning(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Theme.textTertiary)

            let words = ReadingReminder.copy(for: intention, waiting: 3, streakDays: 0)
            HStack(alignment: .top, spacing: 11) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(Theme.stateLearning)
                    .frame(width: 38, height: 38)
                    .overlay(Text("TP").badgeGlyph(13, weight: .heavy)
                        .foregroundStyle(.white))
                VStack(alignment: .leading, spacing: 3) {
                    Text(words.title)
                        .scaledFont(14, weight: .bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text(words.body)
                        .scaledFont(13)
                        .foregroundStyle(Theme.textStrong)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.cardBorder, lineWidth: 1))

            Text("Nothing arrives on a day you have already read.")
                .scaledFont(12)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    /// The same chip the topics step uses — a selected one is the dark capsule
    /// with a tick, not a second visual language for the same gesture.
    private func routineChip(_ label: String, isSelected: Bool,
                             _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(isSelected ? "✓ \(label)" : label)
                .scaledFont(14, weight: .semibold)
                .foregroundStyle(isSelected ? Theme.card : Theme.textLabel)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(isSelected ? Theme.textPrimary : Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(isSelected ? .clear : Theme.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("routineChip")
    }
}
