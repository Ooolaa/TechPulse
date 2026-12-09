import SwiftData
import Foundation

@Model
final class Article {
    @Attribute(.unique) var guid: String
    var title: String
    var content: String          // full text cached for offline
    var summary: String?         // see `summaryIsModelWritten` for how
    /// Whether a language model wrote `summary`, or the app took the article's
    /// opening sentences.
    ///
    /// Recorded because the two are not the same thing and the screen was
    /// calling both of them "generated on-device" (#86). On hardware without
    /// Apple Intelligence — an A16, say — the model branch never runs, so every
    /// summary is the opening lines and the card was overstating every one.
    ///
    /// Defaults to `false`, which is also what lightweight migration gives rows
    /// written before this existed. That is the safe direction: an extractive
    /// summary mislabelled as extractive costs nothing, and a model claim we
    /// cannot substantiate is the thing being fixed.
    var summaryIsModelWritten: Bool = false
    /// The Easy version, kept once written: the on-device model takes
    /// seconds a part, too long to repeat on every open. Cleared when the full
    /// text replaces a feed snippet. Nil on rows from before this existed.
    var easyStory: String?
    var easyBody: String?
    var publishedAt: Date
    var sourceName: String
    var link: String?            // original URL, for opening in the browser
    var addedAt: Date?           // when WE cached it — drives the 30/day intake cap
    var fullTextAttemptedAt: Date?   // one full-text fetch attempt per article
    var isRead: Bool
    var readAt: Date?
    @Relationship var concepts: [Concept]

    init(guid: String, title: String, content: String,
         publishedAt: Date, sourceName: String, link: String? = nil) {
        self.guid = guid
        self.title = title
        self.content = content
        self.summary = nil
        self.publishedAt = publishedAt
        self.sourceName = sourceName
        self.link = link
        self.addedAt = .now
        self.isRead = false
        self.readAt = nil
        self.concepts = []
    }
}
