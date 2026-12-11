import Foundation

struct ParsedFeedItem {
    var guid = ""
    var title = ""
    var link = ""
    var content = ""
    var publishedAt: Date?
}

/// What one document turned out to be.
///
/// The two halves are separate because "no entries" and "not a feed" are
/// different answers, and a caller deciding whether a URL is worth subscribing
/// to needs them apart (#58): a brand-new feed that has published nothing is
/// still a feed, and an HTML page that happens to parse as XML is not one
/// however many `<item>`-shaped things it contains.
struct ParsedFeed {
    let items: [ParsedFeedItem]

    /// Whether the document's **root** element announced itself as a feed —
    /// `<rss>`, `<feed>` or RDF. The root rather than any element anywhere,
    /// because a page is free to contain the word and a feed is not free to
    /// bury its own root.
    let isFeedDocument: Bool
}

/// Tolerant feed parser: handles RSS 2.0 (`<item>`), Atom (`<entry>`)
/// and RSS 1.0/RDF, which covers all seeded sources.
final class RSSParser: NSObject, XMLParserDelegate {
    private var items: [ParsedFeedItem] = []
    private var current: ParsedFeedItem?
    private var buffer = ""

    /// The root element's name, or nil while nothing has been opened yet.
    private var root: String?

    /// The three roots a feed can have. RDF arrives as `RDF`; the comparison is
    /// lowercased, as every other element name here is.
    private static let feedRoots: Set<String> = ["rss", "feed", "rdf"]

    /// Everything one document is, in one parse.
    static func read(_ data: Data) -> ParsedFeed {
        let delegate = RSSParser()
        let parser = XMLParser(data: data)
        // Security: never resolve external entities (XXE / billion-laughs).
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        parser.parse()
        return ParsedFeed(items: delegate.items,
                          isFeedDocument: delegate.root.map(feedRoots.contains) ?? false)
    }

    /// The items alone, for the callers that only ever wanted those. A wrapper
    /// over `read`, so there is one parse and one reading of what a feed is.
    static func parse(_ data: Data) -> [ParsedFeedItem] {
        read(data).items
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        if root == nil { root = name }
        if name == "item" || name == "entry" {
            current = ParsedFeedItem()
        } else if current != nil {
            buffer = ""
            // Atom links carry the URL in an href attribute.
            if name == "link", let href = attributeDict["href"], current?.link.isEmpty == true {
                current?.link = href
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        buffer += String(data: CDATABlock, encoding: .utf8) ?? ""
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.lowercased()
        guard var item = current else { return }
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "item", "entry":
            if item.guid.isEmpty { item.guid = item.link.isEmpty ? item.title : item.link }
            if !item.title.isEmpty { items.append(item) }
            current = nil
            return
        case "title":
            item.title = text
        case "guid", "id":
            item.guid = text
        case "link":
            if item.link.isEmpty { item.link = text }
        case "description", "summary":
            if item.content.isEmpty { item.content = Self.droppingArxivPreamble(text) }
        case "content:encoded", "content":
            if text.count > item.content.count { item.content = text }
        case "pubdate", "published", "updated", "dc:date":
            if item.publishedAt == nil { item.publishedAt = Self.parseDate(text) }
        default:
            break
        }
        current = item
        buffer = ""
    }

    /// arXiv's RSS opens every description with "arXiv:2611.33197v1 Announce
    /// Type: new Abstract:", which would otherwise lead every card preview and
    /// the extractive summary. Anything else passes through unchanged.
    static func droppingArxivPreamble(_ text: String) -> String {
        guard let match = text.firstMatch(of: #/^\s*arXiv:\S+\s+Announce Type:\s*\S+\s+Abstract:\s*/#) else {
            return text
        }
        return String(text[match.range.upperBound...])
    }

    // MARK: Date parsing — RFC 822 (RSS) and ISO 8601 (Atom)

    private static let rfc822: [DateFormatter] = {
        ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz",
         "dd MMM yyyy HH:mm:ss Z"].map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            return formatter
        }
    }()

    static func parseDate(_ string: String) -> Date? {
        for formatter in rfc822 {
            if let date = formatter.date(from: string) { return date }
        }
        return (try? Date(string, strategy: .iso8601))
            ?? (try? Date(string, strategy: .iso8601.time(includingFractionalSeconds: true)))
    }
}

extension String {
    /// RSS descriptions arrive as HTML; strip tags and decode entities for display.
    var strippingHTML: String {
        replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .decodingHTMLEntities
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Resolve HTML character references, in one pass.
    ///
    /// This used to be a chain of `replacingOccurrences` over six named
    /// entities, which was wrong twice. It had no numeric case at all, so a
    /// curly apostrophe — far and away the most common entity in a real
    /// headline — reached the feed verbatim: *Nvidia&#8217;s*. And a chain
    /// cannot get the ordering right in principle. Decoding `&amp;` first turns
    /// `&amp;#8217;`, which is a literal "&#8217;" in the source, into an
    /// apostrophe; decoding it last leaves a stray `&amp;` inside anything an
    /// earlier pass produced. One scan that resolves each reference exactly
    /// once is the only ordering that is not wrong in one direction or the
    /// other.
    ///
    /// Unknown named references are left exactly as they are. A feed is
    /// attacker-controlled (see `SelectableText`, where data detectors are off
    /// for the same reason), and guessing at an entity we do not know is how
    /// you turn someone else's text into something we did not intend. Note the
    /// order in `strippingHTML` is deliberate too: tags are stripped *before*
    /// this runs, so `&lt;script&gt;` decodes to a plain string that is only
    /// ever drawn as text and never re-parsed as markup.
    var decodingHTMLEntities: String {
        guard contains("&") else { return self }        // the overwhelming case

        let named: [String: String] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
            "nbsp": "\u{00A0}", "ndash": "–", "mdash": "—", "hellip": "…",
            "lsquo": "\u{2018}", "rsquo": "\u{2019}",
            "ldquo": "\u{201C}", "rdquo": "\u{201D}",
        ]

        var out = ""
        out.reserveCapacity(count)
        var rest = Substring(self)

        while let start = rest.firstIndex(of: "&") {
            out += rest[rest.startIndex..<start]
            let after = rest.index(after: start)
            // A reference is short; anything longer is an ampersand in prose.
            let window = rest[after...].prefix(12)
            guard let semi = window.firstIndex(of: ";") else {
                out.append("&")
                rest = rest[after...]
                continue
            }

            let body = rest[after..<semi]
            var decoded: String?
            if body.hasPrefix("#") {
                let digits = body.dropFirst()
                let scalar: UInt32?
                if digits.first == "x" || digits.first == "X" {
                    scalar = UInt32(digits.dropFirst(), radix: 16)
                } else {
                    scalar = UInt32(digits, radix: 10)
                }
                decoded = scalar.flatMap(Unicode.Scalar.init).map(String.init)
            } else {
                decoded = named[String(body)]
            }

            if let decoded {
                out += decoded
                rest = rest[rest.index(after: semi)...]
            } else {
                // Not a reference we know. Emit the ampersand and carry on from
                // just after it, so a later "&" in the same run still resolves.
                out.append("&")
                rest = rest[after...]
            }
        }
        out += rest
        return out
    }
}
