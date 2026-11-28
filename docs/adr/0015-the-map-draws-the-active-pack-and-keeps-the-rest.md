# The map draws the Active Pack, and keeps the rest

`CONTEXT.md` already defined the Active Pack as *"the one installed Pack the app
is currently a map of"*, and said a retired Pack's Concepts keep their Mastery.
The views did not follow it. Knowledge, the full map, cluster detail and Progress
each ran an unfiltered `@Query` over every `Concept` in the store, so the map was
of everything ever installed.

The 2026-11-27 UX audit (`docs/ux-audit-app-2026-11-27.md`, NAV-01) found three
symptoms:

- The AI Engineering Pack says *"68 concepts"*. On day one, Knowledge says *"26
  of 89 lit"* and Progress *"89 concepts on map"*. The extra 21 come from the
  seeded résumé, filed under Clusters the Pack does not have (Dev Tools, LLMs,
  Vision, Open Source, Hardware/Chips).
- After switching to Security Engineering (56 concepts), the header read *"The
  map of Security Engineering"* over 141 concepts and AI Clusters. Both Packs
  have a "Foundations", so the two Foundations merged into one card of 22.
- A generated 5-concept "Marine Biology" Pack opened as *"The map of Marine
  Biology"* with 94 concepts, nearly all from AI Engineering.

**Decision:** the map draws a Concept if the Active Pack names it, or if it is
filed under one of the Active Pack's Clusters and no other installed Pack names
it. That second case is a dot grown from reading ("Go deeper"), which belongs
to the field it grew in.

Everything else keeps its Mastery and history and is listed in one collapsed row
under the Clusters: *"Outside this map · N"*. That covers a retired Pack's
Concepts, looked-up words (`Vocabulary`), adopted Rising terms and the résumé.
Concept search still reaches every Concept.

`ActivePack.maps(_:)` is the rule, and `ActivePack.otherPacksConceptNames` (read
from the retired `InstalledPack` records when the active one is loaded) is what
keeps a shared Cluster name from letting another Pack's Concepts back in.
`KnowledgePathEngine.clusterStats` applies the rule, so the gap Cluster and the
Feed's next-dot banner see the same map the reader does.

**The résumé is the author's, not a reader's.** `SeedData` seeded the author's
own projects (StreamSight, SeedSent) as Known on every first launch, and fed
them into co-read links. For anyone else that lit 21 Concepts they never met.
Seeding now runs only in Debug builds, which are the ones installed from Xcode
onto the author's phone (`SeedData.seedsResume`). A store that was already
seeded keeps what it has.

## Consequences

- The Pack screen's count, the Knowledge header and the Progress tile agree,
  give or take dots grown from reading.
- Switching Packs visibly changes the map, and switching back restores it. No
  Mastery moves in either direction.
- `Vocabulary` and `Rising` were already kept out of `clusterOrder` so they
  could not inflate a Pack's progress (`WordSelection.cluster`,
  `HotTopics.adoptedCluster`). Before this they still appeared as extra Cluster
  cards. Now they sit in the outside row.
- A dot grown under a shared Cluster name while on another Pack shows on the
  new Pack's map. The installed records do not say which Pack a grown dot grew
  under, and recording that is not worth a schema change for this edge.
