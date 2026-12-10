import Foundation

/// Reading a Pack from a file the reader points at.
enum PackImport {

    /// The Pack in the file at `url`, or a `PackValidationError` saying why
    /// there isn't one.
    /// `inbox` is where the system leaves its copies; a test passes its own,
    /// because on a device `Documents/Inbox` belongs to the system and an app
    /// cannot create it.
    static func load(at url: URL, inbox: URL? = systemInbox) throws -> PackFile {
        // A file the reader picked from outside the app's container is only
        // readable inside this pair of calls. One the system handed us instead —
        // a Pack tapped in Safari, copied into `Documents/Inbox` — is already
        // inside the container, so this answers `false` and the stop is
        // correctly skipped. That is why the flag is kept rather than the stop
        // being unconditional, and it is the half of this no unit test reaches:
        // a genuinely scoped URL only comes from the document picker.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Whatever happens next, including a rejection: a Pack rejected once is
        // rejected every time, so keeping the copy only hides it forever.
        defer { discardTheSystemsCopy(of: url, inbox: inbox) }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            // Only the read is caught here. A blanket catch around the checking
            // too would flatten every reason a Pack was rejected into this one
            // sentence, and the reader would lose the part that says which line
            // of their file to go and fix.
            throw PackValidationError.unreadable("the file could not be opened")
        }
        return try PackValidator.decodeAndValidate(data)
    }

    /// Deletes the copy the system made, and never the reader's own file.
    ///
    /// A Pack opened outside the app is *copied* into `Documents/Inbox` before
    /// the app is handed its URL — the app does not declare
    /// `LSSupportsOpeningDocumentsInPlace` — and deleting that copy afterwards
    /// is the app's side of the bargain. Nothing else can delete it: the
    /// container is not file-shared, so a copy left behind is invisible to the
    /// reader, survives every launch, and is carried into their backups.
    ///
    /// The prefix check is the whole point of the method rather than a detail
    /// of it. The other caller of `load` is the document browser, where the URL
    /// belongs to the reader's own storage — deleting there would destroy a
    /// document because the app read it, which is the worst thing this file
    /// could do. Only what the system put inside our own Inbox is ours.
    private static func discardTheSystemsCopy(of url: URL, inbox: URL?) {
        guard let inbox else { return }
        let inboxPath = inbox.resolvingSymlinksInPath().path
        guard url.resolvingSymlinksInPath().path.hasPrefix(inboxPath + "/") else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static var systemInbox: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Inbox", isDirectory: true)
    }
}
