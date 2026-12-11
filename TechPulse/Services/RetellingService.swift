import Foundation
import FoundationModels
import SwiftData

/// Writes the Easy version of an article with the on-device model. Nothing
/// leaves the phone, and there is no opt-in path: this is article text, which
/// ADR-0006 keeps on the device.
@MainActor
enum RetellingService {
    /// Easy needs the model and a real body: a feed snippet is a sentence or
    /// two, and retelling it adds nothing.
    static func isOffered(for article: Article) -> Bool {
        IntelligenceService.isModelAvailable
            && article.content.strippingHTML.count >= FullTextService.snippetThreshold
    }

    /// The story of the core idea, written once and kept on the Article.
    static func writeStory(for article: Article, context: ModelContext) async {
        guard isOffered(for: article), article.easyStory == nil else { return }
        let body = String(article.content.strippingHTML.prefix(3000))
        let session = LanguageModelSession(instructions: EasyRetelling.storyInstructions)
        guard let response = try? await session.respond(to: "\(article.title)\n\n\(body)") else { return }
        let story = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !story.isEmpty else { return }
        article.easyStory = story
        try? context.save()
    }

    /// Retells the body part by part, handing `onUpdate` the whole text so far
    /// as it streams. Each part gets a fresh session, so earlier parts don't
    /// fill the context. A part the model won't retell — its guardrails refuse
    /// some news text — is kept as written. Returns false when that happened,
    /// or when the task was cancelled: such a retelling is shown, not kept.
    static func retell(_ article: Article, context: ModelContext,
                       onUpdate: (String) -> Void) async -> Bool {
        let instructions = EasyRetelling.retellInstructions(
            glossary: EasyRetelling.glossary(for: article.concepts))
        var done = ""
        var complete = true
        for part in EasyRetelling.chunks(article.content.strippingHTML) {
            let before = done.isEmpty ? "" : done + "\n\n"
            var retold = ""
            do {
                let session = LanguageModelSession(instructions: instructions)
                for try await snapshot in session.streamResponse(to: part) {
                    retold = snapshot.content
                    onUpdate(before + retold)
                }
            } catch {
                retold = part
                complete = false
            }
            if Task.isCancelled { return false }
            done = before + retold.trimmingCharacters(in: .whitespacesAndNewlines)
            onUpdate(done)
        }
        guard complete, !done.isEmpty else { return false }
        article.easyBody = done
        try? context.save()
        return true
    }
}
