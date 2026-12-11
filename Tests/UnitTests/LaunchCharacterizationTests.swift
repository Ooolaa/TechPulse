import Testing
import Foundation
import SwiftData
@testable import TechPulse

/// What launch leaves a store as, pinned before the launch order moves
/// (ADR-0012). Each test calls the launch entry point and reads only the store
/// and the defaults it writes, so it holds whichever file the order lives in.
///
/// Synchronous `@MainActor` bodies throughout: launch writes process-wide
/// defaults and the `ActivePack` cache, and a body that never yields reaches
/// its assertions before a suite running alongside can touch either.
@MainActor
@Suite("Launch", .serialized)
struct LaunchCharacterizationTests {

    private static let store = TestStore()

    /// A fresh install remembers nothing: no resume seed, no built-in version.
    private func makeContext() throws -> ModelContext {
        let context = try Self.store.makeContext()
        UserDefaults.standard.removeObject(forKey: "resumeKnowledgeSeeded")
        UserDefaults.standard.removeObject(forKey: "builtinPackVersion")
        PackSourceOffer.forgetDeclined()
        return context
    }

    private func concept(_ name: String, in context: ModelContext) throws -> Concept? {
        try context.fetch(FetchDescriptor<Concept>()).first { $0.name == name }
    }

    private func subscribedURLs(_ context: ModelContext) throws -> Set<String> {
        Set(try context.fetch(FetchDescriptor<FeedSource>()).map(\.url.absoluteString))
    }

    private func dependencies(_ context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<ConceptDependency>())
            .map { "\($0.prerequisite)→\($0.dependent)" }.sorted()
    }

    @Test("a fresh store opens on the flagship, its Sources, the resume, and Co-read Links")
    func freshStore() throws {
        let context = try makeContext()

        AppLaunch.prepareStore(context: context)

        let active = try #require(ActivePack.activeRecord(context: context))
        #expect(active.builtinFileName == "ai-engineer")
        #expect(try subscribedURLs(context)
                == Set(try BuiltinPacks.aiEngineer().suggestedSources.map(\.url)))
        for name in ["SwiftUI", "Docker", "Terraform"] {
            let known = try #require(try concept(name, in: context), "\(name) missing")
            #expect(known.isMarkedKnown && known.masteryLevel == 1.0, "\(name) not known")
        }
        #expect(try !context.fetch(FetchDescriptor<ConceptLink>()).isEmpty,
                "the resume's projects were met together, so they join up")
    }

    @Test("a store seeded before Packs were data is adopted with its Mastery")
    func prePackStoreIsAdopted() throws {
        let context = try makeContext()
        KnowledgePack.seed(KnowledgePack.concepts, context: context)
        let rag = try #require(try concept("RAG", in: context))
        rag.masteryLevel = 0.6
        try context.save()

        AppLaunch.prepareStore(context: context)

        #expect(ActivePack.load(context: context)?.field == "AI Engineering")
        #expect(try context.fetch(FetchDescriptor<Concept>()).filter { $0.name == "RAG" }.count == 1)
        #expect(try #require(try concept("RAG", in: context)).masteryLevel == 0.6)
    }

    @Test("a second launch subscribes nothing and leaves the Pack as it was")
    func secondLaunchChangesNothing() throws {
        let context = try makeContext()
        AppLaunch.prepareStore(context: context)
        // The reader turned one Source off; a second launch must not hand it back.
        let dropped = try #require(try context.fetch(FetchDescriptor<FeedSource>()).first)
        context.delete(dropped)
        try context.save()
        let sources = try subscribedURLs(context)
        let version = UserDefaults.standard.integer(forKey: "builtinPackVersion")
        let deps = try dependencies(context)

        AppLaunch.prepareStore(context: context)

        #expect(try subscribedURLs(context) == sources)
        #expect(UserDefaults.standard.integer(forKey: "builtinPackVersion") == version)
        #expect(try dependencies(context) == deps)
    }

    /// Under `inUse` is a net for a launch whose install failed: the compiled
    /// flagship. Compared against the fixture's own lists, field by field.
    @Test("with nothing cached, the Pack in use is the compiled flagship")
    func fallbackIsTheFixture() {
        ActivePack.resetCache()

        let pack = ActivePack.inUse

        #expect(pack.field == "AI Engineering")
        #expect(pack.specialtyCluster == KnowledgePack.specialtyCluster)
        #expect(pack.clusterOrder == KnowledgePack.clusterOrder)
        #expect(pack.stages.map(\.title) == KnowledgePack.stages.map(\.title))
        #expect(pack.stages.map(\.subtitle) == KnowledgePack.stages.map(\.subtitle))
        #expect(pack.stages.map(\.concepts) == KnowledgePack.stages.map(\.conceptNames))
        #expect(pack.suggestedSources.map(\.name) == KnowledgePack.suggestedSources.map(\.name))
        #expect(pack.suggestedSources.map(\.url) == KnowledgePack.suggestedSources.map(\.url))
        #expect(pack.suggestedSources.map(\.category) == KnowledgePack.suggestedSources.map(\.category))
        #expect(pack.conceptNames == KnowledgePack.concepts.map(\.name))
        #expect(pack.sideQuestConcepts == KnowledgePack.sideQuestConcepts)
        #expect(pack.origin == .builtin)
    }
}
