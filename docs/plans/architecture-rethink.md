# Architecture rethink: restructure in place

Branch `architecture-rethink`, starting from `72e7f37`. Revision 4 (2026-11-10): final, user-approved (decision 3 below). Revision 3: patch checkpoints, P2 made optional, Release and logging gates, `SemanticLinker`/`ConceptIndex` kept out of `Pure/`.

- **Phase 1** is this document plus the ADRs drafted in §5. It changes no code.
- **Phase 2** starts only after the user approves this plan, and runs the slices in §6.
  Every slice must:
  - keep behaviour exactly as it is
  - add no features and no dependencies
  - leave the build and the full suite green
  - not be committed or pushed.

Read these first: `CONTEXT.md`, ADR-0001 to ADR-0011, and `docs/agents/test-baseline.md`.

**User decisions, recorded:**

1. The gate for every slice is the full suite: unit tests plus UI journeys (scheme `TechPulse`, iPhone 17 Pro simulator).
2. The restructure uses folders and files only. No Swift package and no module split.
3. **Plan approved (2026-11-10).** P2 is OUT: `KnowledgePack.swift` stays in `Services/`, and ADR-0014 and the ADR-0011 amendment are not written. P4 is IN, inside this restructure. Order: **P0 → P1 → P3 → P4.** ADR-0012 and ADR-0013 are written as Accepted.

---

## 1. Current structure

There is one app target, one widget extension, and two test bundles (see `project.yml`). The app target has no module boundary inside it, so folders are the only structure it has.

| Path | Files / lines | What it holds |
| --- | --- | --- |
| `TechPulse/TechPulseApp.swift` | 1 / 68 | `@main`. Opens the container, runs the launch steps, registers the background refresh |
| `TechPulse/Models/` | 12 / ~560 | 8 `@Model` classes, `AppSchema`, and value types (`ReadingIntention`, `SourceFailure`, `WidgetSnapshot`) |
| `TechPulse/Services/` | **39 / ~6,570** | Everything that isn't a view. Four kinds of code mixed together (see below) |
| `TechPulse/Views/` | 17 / ~5,620 | SwiftUI. `ForceGraphView.swift` (1,001 lines) also holds the graph physics, label layout and accessibility model |
| `TechPulse/Intents/` | 1 / 57 | Siri's weekly question |
| `TechPulse/Resources/Packs/` | 2 JSON | The built-in Packs. Copied flat into the bundle and looked up by file name (`BuiltinPacks.swift:53`) |
| `TechPulseWidget/` | 3 | Also compiles `Views/Theme.swift` and `Models/WidgetSnapshot.swift`, listed **by path** (`project.yml:43-47`) |
| `Tests/UnitTests`, `Tests/UITests`, `Tests/Support` | ~60 | Swift Testing unit tests, XCUITest journeys, and a ledger both test bundles share |

The four kinds of code in `Services/`, sorted by grepping each file for `ModelContext`, `URLSession`, `UserDefaults` and OS frameworks:

- **Pure** (13 files: no store, network, UserDefaults or OS service):
  - `HabitEngine`, `KnowledgePathEngine`, `CoreadScoring`
  - `ConceptNeighbours`
  - `ExplainPrompt`, `ExplainRoute`, `WordSelection`, `ReadingReminder`
  - `PackFile`, `PackDraft`
  - `HostPacing`, `ResponseLimit`, `RSSParser`
- **Store workflows** (they use a `ModelContext`):
  - `PackInstaller` (which also holds the `ActivePack` seam), `PackMigration`, `SeedData`
  - `KnowledgeEngine`, `HotTopics`, `PackSourceOffer`, `SourceHealth`, `QuizEngine`
- **Platform adapters** (network, Keychain, notifications, WidgetKit, Foundation Models, file system):
  - `FeedSyncService`, `FullTextService`, `TopicSearchService`, `FeedDiscovery`
  - `AnthropicClient`, `KeychainStore`, `IntelligenceService`, `PackGenerator`
  - `ReminderScheduler`, `WidgetRefresh`
  - `ActivePackIdentity`, `BuiltinPacks`, `StoreSize`
  - `SemanticLinker`, `ConceptIndex`: not pure. `SemanticLinker` imports `NaturalLanguage` (:3) and keeps a process-global `NLEmbedding` cache (`store`, :68; `VectorStore`, :242, loaded at :267). `ConceptIndex` defaults its `vector:` to `SemanticLinker.embed` (:107, :138) and calls `SemanticLinker.meanings` (:141).
- **Not app code:**
  - `KnowledgePack`: a test fixture, by its own header.
  - `PreviewData`: data for previews.
  - `UITestSupport`: journey hooks, wrapped in `#if DEBUG`.

**Dependency direction today:** Views → Services → Models.

Inside `Services/`, a pure file reaches an impure one in exactly one place: `KnowledgePathEngine` reads `ActivePack.inUse` through a default argument (and `HabitEngine.swift:62` reaches it by calling `nextDot` without `pack:`). `CoreadScoring` names `SemanticLinker` only in a comment (:99). I checked every pure file against every impure type name. Nothing enforces even that much.

## 2. What is wrong today, ranked by cost

"Cost" here means ongoing pain:
- how likely a bug is
- how many places a single change has to touch
- how much the tests have to work around
- how much is duplicated.

Items 4 to 9 are real but cheap. §2.1 lists what is fine as it is.

### 1. Launch runs across three files, its order matters, and one file is misnamed (HIGH)

- `TechPulse/TechPulseApp.swift:13-32` runs 7 steps in order. DEBUG hooks sit between them, and their comments say exactly where each must go:
  - "Before seeding…" (:16)
  - "After seeding…" (:22, :25)
- `TechPulse/Services/SeedData.swift:12-26`: `seedIfNeeded` is really the second half of launch. In order, it runs:
  - the resume seed
  - `PackMigration.ensureBuiltinInstalled`
  - Source acquisition
  - `ensureSemanticLinks`
  - `rebuildCoreadLinks`

  Each step's position is defended by a comment, for example "After the Pack, not before it" (:18-20, #47). A type called `SeedData` ends up owning Pack migration and edge derivation.
- `TechPulse/Services/PackMigration.swift:40` refreshes the `ActivePack` cache in a `defer`, and everything after it depends on that.
- `TechPulse/TechPulseApp.swift:41-47`: the background refresh is a fourth ordered sequence (sync, then analyse, then widget).

**Why it costs:** three past bugs lived in this sequence. #47 was a step running before the thing it needed (`SeedData.swift:18-20`). #26 and #38 were launches that inherited a previous run's state because the journey reset left something behind (#38: `UITestSupport.swift:230-236`). Reading the whole order today means opening three files. The file a reader would open first, `TechPulseApp.swift`, shows only half of it.

### 2. An unchecked range on a model reply: a latent crash, copied twice (HIGH severity, rare)

- **Where:** `TechPulse/Services/IntelligenceService.swift:182-184` and `:233-235`.
- **What the code does:** builds `text[start...end]` from `firstIndex(of: "{")` and `lastIndex(of: "}")`, and never checks that `start <= end`.
- **How it fails:** a reply like `"} … {"` crashes the app with "Range requires lowerBound <= upperBound".
- **Who controls the input:** nobody on our side. It is model output on the opt-in Claude-key path, and feed text can reach the prompt that produces it (Security-Reviewer).
- **The third copy is different:** `PackGenerator.parseRemoteJSON` (`PackGenerator.swift:352-357`) does check `start < end`. The copies have drifted apart.

Fixing this changes behaviour: a crash becomes `nil`. **It is slice P4, and it needs the user's explicit OK.**

### 3. Persistence errors are swallowed everywhere (HIGH; deferred, because fixing it changes behaviour)

The code has 23 `try? context.save()` and 49 `(try? context.fetch(…)) ?? []`. Some are harmless. Some quietly turn into wrong behaviour:

- `PackMigration.swift:201`: a failed fetch looks like "no Semantic Links", so every Concept gets re-embedded.
- `PackInstaller.swift:214`: a failed fetch in the retire loop retires nothing, yet the new record is still inserted as active.
- `KnowledgeEngine.swift:65`: a failed save throws away the Mastery gained from a read, silently.

### 4. Process-global Pack state is kept fresh by hand (MEDIUM; mostly left alone)

- **The cache.** `ActivePack` keeps a `private static var cached` (`PackInstaller.swift:76-99`). Each writer has to refresh it by hand. There are four:
  - `PackInstaller.swift:330`, `:399` and `:471`
  - `PackMigration.swift:40`

  `UITestSupport.swift:238` also resets it. A fifth write path that forgets would leave every engine reading a stale Pack.
- **Readers.**
  - Engines read the cache through default arguments: `KnowledgePathEngine.swift:23,35,46,71,120,131` and `QuizEngine.swift:40`.
  - `HabitEngine.swift:62` calls `KnowledgePathEngine.nextDot` without `pack:`, so it reads the cache through that default.
  - 20 test call sites rely on those defaults.
- **UserDefaults keys.**
  - Six types own keys in `UserDefaults.standard`.
  - Only two of them (`ReminderScheduler`, `PackSourceOffer`) export a `defaultsKeys` list.
  - `UITestSupport.swift:190-191` retypes the other keys as string literals.
- **Test friction.**
  - `Tests/UnitTests/TestStore.swift:36-44` notes that suites running in parallel share all of this state, and stay safe only because of who happens to read it.
  - `ActivePack.resetCache()` is called by hand 10 times across the tests.
- **Why the cache stays:** it is what stops a store fetch on every view redraw (`PackInstaller.swift:80-83`).

### 5. A 354-line compiled Pack ships in the app binary as a test fixture (MEDIUM-LOW)

- `TechPulse/Services/KnowledgePack.swift:4-10` calls itself a fixture.
- `packVersion` and `seedIfNeeded` exist "only so `seedIfNeeded` still compiles for the tests" (:20-23, :255-261).
- Its only production reader is the fallback `cached ?? .compiled` (`PackInstaller.swift:88`), and the code calls that path unreachable (:85-87).
- The binary therefore carries two descriptions of the flagship Pack. ADR-0011 (lines 107-112) records that this fixture exists.

### 6. `Services/` is a flat folder of 39 files with no stated dependency direction (MEDIUM-LOW)

- §1 shows four kinds of code in one folder.
- Nothing stops a pure engine from starting to open the store. The pure engines are what keep the unit suite fast.
- Test, preview and fixture code sits next to production code.

### 7. Siri opens a second `ModelContainer` on the live store (UNKNOWN; deferred)

- `WeeklyLearningIntent.swift:11` calls `AppSchema.container()` while the app may already hold a container (`TechPulseApp.swift:14`).
- Schema loss is already covered: `WeeklyLearningIntentTests.swift:30`.
- What is not established is whether two containers open at once are safe. `TestStore.swift:33-34` records SwiftData trapping when containers are created repeatedly alongside the host app's.
- This needs a device reproduction first, and any fix would change behaviour.

### 8. `ForceGraphView.swift` is four types in 1,001 lines (LOW; not doing)

- The file holds `GraphSimulation` (:6), `GraphLabelLayout` (:344), `GraphAccessibility` (:427) and the view itself (:594).
- Splitting it is a pure move, but each slice costs a full UI-suite run. Do it alongside the next real change to the graph.

### 9. Small duplications (LOW; not doing)

- `PackInstaller.swift:274-276` deletes the Semantic Links, then `rebuildSemanticLinks` deletes them again (:484-486).
- `exportActivePack` re-implements `activeRecord` (:498-500 vs :107-110).
- "Sync, then analyse" is written out at four call sites: `TechPulseApp.swift:42-44`, `FeedView.swift:180-182`, `SettingsView.swift:144-145` and `PackLibraryView.swift:402-403`. Each site handles `isSyncing` and the widget differently, so a shared helper would have to preserve all of them to save four lines.

### 2.1 Fine as it is

- **Swift 6 with complete concurrency checking.**
  - Engines are `@MainActor`.
  - The one `@unchecked Sendable` (`SemanticLinker.swift:242`) explains why it uses a lock rather than an actor (:230-241).
  - The deliberate `nonisolated` statics at `SemanticLinker.swift:98-130` are fine.
  - There is no `Task.detached` and no `nonisolated(unsafe)` anywhere.
- **Single sources of truth.** `AppSchema` is the one model list (#21), and `TestStore` derives its own list from it.
- **The widget target's file-by-file sources**, which keep it from pulling in app code.
- **Existing pure/impure splits:** `ExplainPrompt`/`ExplainRoute`, `CoreadScoring`, `HostPacing`, `ResponseLimit`. These are the pattern to keep.
- **`KnowledgeEngine` → `WidgetRefresh`** (`KnowledgeEngine.swift:66,141`). Moving that call out would make every caller remember to make it.
- **`LearningEvent.kind` as a string.** Nothing branches on it.
- **The UITestSupport hooks in production code** (`TechPulseApp.swift:15-28`, `PackGenerator.swift:179`). They are `#if DEBUG` and the journeys depend on them.

### 2.2 Out of scope (product decisions, not structure); for the lead

- **Resume seed.** `SeedData.swift:93-160` seeds the author's own resume into every install, and `KnowledgeEngine.swift:117` reads it as co-read evidence.
- **PRIVACY.md is out of date on the widget.** It lists 4 widget snapshot fields; the code encodes 8 (Threat-Modeler, case 8).
- **ArticleView link scheme.** Hardening it would change behaviour, so it is an issue note only (Skeptic).

## 3. Invariants every Phase 2 slice keeps

Breaking any of these fails the gate. Sources: Reviewer, Gatekeeper, Builder, Security-Reviewer, Threat-Modeler.

**Persisted identity (Reviewer, Skeptic A4)**

1. **No renames of stored identity.** No `@Model` class, stored property or module-qualified type name is renamed. `AppSchema.models` (`AppSchema.swift:17-21`) stays complete and unchanged. The store opens with `migrationPlan: nil`, so a mismatch silently drops tables (#21).
2. **Keys and ids stay exact:**

   | Kind | Values |
   | --- | --- |
   | UserDefaults keys | `articleTextSize`, `dailyReadingGoal`, `hasOnboarded`, `selectedTopics`, `resumeKnowledgeSeeded`, `knowledgePackVersion`, `builtinPackVersion`, `readingIntention`, `activePackField`, `activePackOrigin`, `activePackBuiltinFile`, `declinedSourceSuggestions` |
   | App group | `group.com.johnchen.TechPulse` |
   | Background task id | `com.johnchen.TechPulse.refresh` |
   | URL scheme | `techpulse://`, including the deep-link host allowlist (`RootTabView.swift:27-31`) |
   | Keychain item | service `com.johnchen.TechPulse`, account `anthropic-api-key`, `AfterFirstUnlockThisDeviceOnly`, not synchronizable |
   | UI | accessibility identifiers |
3. **Codable shapes are frozen:**
   - `PackFile` and its nested types
   - `WidgetSnapshot` (exactly 8 keys)
   - `ReadingIntention`
   - the raw values of `PackOrigin` and `SourceFailure`.

**Build and project (Gatekeeper, Builder)**

4. **The project file is generated and committed.** `TechPulse.xcodeproj` is checked in and must match `xcodegen generate` output byte for byte. Any slice that adds, moves or deletes a file regenerates it, and the resulting `project.pbxproj` diff is part of that slice.
5. **Widget sources by path.** `project.yml:43-47` lists `TechPulse/Views/Theme.swift` and `TechPulse/Models/WidgetSnapshot.swift` by path. **Neither file moves in this plan.** Nothing they depend on may grow to pull app-only code into the widget.

**Behaviour (Reviewer)**

6. **Launch order holds:** reset, then seed (resume, Pack, Sources, Semantic Links, Co-read Links), then seedArticle, then seedSourceHealth, then decay, then widget. A slice may move this sequence. It may not reorder it.
7. **Actor isolation is unchanged.** That includes the `nonisolated` statics in `SemanticLinker`.
8. **Visibility.** Moving a type across files may lift `private`/`fileprivate` to `internal` only where the move requires it. It never widens `KeychainStore`, `AnthropicClient`'s request building or `PackValidator`'s internals.

**Security (Security-Reviewer)**

9. **Pack validation** stays inside `PackInstaller.install` (`PackInstaller.swift:209`).
10. **Network rules:**
    - One response cap, `ResponseLimit.maxBytes`, checked before any parse. In `AnthropicClient` the check also comes before the error body is read.
    - HTTPS is checked per request (`HostPacing.swift:65`, `FullTextService.swift:22`, `PackSourceOffer.swift:244`).
    - `FeedDiscovery.probe` stays behind `HostPacing.askInTurn`.
    - There are exactly four network call sites: `FeedSyncService.swift:215`, `FullTextService.swift:27`, `TopicSearchService.swift:39` and `AnthropicClient.swift:62`.
    - No new destinations.
11. **Parser and test hooks:**
    - `RSSParser`'s `shouldResolveExternalEntities = false` travels with the file.
    - `UITestSupport.swift` stays entirely inside `#if DEBUG`, and so do its call sites.

**Per-slice mechanical checks (Gatekeeper runs these and pastes the output):**

```bash
cd /Users/johnchen/Desktop/Programming/01_Apps/TechPulse
S="TechPulse Tests TechPulse.xcodeproj project.yml"
grep -rn "ModelContainer(" TechPulse TechPulseWidget            # only AppSchema.swift
# Egress, by basename (line numbers move with the files). Must print nothing:
diff <(grep -rnE "URLSession\.shared|\.data\(for:" TechPulse TechPulseWidget | grep -v '///' \
         | cut -d: -f1 | xargs -n1 basename | sort -u) \
     <(printf '%s\n' AnthropicClient.swift FeedSyncService.swift FullTextService.swift TopicSearchService.swift)
# No logging. Empty at 72e7f37; must stay empty:
grep -rnE 'print\(|os_log|Logger\(|NSLog' TechPulse TechPulseWidget --include='*.swift'
grep -rn "shouldResolveExternalEntities" TechPulse              # still = false
git add -A -- $S && git diff --cached -M --stat 72e7f37 -- $S; git reset -q   # moves show as renames
xcodegen generate && git diff --exit-code -- TechPulse.xcodeproj || echo "pbxproj changed: must be part of this slice"
```

Run it under `bash`: zsh does not split `$S` into words.

## 4. Target structure

Folders only. Same targets. `project.yml` is not edited.

Folder names: I chose `Pure/` rather than `Domain/`, because `CONTEXT.md` lists "domain" as a word to avoid (it means Field), and because `Pure/` names the very rule the grep checks.

```
TechPulse/
  TechPulseApp.swift   @main: opens the container, calls AppLaunch, registers BG task
  AppLaunch.swift      NEW (moved code): the whole launch order and the BG refresh body
  Models/              unchanged
  Pure/                NEW: code that touches nothing outside its arguments
  Services/            everything that touches the store, network, UserDefaults or the OS
  Support/             NEW: previews and DEBUG journey hooks
  Views/  Intents/  Resources/   unchanged
```

**Where each file goes.** Every file not listed stays where it is.

| From | To | Slice |
| --- | --- | --- |
| `TechPulseApp.swift` init do-block, the BG `Task`'s three-step sequence | `AppLaunch.swift` `run(container:)`, `backgroundRefresh(context:)` | P1 |
| `Services/SeedData.swift` `seedIfNeeded` body | `AppLaunch.swift` `prepareStore(context:)` | P1 |
| `Services/KnowledgePack.swift` | stays in `Services/` (P2 declined; it uses `ModelContext` and `UserDefaults`, :255-260, so never `Pure/`) | none |
| `Services/{HabitEngine, KnowledgePathEngine, CoreadScoring, ConceptNeighbours, ExplainPrompt, ExplainRoute, WordSelection, ReadingReminder, PackFile, PackDraft, HostPacing, ResponseLimit, RSSParser}.swift` | `Pure/` (same names). `SemanticLinker` and `ConceptIndex` stay in `Services/` (§1) | P3 |
| `Services/PackInstaller.swift:5-177`: `namedOnce`, the `ActivePack` struct, `init(record:)`, `pathOrder`, `topologicalOrder` | `Pure/ActivePack.swift` | P3 |
| `Services/PackInstaller.swift:76-110`: `cached`, `inUse`, `refresh`, `resetCache`, `load`, `activeRecord` | stays, as `extension ActivePack` in `Services/PackInstaller.swift` | P3 |
| `Services/{PreviewData, UITestSupport}.swift` | `Support/` | P3 |

**Dependency rules (ADR-0013):**

1. Dependencies point one way only: `Views → Services → Pure → Models`.
2. `Pure/` never mentions any of these:
   - `ModelContext`, `FetchDescriptor`
   - `URLSession`, `UserDefaults`, `SecItem`
   - `LanguageModelSession`, `WidgetCenter`, `UNUserNotification`
   - `NaturalLanguage`, `NLEmbedding`

   It may use `@Model` types as values. The check below must print nothing:
   `grep -rnE 'ModelContext|FetchDescriptor|URLSession|UserDefaults|SecItem|LanguageModelSession|WidgetCenter|UNUserNotification|NaturalLanguage|NLEmbedding' TechPulse/Pure | grep -v '///'`
3. **One named exception:** `Pure/` engines default `pack:` to `ActivePack.inUse`, an in-memory cache that `Services/` keeps fresh.
4. The launch order lives only in `AppLaunch.swift`.

## 5. ADRs

Gatekeeper copies ADR-0012 and ADR-0013 into `docs/adr/` with status Accepted (approved by the user, 2026-11-10). ADR-0014 is declined and is not written; it would have amended a consequence of ADR-0011. Following `docs/agents/domain.md`, Gatekeeper would have amended that consequence in place (not done), adding this line under ADR-0011's paragraph "`KnowledgePack.suggestedSources` still exists…":

`**Amended (<date>):** it now lives in the unit-test target; see ADR-0014.`

None of these ADRs supersedes an earlier one.

### ADR-0012: `0012-launch-runs-in-one-place-in-the-order-written.md`

```markdown
# Launch runs in one place, in the order it is written

Launch is an ordered sequence: wipe the store for a journey, seed the resume,
install or refresh the built-in Pack, acquire Sources, settle Semantic and
Co-read Links, plant journey fixtures, decay Mastery, refresh the widget. The
order is load-bearing — #47 was a step running before the thing it needed, and
#26 and #38 were launches that inherited a previous run's state because the
journey reset missed it — and it was split across `TechPulseApp.init`,
`SeedData.seedIfNeeded` and a `defer` in `PackMigration.ensureBuiltinInstalled`.
Reading it meant reading three files, and the one named `SeedData` was running
Pack migration.

**Decision:** the launch order and the background refresh's sequence live in
`AppLaunch.swift`, each step in the order it runs with its ordering comment
beside it. `TechPulseApp` opens the container, calls `AppLaunch`, and registers
the background task. `SeedData` keeps what it is named for — the resume seed and
first-launch Source acquisition — and orders nothing.

## Considered options

- **Leave it split.** Rejected: checking any one step's position means
  opening three files, and the one a reader opens first shows half the order.
- **Let each step declare what it needs and derive the order.** Rejected: nine
  steps and one author; a dependency graph is harder to read than the list it
  replaces.

## Consequences

A new launch step is one line in one file, placed by reading its neighbours.
`PackMigration.ensureBuiltinInstalled` still refreshes the `ActivePack` cache in
its `defer`: that belongs to installing, not to launch order.
```

### ADR-0013: `0013-code-is-filed-by-what-it-may-touch.md`

```markdown
# Code is filed by what it may touch

`Services/` held thirty-nine files of four kinds — pure engines, store workflows,
platform adapters, and test and preview support — and nothing said which way
they could depend on one another. The pure engines are what keep the suite fast
and the rules testable without a simulator (`ExplainPrompt`, `CoreadScoring`,
`HabitEngine`), and nothing stopped one of them opening the store.

**Decision:** within the single app target, `Pure/` holds code that touches
nothing outside its arguments — no `ModelContext`, network, `UserDefaults`,
Keychain, Foundation Models, WidgetKit, notifications, or `NaturalLanguage`
embeddings (so `SemanticLinker` and `ConceptIndex`, which hold a process-wide
`NLEmbedding` cache, stay in `Services/`). `Services/` holds
everything that does. `Support/` holds previews and DEBUG journey hooks.
Dependencies run `Views → Services → Pure → Models`. The check is one grep
(`docs/plans/architecture-rethink.md` §4) and it must print nothing.

One exception, named so it does not spread: `Pure/` engines default their
`pack:` argument to `ActivePack.inUse`, an in-memory cache `Services/` keeps
current. Twenty test call sites rely on the default.

## Considered options

- **A Swift package for the pure code.** Rejected: the engines take `@Model`
  types as values, so the package would need the models and then the store; a
  second target for a one-developer app. The user chose folders only.
- **Folders by feature (Feed, Map, Packs).** Rejected: the engines are shared by
  every feature, so each would get an arbitrary home.
- **`Domain/` as the folder name.** Rejected: `CONTEXT.md` reserves the idea for
  **Field** and lists "domain" to avoid.
- **Leave it flat.** Rejected: small daily cost that never stops.

## Consequences

A folder is a promise the compiler does not keep; the grep keeps it. A file that
starts needing the store moves to `Services/` rather than earning an exception.
The two widget-shared files (`Views/Theme.swift`, `Models/WidgetSnapshot.swift`)
stay where `project.yml` names them.
```

### ADR-0014: `0014-the-compiled-pack-is-a-test-fixture.md` (DECLINED with P2; not written)

Not written: the user declined P2. Kept for the record.

```markdown
# The compiled AI Engineer pack is a test fixture, and lives with the tests

Since #6 the map is installed from `ai-engineer.json`. `KnowledgePack.swift`
survived in the app target as the fixture `BuiltinPacksTests` compares that file
against, and as the source of `ActivePack.compiled` — the fallback under
`ActivePack.inUse` that its own comment calls unreachable. The binary carried
two descriptions of the flagship, one of which nothing reaches.

**Decision:** `KnowledgePack.swift`, with `ActivePack.compiled` and the compiled
seeding helpers, moves to the unit-test target. The `inUse` fallback becomes the
flagship as the app ships it — `ai-engineer.json` through `BuiltinPacks`, decoded
once into a cached `static let` — which
`BuiltinPacksTests` proves equal, field by field, to what the fixture describes.

Amends ADR-0011's consequence "`KnowledgePack.suggestedSources` still exists,
and delivers nothing": it still exists and still delivers nothing, and is no
longer in the app at all.

## Considered options

- **Delete the fixture.** Rejected: it is the only independent statement of the
  flagship's content the JSON is checked against; ADR-0011 relies on it.
- **Keep it in the app.** Rejected: it is a second source of truth kept only for
  tests — the shape #46 was about.

## Consequences

This is a behaviour change on a failure path, approved by the user: if
`ai-engineer.json` failed to load, the fallback is an empty Pack rather than the
compiled one. Such a build already fails `BuiltinPacksTests`, and the fallback
is behind a launch install that has to have failed first.
`knowledgePackVersion` stays in the journey reset's `seedingDefaultsKeys`
(`UITestSupport.swift:190-191`): no app code reads it any more, but keys stay
exact.
```

## 6. Phase 2 slices

The full suite is slow, so there are few slices. Each has one purpose.

### The gate (Gatekeeper runs it for every slice; the Builder never claims green without it)

```bash
cd /Users/johnchen/Desktop/Programming/01_Apps/TechPulse
xcodegen generate                       # every slice that adds/moves a file
set -o pipefail
xcodebuild test -scheme TechPulse \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' 2>&1 | tee .git/rethink/slice.log
xcrun xcresulttool get test-results tests --path <printed .xcresult>   # walk testNodes
```

Then the mechanical checks in §3, and from P3 onward the `Pure/` grep in §4.

**P1 and P3 also get a Release build** (they move `UITestSupport`'s call sites and the file itself). A dropped `#if DEBUG` on a call site fails this build; a dropped wrapper on the file itself is caught by the string check, so the store-wipe launch argument cannot ship:

```bash
xcodebuild build -scheme TechPulse -configuration Release \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .git/rethink/release-dd CODE_SIGNING_ALLOWED=NO
test -d .git/rethink/release-dd/Build/Products/Release-iphonesimulator/TechPulse.app \
  && ! grep -rqa -- '-uitest-' .git/rethink/release-dd/Build/Products/Release-iphonesimulator/TechPulse.app \
  && echo "no journey hooks in Release"
# Positive control: the same grep must FIND the hooks in a Debug build, or the check above proves nothing.
xcodebuild build -scheme TechPulse -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .git/rethink/release-dd CODE_SIGNING_ALLOWED=NO
test -d .git/rethink/release-dd/Build/Products/Debug-iphonesimulator/TechPulse.app \
  && grep -rqa -- '-uitest-' .git/rethink/release-dd/Build/Products/Debug-iphonesimulator/TechPulse.app \
  && echo "control: hooks found in Debug"
```

The `test -d` matters: without it, a missing path makes grep exit 2, and the `!` turns that into a false pass. Both lines must print; if either is missing, the slice is not green.

The scheme builds `TechPulseWidgetExtension` too, and embeds it in the `.app`, so one build and one grep cover both.

**What counts as green:**
- The build succeeds for the app and the widget extension.
- Reading the `.xcresult` shows zero failures.
- The test count equals the P0 baseline, except P4, which adds its own tests.
- No test is edited except mechanically. The mechanical edits are P1's rename of a call site, and P4's `extension AnthropicHostAndKey { … }` wrap around two existing suites (no body changed).

**Failures:**
- If the whole embedding cluster fails together (`test-baseline.md`), it is a cold simulator: re-run.
- `testStandingSourceOfferJourney` gets one retry.
- Anything else is a regression. Undo the slice (below) and diagnose it before trying again.

**Checkpoints and undo.** Nothing is committed, so each green slice is saved as a patch against `72e7f37` in `.git/rethink/`, which git never tracks and `git clean` never touches. Both commands are scoped to the four paths a slice may change, so the plan, the ADRs and the ADR-0011 amendment under `docs/` are never touched. Run them under `bash`.

```bash
S="TechPulse Tests TechPulse.xcodeproj project.yml"
# After slice N is green:
git add -A -- $S && git diff --cached --binary 72e7f37 -- $S > .git/rethink/after-PN.patch && git reset -q
# To undo a red slice N (for P0, leave out the git apply):
git restore --source=72e7f37 --staged --worktree -- $S \
  && git clean -fd -- $S \
  && git apply --index .git/rethink/after-P(N-1).patch \
  && git reset -q
```

Tried in a scratch clone of `72e7f37`: new untracked files, a modified file, a staged `git mv`, a staged `git rm` and a binary file all came back to the previous checkpoint exactly, and an uncommitted change under `docs/` survived. Two traps the scoping avoids: `git reset --hard` would also revert the ADR-0011 amendment, and an unscoped patch would carry the untracked `docs/plans/` and then fail to apply over it. `git restore` rather than `git checkout <commit> -- paths`, because only `restore` removes staged files that do not exist in `72e7f37`.

### Slices

**P0: Baseline and characterization tests (tests only)**

- **Files:** new tests only. Each one uses only what the bundle already has: `StubTransport`, `TestStore`, the in-memory container. No new helpers.
- **Steps:**
  1. Run the gate on unchanged `72e7f37` and record the counts.
  2. Add the tests below (§7 maps each one to its abuse case).
  3. Run the gate again on unchanged app code. The new baseline is the old count plus these tests.
- **Tests to add:**
  - **FullTextService** (TM 2a, 2b), in `Tests/UnitTests/FullTextServiceTests.swift`:
    - An `http://` link means zero requests and an unchanged body.
    - A reply of `maxBytes + 1` leaves the body unchanged.
  - **Probe over http** (TM 2c), in `FeedDiscoveryTests.swift`, using the existing `accept` helper at :142:
    - Offer one http and one https suggestion, both ticked.
    - Expect no request to the http URL, the http one not subscribed, and the https one subscribed.
  - **Keychain** (TM 7), in `ByoKeyTests.swift`:
    - The saved item reads back as `AfterFirstUnlockThisDeviceOnly` and not synchronizable.
    - On `errSecMissingEntitlement` the test **skips visibly** (a recorded skip, not a pass).
  - **Widget snapshot** (TM 8), in `WidgetSnapshot` coverage (new `Tests/UnitTests/WidgetSnapshotTests.swift`):
    - It encodes exactly the 8 keys.
    - `appGroup == "group.com.johnchen.TechPulse"`.
    - The test compares `appGroup` against the string literal. Gatekeeper checks that both `.entitlements` files hold the same group with `grep -c group.com.johnchen.TechPulse TechPulse/TechPulse.entitlements TechPulseWidget/TechPulseWidget.entitlements`.
  - **Launch** (guards P1), in new `Tests/UnitTests/LaunchCharacterizationTests.swift`. All of these call today's `SeedData.seedIfNeeded`:
    - (a) A fresh store ends up with the flagship active by file name, Sources equal to the flagship's suggestions, resume Concepts known, and Co-read Links rebuilt.
    - (b) A pre-Pack compiled seed is adopted and Mastery is kept.
    - (c) A second launch subscribes nothing new and leaves `builtinPackVersion` and the Dependency rows unchanged.
  - **Fallback** (characterizes today's fallback; P2 declined): after `ActivePack.resetCache()`, which drops only the in-memory cache and clears no UserDefaults key, every field of `ActivePack.inUse` equals the `KnowledgePack` fixture's. That covers field, specialtyCluster, clusterOrder, stage titles/subtitles/concepts, suggestedSources, conceptNames, sideQuestConcepts and origin. The test body is synchronous and `@MainActor`, as `TestStore.swift:40-44` requires.
- **Equivalence:** the app code is untouched. Every new test passes on `72e7f37`.
- **Done when:** the baseline is recorded and every new test is green.

**P1: Launch in one place (ADR-0012)**

- **Files:**
  - new `TechPulse/AppLaunch.swift`
  - `TechPulse/TechPulseApp.swift`
  - `Services/SeedData.swift` (`seedIfNeeded` is deleted)
  - call-site renames: `Services/PreviewData.swift:10`, `Tests/UnitTests/AnalysisEligibilityTests.swift:157`, `SourceAcquisitionTests.swift:395`, and P0's launch tests
- **What moves:** lines move without being rewritten.
  - `AppLaunch` is an `enum` with `@MainActor static` functions, like `SeedData`.
  - `prepareStore(context:)` is `seedIfNeeded`'s body (`SeedData.swift:13-25`, comments included), with `SeedData.` added to the two `SeedData` calls.
  - `run(container:)` is the init do-block after the container line (`TechPulseApp.swift:15-32`) verbatim, with the `#if DEBUG` calls in the same places. Line 20 becomes `prepareStore(context: container.mainContext)`.
  - `@MainActor static func backgroundRefresh(context:) async` holds exactly three calls with their comments (`TechPulseApp.swift:42-46`): `FeedSyncService.syncAll`, then `IntelligenceService.analyzePending`, then `WidgetRefresh.refresh`. ADR-0012 moves only the sequence.
  - BG task plumbing stays in the `register` closure in `TechPulseApp.init`: the `guard` cast, `scheduleAppRefresh()`, the `Task { @MainActor in … }` wrapper, `setTaskCompleted(success: true)` and `expirationHandler`. The `Task` body becomes `await AppLaunch.backgroundRefresh(context: container.mainContext)` followed by `refresh.setTaskCompleted(success: true)`.
  - `TechPulseApp.init` keeps `container = try AppSchema.container()`, the `fatalError` and the `BGTaskScheduler.register`.
  - `PackMigration.swift:40`'s `defer` stays where it is; P1 does not move it.
- **Equivalence:**
  - P0's launch tests (a), (b) and (c), unedited apart from the call-site name.
  - The full suite, and the journeys, which launch with `-uitest-reset-store`.
  - Invariant 6, checked by reading `run`.
- **Done when:** the gate is green, the count is 581 total (579 + the 2 journeys), unchanged, and this prints nothing:
  `grep -nE "seedIfNeeded|ensureBuiltinInstalled|applyTimeDecay|UITestSupport|syncAll|analyzePending|WidgetRefresh" TechPulse/TechPulseApp.swift`

**P2: Compiled Pack to tests (ADR-0014). DECLINED by the user; do not build. Kept for the record.**

- **The change:** if `ai-engineer.json` fails to load, the `inUse` fallback becomes an empty Pack, where today it is the compiled one (`PackInstaller.swift:88`). Skeptic and Reviewer flagged it; Skeptic recommends no. If the user does not say yes, P2 is skipped, ADR-0014 and the ADR-0011 amendment are not written, and P0's fallback test still lands (it characterizes today's fallback).
- **Files:**
  - `Services/PackInstaller.swift:85-88`: add `static let flagship: ActivePack`, decoded once (a cached `static let` on the `@MainActor` struct, not rebuilt per call) from `BuiltinPacks.named(BuiltinPacks.aiEngineerFileName)`, mapping each `PackFile` field the way `install` writes the record. Point the fallback at it, with an empty `ActivePack` if the file is missing.
  - `git mv Services/KnowledgePack.swift Tests/UnitTests/Fixtures/KnowledgePack.swift`. The file's `extension ActivePack { static var compiled }` and `seed`/`seedIfNeeded` go with it, which `PackDrivenPathTests`, `PackMigrationTests`, `KnowledgePathTests` and `BuiltinPacksTests` already use from the test target.
  - `xcodegen generate`.
- **Equivalence:**
  - P0's fallback test passes before and after, unedited.
  - `BuiltinPacksTests` passes unedited.
- **Done when:** the gate is green, and `grep -rn "KnowledgePack" TechPulse --include=*.swift` finds only comments.

**P3: Folders (ADR-0013)**

- **Files:**
  - `git mv` the 13 pure files to `TechPulse/Pure/`. `SemanticLinker` and `ConceptIndex` stay in `Services/`. `KnowledgePack.swift` also stays in `Services/` (P2 declined).
  - Cut `PackInstaller.swift:5-177`, minus the cache statics, into `Pure/ActivePack.swift`. `namedOnce` goes from `private` to `internal`; nothing else changes. The cache statics stay in `PackInstaller.swift` as `extension ActivePack`.
    - Exactly: lines 4-75 (both MARKs, the `[String]` extension, the struct through `init(record:)`) and 111-177 (`pathOrder`, `topologicalOrder`, the struct's closing brace) go to `Pure/ActivePack.swift`, under the same two import lines as `PackInstaller.swift:1-2`.
    - Lines 76-110 (`cached` through `activeRecord`) stay, wrapped in `extension ActivePack {` … `}`. Members of an extension of a `@MainActor` struct are still `@MainActor` (invariant 7), and `cached` stays `private` because every use of it is in that same file.
    - `private extension [String]` becomes `extension [String]`. `PackInstaller.swift:505` still uses `namedOnce` from the other file, which is why it has to widen.
  - `git mv` `PreviewData` and `UITestSupport` to `TechPulse/Support/`.
  - `xcodegen generate`.
- **Equivalence:**
  - The staged `git diff --cached -M --stat` (§3) shows the 15 renames, all at 100% except `PreviewData.swift`. That one is just under 100%, because its only difference from `72e7f37` is P1's one-line `prepareStore` call-site rename. `git diff --cached -M 72e7f37 -- TechPulse/Support/PreviewData.swift` must show exactly that one line. `ActivePack.swift` shows as new and `PackInstaller.swift` as modified.
  - The `ActivePack` cut shows the same lines leaving one file and arriving in another.
  - `project.yml` is untouched (invariant 5).
  - The `Pure/` grep prints nothing.
  - The `#if DEBUG` wrapper is still on lines 1 and the last line of `UITestSupport.swift`.
- **Done when:** the gate is green and the grep is empty.

**P4: One guarded JSON-object reader. APPROVED by the user: behaviour change on the failure path (a crash becomes `nil`).**

- **Recommendations:** Skeptic: yes, but as a follow-up issue rather than in this restructure. Security-Reviewer: yes, in this restructure, because feed-influenced input reaches the model prompt and so can steer the reply that triggers the crash.

- **Files:**
  - `Services/AnthropicClient.swift`: one `nonisolated static func decodeObject<T: Decodable>(_: T.Type, from text: String) -> T?`, the body of `PackGenerator.parseRemoteJSON` made generic, keeping the `start < end` guard.
  - `IntelligenceService.swift:182-185` and `:233-236` call it.
  - `PackGenerator.parseRemoteJSON` becomes a one-line call, keeping its name and signature.
- **Equivalence:**
  - **Tests first (Threat-Modeler A1).** All of them are written and seen red before `decodeObject` exists and before either call site changes. They are new tests that land in this slice; that is the declared exception to "count equals baseline".
  - **`decodeObject` unit tests**, in the existing "Anthropic client" suite in `Tests/UnitTests/ByoKeyTests.swift`. They decode a test-local `Decodable` struct, and are red because they do not compile until `decodeObject` exists:
    - A1-a to A1-d: `nil` for `"}{"`, `"} x {"`, `"no braces"`, `""`, `"{"` and `"}"`.
    - A1-e, the positive control: a ```` ```json ````-fenced valid object with prose around it decodes to the object.
  - **Path tests** (A1-f, A1-g), added inside the existing "Anthropic client" suite (`AnthropicClientTests`, `ByoKeyTests.swift:86`), marked `@MainActor` per test. They are red by trapping on today's code.
  - **One serialized parent for both shared resources.** Swift Testing runs suites in parallel, and `.serialized` orders tests only within a suite and the suites nested in it (`StubTransport.swift:26`). The path tests share two things, each with a different existing suite:
    - The Anthropic host stub, shared with "Anthropic client" (`ByoKeyTests.swift:99-100` calls `stopServing`/`serve` on that host). Run in parallel, a path test could lose its `"}{"` reply. Its stub-received assertion could also pass on the other test's request (Threat-Modeler, Security-Reviewer).
    - The live `anthropic-api-key` Keychain item, read by "Explain with no model and no key" (`ExplainDegradationTests`, `ExplainPromptTests.swift:163-195`). It could silently take its other branch, or pass its `canDeepen` guard at :179 and then send the dummy key to api.anthropic.com at :186 (Skeptic).
    - So: add `@Suite("Anthropic host and live key", .serialized) struct AnthropicHostAndKey {}` to `ByoKeyTests.swift`. Wrap `AnthropicClientTests` and `ExplainDegradationTests` each in `extension AnthropicHostAndKey { … }`. That is two added lines per suite, **no re-indent and no body changed**. The parent's `.serialized` applies to its nested suites, so nothing in either suite overlaps a path test. Test ids gain the `AnthropicHostAndKey/` prefix; the count is unchanged apart from the new tests.
    - No other unit test touches the Anthropic host or the live key: `PackGenerator.tier`, `generate` and `analyzePending`'s key paths are not called by the unit suite (Builder, Planner checked).
    - A1-f: `deepen` with a stubbed 200 reply whose text block is `"}{"` returns `[]`, and the store has no new Concept.
    - A1-g: `define(term:excerpt:context:)` with the same reply returns `nil`, and the Concept table stays empty.
    - Both functions build `AnthropicClient()` on `URLSession.shared`. Stub it with `StubTransport.registerGlobally()` (as in `SourceAcquisitionTests.swift:61`) and `serve(AnthropicClient.endpoint, …)`, and call `unregisterGlobally()` in a `defer`.
    - Each test asserts `StubTransport.lastRequest(to: AnthropicClient.endpoint.host()!) != nil`. Without that check, an early return before the parse would pass for the wrong reason.
    - Both functions read the default Keychain account `anthropic-api-key`. The test reads the existing value **before** saving the dummy key. In the `defer`, it writes that old value back if there was one, and deletes only when it was `nil`. An unconditional delete in the `defer` is a 🔴 finding (Security-Reviewer). A real key on the host is never lost.
    - Where `IntelligenceService.isModelAvailable` is true, or the Keychain save fails with `errSecMissingEntitlement`, the opt-in path is unreachable. The test is a **visible skip** (`.enabled(if:)` or a recorded skip), never a pass. Like abuse case 7, a skip goes to the user as an open item.
    - The dummy key is a fixed, recognisable value (`"sk-ant-test-p4"`). Setup treats an existing key equal to it as stale: it deletes that key and treats the old value as `nil`. Any other existing value is a real key: setup keeps it as the old value and never deletes it (Security-Reviewer). So a run killed before its `defer` cannot leave the dummy behind as the "original" to restore.
    - A trap kills the whole test process before the `defer`. The Builder shows the red with `-only-testing:` on these two tests and keeps the log. The red run happens on a throwaway simulator, created for it and deleted after (`xcrun simctl create TP-red "iPhone 17 Pro"` … `xcrun simctl delete TP-red`), so the trap that skips the `defer` cannot cost a real key on a simulator anyone uses (Threat-Modeler). They do **not** reset any simulator's keychain: that would wipe any real key saved there for the journeys (Skeptic). A dummy left behind by the trap is cleared by the next run's setup, which treats `"sk-ant-test-p4"` as stale. The post-fix green run of the same two tests (`-only-testing:`) does this before the Gatekeeper's full gate. The `-only-testing:` ids carry the `AnthropicHostAndKey/AnthropicClientTests/` prefix.
  - `PackGeneratorTests` "reads a fenced reply" (:84) and "a reply with no object in it is not a pack" (:90-96) pass unedited.
  - `PackGenerator.generate` still calls `sanitize` and then `PackValidator.validate` (`PackGenerator.swift:149` → `:157`). `parseRemoteJSON` stays only the extractor and validates nothing.
  - `AnthropicClient`'s `ResponseLimit.maxBytes` check (:68) stays the first thing after `data(for:)`.
- **Done when:** the gate is green, the count is 581 plus the new tests (Gatekeeper records the new baseline), the red log for A1-f and A1-g is kept in `.git/rethink/`, and:
  - `grep -rn '\[start...end\]' TechPulse` finds one site, in `AnthropicClient.swift`.
  - `grep -c 'AnthropicClient.decodeObject' TechPulse/Services/IntelligenceService.swift` prints 2.

**Order:**
- P0 must come first: it is the safety net for everything else.
- P3 without P2 (verified against the code): P3 runs unchanged: the `ActivePack` cut still leaves the cache statics (with `cached ?? .compiled`) in `Services/PackInstaller.swift`, and `KnowledgePack.swift` stays in `Services/` with its `extension ActivePack { static var compiled }`. Nothing in `Pure/` names `KnowledgePack`, so the `Pure/` grep is unaffected. In the lines cut to `Pure/ActivePack.swift`, and in the 13 pure files, `KnowledgePack` appears only in comments (`PackInstaller.swift:23`, `WordSelection.swift:13`).
- **Final order: P0 → P1 → P3 → P4.** P2 was declined. P3 runs as written for the no-P2 case above; P0's fallback test (A3) still lands and stays green, because it characterizes today's `cached ?? .compiled` fallback, which is unchanged.
- The checkpoint before P3 is `after-P1.patch`, and before P4 it is `after-P3.patch`.

## 7. Abuse cases → tests, and the slice each one must precede

| # | Case (Threat-Modeler) | Test | Lands | Must pass before |
| --- | --- | --- | --- | --- |
| 1 | Feed XXE | `RSSParserTests.swift:113` (exists) | n/a | P3 (moves `RSSParser`) |
| 2 | http never leaves; 5 MB cap | `FeedSyncTests.swift:319,572,583`, `PackSelectionTests.swift:379`, `ResponseLimitTests.swift:110`, `ByoKeyTests.swift:130` (exist) | n/a | P3 (moves `HostPacing`, `ResponseLimit`), P4 (`AnthropicClient`) |
| 2a/2b | FullText http / over-cap | new, `FullTextServiceTests` | P0 | P1 |
| 2c | http suggestion through `accept` is never probed | new, `FeedDiscoveryTests` | P0 | P1 (moves Source acquisition), P3 (moves `HostPacing`) |
| 3 | Egress content closed | `ExplainPromptTests.swift:50,119`, `ExplainRouteTests.swift:115`, `PackGeneratorTests.swift:257,285`, `ByoKeyTests.swift:70` (exist) | n/a | P3 (moves `ExplainPrompt`/`ExplainRoute`), P4 |
| 4 | Invalid Pack rejected, store untouched | `PackSelectionTests.swift:216,248`, `PackInstallerTests.swift:233`, `PackGeneratorTests.swift:35,154` (exist) | n/a | P3 (cuts `PackInstaller`, moves `PackFile`), P4 (touches `PackGenerator`) |
| 5 | Pack identity (ADR-0008) | `PackMigrationTests.swift:491,518,606`, `PackRetirementTests.swift:66`, `PackSelectionTests.swift:186` (exist) | n/a | P1, P3 (moves `PackFile`, cuts `ActivePack`) |
| 6 | Schema not dropped by another entry point | `WeeklyLearningIntentTests.swift:30` (exists) + `ModelContainer(` grep | n/a | every slice |
| 7 | Keychain protection class | new, `ByoKeyTests` (visible skip without entitlement) | P0 | every slice (no slice touches `KeychainStore`). A visible skip is not green: it goes to the user as an open item, either waived or re-run on a host with the Keychain entitlement |
| 8 | Widget snapshot = 8 keys, agreed group | new, `WidgetSnapshotTests` | P0 | P1 (moves the widget refresh), every slice (no slice moves `WidgetSnapshot`) |
| 9 | Generated Pack's URLs not contacted | `PackInstallerTests.swift:217`, `PackSelectionTests.swift:282` (exist) | n/a | P1 (moves Source acquisition), P4 (touches `PackGenerator`) |
| A1 | Model reply `"}{"` doesn't crash | new, `decodeObject` + `deepen`/`define` | P4 | P4's code change |
| A2 | Launch characterization | new, `LaunchCharacterizationTests` | P0 | P1 |
| A3 | Fallback Pack = fixture | new, fallback test | P0 | every slice (P2 declined; guards today's fallback) |

## 8. Not doing, with reasons

- **P2, moving the compiled Pack to the tests, and ADR-0014.** Declined by the user on 2026-11-10. It changed the failure-path fallback from the compiled Pack to an empty one. `KnowledgePack.swift` stays in `Services/`, and ADR-0011 is not amended.

- **Fixing swallowed errors (§2 #3).** It changes behaviour. Recommend an issue, decided case by case.
- **The second container in the intent (§2 #7).** It needs a device reproduction first. Recommend an issue.
- **The `UserDefaults` key consolidation (`defaultsKeys` for every owner).** It removes three literal duplicates, and that is not worth a full suite run. Revisit when a key next changes.
- **Removing the `ActivePack` cache or the `.inUse` default arguments.** Removing the cache brings back a fetch per redraw. Removing the defaults means 20 test edits, which counts as non-mechanical.
- **Splitting `ForceGraphView.swift`, and the `PackInstaller` duplicate deletes.** Both are cheap, and neither is worth a UI-suite run on its own.
- **Deduplicating sync-then-analyse.** The four sites differ.
- **Moving logic out of `FeedView` or other views.** That is the riskiest place to drift into UI changes, for little gain.
- **A Swift package or module split.** The user declined it.
- **The resume seed, the PRIVACY.md widget field list, ArticleView link hardening.** These are product or behaviour decisions for the lead.
