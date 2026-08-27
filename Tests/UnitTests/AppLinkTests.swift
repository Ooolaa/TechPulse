import Testing
import Foundation
@testable import TechPulse

/// What a URL handed to the app means.
///
/// Two kinds arrive: the `techpulse://` deep links a widget tap sends, and — since
/// #62 — a Pack file the system hands over because the reader opened it
/// somewhere else. Deciding between them was three lines inside
/// `RootTabView.onOpenURL`, where nothing could reach them.
@Suite("Routing a URL handed to the app")
struct AppLinkTests {

    @Test("A widget deep link selects its tab", arguments: [
        "feed", "knowledge", "progress", "settings",
    ])
    func deepLinkSelectsTab(host: String) throws {
        let url = try #require(URL(string: "techpulse://\(host)"))
        #expect(AppLink.route(for: url) == .tab(host))
    }

    @Test("A deep link to somewhere the app has no tab for is ignored")
    func unknownHostIsIgnored() throws {
        // The allowlist is what stops a stale link from an older widget — or a
        // typo — selecting a tab that is not there.
        let url = try #require(URL(string: "techpulse://concepts"))
        #expect(AppLink.route(for: url) == nil)
    }

    @Test("A file handed to the app is a Pack to install")
    func fileURLInstallsAPack() throws {
        let url = try #require(URL(string: "file:///tmp/marine-biology.json"))
        #expect(AppLink.route(for: url) == .installPack(url))
    }

    @Test("A web address is not a Pack, whatever it points at", arguments: [
        "https://example.test/marine-biology.json",
        "http://example.test/marine-biology.json",
    ])
    func webAddressIsNotAPack(address: String) throws {
        // The load this would reach is `Data(contentsOf:)`, which fetches an
        // https URL synchronously over the network. Routing a web address here
        // would make the app download a Pack — a request nothing in PRIVACY.md
        // lists, and the thing ADR-0012 settled the app does not do: a Pack is
        // found outside the app and arrives as a file, and the app never
        // connects to where it was found.
        let url = try #require(URL(string: address))
        #expect(AppLink.route(for: url) == nil)
    }
}
