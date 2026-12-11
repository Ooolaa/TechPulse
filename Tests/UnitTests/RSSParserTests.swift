import Testing
import Foundation
@testable import TechPulse

@Suite("RSS parser")
struct RSSParserTests {

    @Test("parses RSS 2.0 items")
    func rss2() {
        let xml = """
        <?xml version="1.0"?>
        <rss version="2.0"><channel>
          <item>
            <title>Hello &amp; welcome</title>
            <link>https://example.com/a</link>
            <guid>guid-1</guid>
            <description><![CDATA[<p>Body <b>text</b> here.</p>]]></description>
            <pubDate>Mon, 06 Jul 2026 08:30:00 GMT</pubDate>
          </item>
        </channel></rss>
        """
        let items = RSSParser.parse(Data(xml.utf8))
        #expect(items.count == 1)
        #expect(items[0].guid == "guid-1")
        #expect(items[0].title == "Hello & welcome")
        #expect(items[0].content.contains("Body"))
        #expect(items[0].publishedAt != nil)
    }

    @Test("parses Atom entries with href links")
    func atom() {
        let xml = """
        <?xml version="1.0"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <entry>
            <title>Atom post</title>
            <id>tag:example.com,2026:1</id>
            <link href="https://example.com/atom-1"/>
            <summary>Short summary</summary>
            <updated>2026-07-06T08:30:00Z</updated>
          </entry>
        </feed>
        """
        let items = RSSParser.parse(Data(xml.utf8))
        #expect(items.count == 1)
        #expect(items[0].guid == "tag:example.com,2026:1")
        #expect(items[0].link == "https://example.com/atom-1")
        #expect(items[0].publishedAt != nil)
    }

    @Test("parses Reddit-style Atom: t3_ ids, offset dates, html content")
    func redditAtom() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <entry>
            <id>t3_1abcde</id>
            <title>Winning solution write-up for the tabular playground</title>
            <link href="https://www.reddit.com/r/kaggle/comments/1abcde/winning_solution/" />
            <updated>2026-07-19T06:27:23+00:00</updated>
            <content type="html">&lt;p&gt;How we won: heavy feature engineering plus GBT ensembling.&lt;/p&gt;</content>
          </entry>
        </feed>
        """
        let items = RSSParser.parse(Data(xml.utf8))
        #expect(items.count == 1)
        #expect(items[0].guid == "t3_1abcde")
        #expect(items[0].link.contains("comments/1abcde"))
        #expect(items[0].publishedAt != nil)
        #expect(items[0].content.contains("How we won"))
    }

    @Test("item without guid falls back to link, skips titleless items")
    func fallbacks() {
        let xml = """
        <rss><channel>
          <item><title>No guid</title><link>https://example.com/x</link></item>
          <item><link>https://example.com/no-title</link></item>
        </channel></rss>
        """
        let items = RSSParser.parse(Data(xml.utf8))
        #expect(items.count == 1)
        #expect(items[0].guid == "https://example.com/x")
    }

    @Test("date formats: RFC822 with zone name and ISO8601")
    func dates() {
        #expect(RSSParser.parseDate("Mon, 06 Jul 2026 08:30:00 +0800") != nil)
        #expect(RSSParser.parseDate("Mon, 06 Jul 2026 08:30:00 GMT") != nil)
        #expect(RSSParser.parseDate("2026-07-06T08:30:00Z") != nil)
        #expect(RSSParser.parseDate("not a date") == nil)
    }

    @Test("HTML stripping removes tags and entities")
    func stripping() {
        #expect("<p>A &amp; B</p>".strippingHTML == "A & B")
        #expect("Plain".strippingHTML == "Plain")
    }

    /// Feed XML is attacker-controlled — anyone whose feed the reader enabled
    /// chooses these bytes — so an XXE payload must not turn into content.
    ///
    /// **What this pins, and what it does not.** Brought across from the retired
    /// CareerPulse repo (#16), where it was the only test over the 2026-07-14
    /// hardening. It does not prove that `shouldResolveExternalEntities = false`
    /// is doing the work: flipping that line to `true` and rerunning leaves this
    /// green, because a `Data`-backed `XMLParser` never fetches the external
    /// resource either way (verified by mutation, and against an external-DTD
    /// payload too — the flag only gates the declaration callback). The flag is
    /// belt-and-braces, and the test earns its place as the regression guard on
    /// the *outcome*: it goes red if the parser is ever switched to a
    /// URL-backed `XMLParser`, or grows a delegate that resolves entities.
    @Test("an XXE payload yields no file contents and no forged item")
    func externalEntityIsNotResolved() {
        func feed(title: String, doctype: String = "") -> Data {
            Data("""
            <?xml version="1.0"?>
            \(doctype)
            <rss><channel><item>
              <title>\(title)</title>
              <link>https://example.com/x</link>
            </item></channel></rss>
            """.utf8)
        }

        // The control comes first, and it is what stops this test passing for
        // the wrong reason: the same feed with no entity in it must yield an
        // item. Without it, "no hostile item" is indistinguishable from a
        // fixture the parser rejects for some unrelated reason — and asserting
        // absence over an array that is empty either way is exactly how the
        // CareerPulse original managed to assert nothing at all.
        let benign = RSSParser.parse(feed(title: "safe"))
        #expect(benign.count == 1)
        #expect(benign.first?.title == "safe")

        let hostile = RSSParser.parse(feed(
            title: "&xxe;safe",
            doctype: #"<!DOCTYPE r [<!ENTITY xxe SYSTEM "file:///etc/passwd">]>"#))

        // The unresolved reference takes the whole title with it, and a
        // titleless item is skipped — so the hostile item reaches nobody, and
        // the file contents it asked for reach nobody either. (`/etc/passwd`
        // opens with a `root:` line on every Darwin box.)
        #expect(hostile.isEmpty)
        #expect(hostile.allSatisfy { !$0.title.contains("root:") && !$0.content.contains("root:") })
    }

    // MARK: - Character references

    @Test("a curly apostrophe in a headline is decoded")
    func numericEntityInTitle() {
        // The one that shipped. A live Verge headline rendered as
        // `Nvidia&#8217;s` in the feed, because the old decoder was a chain of
        // six named entities with no numeric case — and `&#8217;` is the most
        // common entity there is in a real headline.
        #expect("Nvidia&#8217;s big week".strippingHTML == "Nvidia\u{2019}s big week")
    }

    @Test("decimal and hexadecimal references both resolve")
    func numericFormsBothWork() {
        #expect("&#8212;".strippingHTML == "—")
        #expect("&#x2014;".strippingHTML == "—")
        #expect("&#X2014;".strippingHTML == "—")
    }

    @Test("the named references we know still work")
    func namedEntities() {
        #expect("Hello &amp; welcome".strippingHTML == "Hello & welcome")
        #expect("&quot;quoted&quot;".strippingHTML == "\"quoted\"")
        #expect("it&apos;s".strippingHTML == "it's")
        #expect("a &ndash; b".strippingHTML == "a – b")
        #expect("more&hellip;".strippingHTML == "more…")
    }

    @Test("an escaped entity is decoded once, not twice")
    func noDoubleDecoding() {
        // `&amp;#8217;` is a source that literally says "&#8217;". A chain of
        // replacements decodes `&amp;` first and then reads the result as a
        // numeric reference, turning it into an apostrophe — text the feed
        // never wrote. One pass cannot make that mistake, and this is the test
        // that says so.
        #expect("&amp;#8217;".strippingHTML == "&#8217;")
        #expect("&amp;amp;".strippingHTML == "&amp;")
    }

    @Test("an unknown reference is left alone rather than guessed at")
    func unknownEntitiesSurvive() {
        // Feeds are attacker-controlled. Inventing a meaning for an entity we
        // do not know is how someone else's text becomes something we did not
        // intend, and a visible `&frobnicate;` is the honest outcome.
        #expect("&frobnicate;".strippingHTML == "&frobnicate;")
        #expect("&xxe;safe".strippingHTML == "&xxe;safe")
    }

    @Test("a bare ampersand in prose is left as a bare ampersand")
    func bareAmpersand() {
        #expect("Tom & Jerry".strippingHTML == "Tom & Jerry")
        #expect("R&D spending".strippingHTML == "R&D spending")
        // No terminator anywhere after it.
        #expect("ends with &".strippingHTML == "ends with &")
    }

    @Test("a second reference after an unresolved one still decodes")
    func recoveryAfterAnUnknownReference() {
        // The scan restarts just after the ampersand it could not use, so one
        // oddity does not swallow the rest of the line.
        #expect("R&D &amp; more".strippingHTML == "R&D & more")
        #expect("&frobnicate; &#8212; end".strippingHTML == "&frobnicate; — end")
    }

    @Test("decoded markup is text, and stays text")
    func decodedMarkupIsNotReparsed() {
        // Tags are stripped before references are resolved, so an escaped tag
        // decodes into a plain string rather than into markup that a later
        // pass would strip. The angle brackets surviving is the point: it
        // proves nothing re-parsed them.
        #expect("&lt;script&gt;alert(1)&lt;/script&gt;".strippingHTML
                == "<script>alert(1)</script>")
        // And a real tag is still removed.
        #expect("<b>bold</b> text".strippingHTML == "bold text")
    }

    @Test("a reference that is not a valid scalar does not crash or corrupt")
    func invalidScalarsAreSafe() {
        // Surrogate halves and out-of-range values are not constructible as
        // Unicode scalars; they must fall through as literal text.
        #expect("&#xD800;".strippingHTML == "&#xD800;")
        #expect("&#99999999;".strippingHTML == "&#99999999;")
        #expect("&#;".strippingHTML == "&#;")
    }
}
