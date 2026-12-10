import Testing
import Foundation
@testable import TechPulse

/// Reading a Pack from a file on disk.
///
/// The step between "the reader handed us a URL" and "we have a `PackFile`":
/// the scoped read, the decode, and the checking. It exists as its own type
/// because two callers need it — the document picker in `PackLibraryView` and a
/// Pack file opened from outside the app (#62) — and because a `private` method
/// on a `View` is not reachable from here.
@Suite("Importing a Pack from a file")
struct PackImportTests {

    /// A well-formed Pack as it actually travels: JSON text, not a `PackFile`
    /// encoded by the same code that decodes it. The expected values below come
    /// from reading this, which is what makes the assertions worth making.
    private static let marineBiology = """
    {
      "formatVersion": 1,
      "field": "Marine Biology",
      "specialtyCluster": "Reefs",
      "clusterOrder": ["Foundations", "Reefs"],
      "concepts": [
        { "name": "Salinity", "cluster": "Foundations",
          "definition": "Dissolved salt in seawater.", "dependencies": [] },
        { "name": "Coral Bleaching", "cluster": "Reefs",
          "definition": "Symbiont loss under heat stress.", "dependencies": ["Salinity"] }
      ],
      "stages": [],
      "suggestedSources": [
        { "name": "Ocean Census", "url": "https://oceancensus.test/feed",
          "category": "Reefs" }
      ]
    }
    """

    /// Writes bytes to a uniquely named file and hands back its URL.
    ///
    /// In the temporary directory rather than the bundle: the point of the type
    /// under test is that it reads a file the app did not ship.
    private func file(containing contents: String,
                      named name: String = "pack.json") throws -> URL {
        let directory = URL.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try Data(contents.utf8).write(to: url)
        return url
    }

    @Test("A well-formed Pack file is read as the Pack it describes")
    func readsAWellFormedPack() throws {
        let url = try file(containing: Self.marineBiology)

        let pack = try PackImport.load(at: url)

        #expect(pack.field == "Marine Biology")
        #expect(pack.clusterOrder == ["Foundations", "Reefs"])
        #expect(pack.concepts.map(\.name) == ["Salinity", "Coral Bleaching"])
        #expect(pack.concepts.last?.dependencies == ["Salinity"])
        #expect(pack.suggestedSources.map(\.url) == ["https://oceancensus.test/feed"])
    }

    @Test("A file that cannot be read is a rejection the reader can be shown")
    func unreadableFileIsAPackValidationError() throws {
        let missing = URL.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("gone.json")

        // Not merely "it threw": `PackLibraryView` shows the reader
        // `localizedDescription`, and a raw Cocoa error there reads as a bug in
        // the app rather than a problem with their file.
        #expect(throws: PackValidationError.unreadable("the file could not be opened")) {
            try PackImport.load(at: missing)
        }
    }

    /// The directory the system copies an opened file into before handing the
    /// app its URL.
    /// A stand-in for `Documents/Inbox`, which on a device belongs to the
    /// system: an app cannot create it, only find it there.
    private var inbox: URL {
        get throws {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("Inbox-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: url,
                                                    withIntermediateDirectories: true)
            return url
        }
    }

    @Test("The copy the system left in Inbox is cleaned up")
    func inboxCopyIsDiscarded() throws {
        let inbox = try inbox
        let url = inbox.appendingPathComponent("\(UUID().uuidString).json")
        try Data(Self.marineBiology.utf8).write(to: url)

        _ = try PackImport.load(at: url, inbox: inbox)

        // Opening a Pack without `LSSupportsOpeningDocumentsInPlace` copies it
        // into the app's container, and deleting that copy is the app's side of
        // the bargain. Nothing else can: the container is not file-shared, so a
        // copy left here is invisible, un-deletable and backed up forever.
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("A file that is not the app's own copy is left alone")
    func aReadersOwnFileSurvives() throws {
        let url = try file(containing: Self.marineBiology)

        _ = try PackImport.load(at: url)

        // The reader picked this one out of their own storage through the
        // document browser. It is their document, and the app reading it is not
        // a reason to destroy it — only the copy the *system* made is the app's
        // to delete.
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test("A readable file that is not a Pack keeps the reason it was rejected")
    func rejectionSurvivesTheRead() throws {
        // Valid JSON, valid as far as the format goes, and rejected for one
        // nameable reason: "Coral Bleaching" depends on a Concept the Pack does
        // not contain.
        let url = try file(containing: Self.marineBiology
            .replacingOccurrences(of: "[\"Salinity\"]", with: "[\"Thermocline\"]"))

        #expect(throws: PackValidationError.danglingDependency(concept: "Coral Bleaching",
                                                              missing: "Thermocline")) {
            try PackImport.load(at: url)
        }
    }
}
