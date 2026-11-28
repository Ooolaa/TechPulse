import SwiftData

/// The whole launch order and the background refresh's sequence, each step in
/// the order it runs with its ordering comment beside it (ADR-0012).
@MainActor
enum AppLaunch {
    static func run(container: ModelContainer) {
        #if DEBUG
        // Before seeding, so a journey that asked for a clean store gets
        // seeded from scratch rather than on top of the last run (#26).
        UITestSupport.resetStoreIfRequested(context: container.mainContext)
        #endif
        prepareStore(context: container.mainContext)
        #if DEBUG
        // After seeding: the Concepts the planted Article names have to be
        // on the map before analysis looks for them there.
        UITestSupport.seedArticleIfRequested(context: container.mainContext)
        // After seeding too, so the planted Sources join the defaults
        // rather than being wiped by the seed that follows them.
        UITestSupport.seedSourceHealthIfRequested(context: container.mainContext)
        #endif
        KnowledgeEngine.applyTimeDecay(context: container.mainContext)
        // Seed the widget on first launch, and let decay/day-rollover land
        // in it without waiting for the next read.
        WidgetRefresh.refresh(context: container.mainContext)
    }

    static func prepareStore(context: ModelContext) {
        SeedData.seedResumeKnowledgeIfNeeded(context: context)
        // After the resume: the built-in Pack installs over the top, so
        // anything already known (Fine-Tuning, PyTorch) stays green and
        // everything joins its Cluster. The map now comes from a Pack file.
        PackMigration.ensureBuiltinInstalled(context: context)
        // After the Pack, not before it: which Sources this reader should be
        // offered comes from the Pack they are on, and which Pack that is is
        // only settled by the line above (#47).
        SeedData.acquireSourcesIfNeeded(context: context)
        // Both kinds of derived edge are settled at launch, so a store written
        // before either existed opens on the same map a fresh install would.
        PackMigration.ensureSemanticLinks(context: context)
        KnowledgeEngine.rebuildCoreadLinks(context: context)
    }

    static func backgroundRefresh(context: ModelContext) async {
        await FeedSyncService.syncAll(context: context)
        // Spec §5: batch analysis in BackgroundTasks windows to save battery.
        await IntelligenceService.analyzePending(context: context)
        // New articles can change "your next dot"; keep the widget honest.
        WidgetRefresh.refresh(context: context)
    }
}
