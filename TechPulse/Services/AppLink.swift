import Foundation

/// What a URL handed to the app means.
///
/// The app is opened by URL in two ways, and they have nothing to do with each
/// other: a widget tap sends a `techpulse://` deep link naming a tab, and the
/// system hands over a `file://` URL when the reader opens a Pack file
/// somewhere else (#62). Deciding between them lived inside
/// `RootTabView.onOpenURL`, which is a `View` — so the allowlist that stops a
/// stale link selecting a tab that isn't there had no test.
enum AppLink {

    /// Where a URL sends the reader.
    enum Route: Equatable {
        /// Select this tab. The value is a `RootTabView` tab tag.
        case tab(String)
        /// Install the Pack in this file, offering its Sources as any import
        /// does. The URL is always a `file:` one — see `route(for:)`.
        case installPack(URL)
    }

    /// The tabs a deep link may name — `RootTabView`'s own tags.
    private static let tabs: Set<String> = ["feed", "knowledge", "progress", "settings"]

    /// The route this URL asks for, or `nil` if it asks for nothing the app
    /// offers. Answering `nil` rather than throwing: a URL the app cannot act
    /// on is not an error the reader did anything about.
    static func route(for url: URL) -> Route? {
        // `isFileURL` rather than "not one of ours": the load this reaches is
        // `Data(contentsOf:)`, which fetches an http(s) URL synchronously over
        // the network. Treating a web address as a Pack would have the app
        // download one — a request PRIVACY.md does not list, and the thing
        // ADR-0012 settled it does not do. A Pack arrives as a file; the app
        // never connects to where the reader found it.
        if url.isFileURL { return .installPack(url) }
        guard url.scheme == "techpulse", let host = url.host() else { return nil }
        return tabs.contains(host) ? .tab(host) : nil
    }
}
