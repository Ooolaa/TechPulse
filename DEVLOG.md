# TechPulse — Development Log

> Daily record of the development process. Newest first. Each entry: what was
> built, what was verified, and what was learned.
>
> Entries before 2026-08-17 refer to CareerPulse as an active sibling project.
> It is retired — one app, Packs are runtime data in it. See
> [ADR-0005](docs/adr/0005-careerpulse-is-retired-and-what-came-across.md) for
> what came across and what did not.

---

## 2026-09-29 — The map was walkable and still unusable (#65, on device)

Installed on an iPhone 14 Pro and handed to someone with VoiceOver on. The
verdict: the full map was unusable, and 89 dots was too many.

**What was wrong**

Nothing that any test could see. Every dot was reachable, every label said the
right words — name, mastery state, the dashed frontier ring, the recency
ripple — and crossing the map cost 89 swipes with no way past an area you did
not care about. A sighted reader takes the same map in at a glance.

The structure was wrong, and correct labels on the wrong structure is still the
wrong answer.

**What it is now**

A two-level tree. Islands are the level the app itself navigates by — the
Knowledge tab is a list of clusters and you open one — so VoiceOver gets the
app's own shape instead of a second one invented for it.
`.accessibilityElement(children: .contain)` is what makes an island skippable:
one swipe past a whole cluster rather than through it, with the container
saying what is inside before you decide to enter ("Foundations, 14 concepts,
6 known, 2 ready to learn").

**7 swipes to cross the map instead of 89.** Largest island, 14. Inside an
island the frontier leads, because "ready to learn" is the small actionable set
and it is what someone opens a knowledge map for.

Confirmed on the device by the same reader: 7 islands works, frontier-first is
right.

**Learned**

- **A test can only fail on a property you thought to assert.** Mine asked
  whether every dot was reachable and whether the labels were correct. Both
  were true and neither was the question. Nothing asked what it *costs* to get
  anywhere, because cost is not a property of a label — it is a property of the
  tree, and I had not written down that the tree had a shape worth checking.
  The fix carries that assertion now, as a number, so the next change to this
  structure has to argue with it.
- **"VoiceOver can reach it" and "VoiceOver can use it" are different claims,
  and only the first one is cheap to verify.** `test-baseline.md` already said
  this in a sentence about walking the app by hand on a device; the sentence was
  right and I had treated it as a nicety. It is the whole difference between an
  accessibility pass that ships a checkbox and one that ships a usable app.
- **The device is not an optional step for this class of change.** Six journey
  runs across two appearances, 45 screenshot steps each, and 539 green tests
  said nothing about the defect that mattered most. One person holding the
  phone found it in a minute.

---

## 2026-09-21 — The map speaks, and the type is the reader's (#65, #66, #67)

ROADMAP Horizon 1 item 2, all three parts. The template calls accessibility
non-negotiable and the graph had been a silent Canvas since it was built.

**Built**

- **VoiceOver on the knowledge map (#65).** A `Canvas` is one opaque element to
  VoiceOver, so the thing this app is *for* said nothing. `GraphAccessibility`
  gives it a walkable tree through `accessibilityChildren`, as Buttons wired to
  the same `onSelect` a tap uses — so activating a dot opens the glossary
  strip, which is the two-step everyone else gets rather than a read-only list
  of names. Everything the map says by drawing is said out loud: colour is
  mastery, the dashed ring is the frontier, the ripple is recency.
- **It deliberately breaks two rules the drawing code follows.** It does not
  collision-cull — culling answers crowding on a screen and answers nothing to
  a reader who has no screen, so a culled dot would simply cease to exist. And
  it does not order by position: the layout is a physics result seeded with
  `.random(in: -60...60)`, so a spatial walk would change order between
  launches. It walks by cluster, which is what #65's acceptance asks for.
- **Reduce Motion stills the map (#66)** by removing the `TimelineView` rather
  than feeding it a frozen date — so the setting stops the 30fps redraw and the
  O(n²) loop behind it instead of hiding their output. `settle(in:)` runs the
  layout out first, because the honest still frame is the simulation's last one
  and frame 1 is the random scatter. The recency ripple keeps its ring at a
  fixed phase: the setting takes the motion, not the fact.
- **Dynamic Type (#67).** 186 fixed sizes scale, through a `.scaledFont`
  modifier that puts the design's own point numbers on the `UIFontMetrics`
  curve — so every screen keeps the proportions `design/` was drawn with and
  only the reader's setting moves them. Display type rides `.title2`/`.title3`
  so a headline does not outrun the paragraph under it.
- **The size that mattered most was not among the 188 the issue counted.**
  Article prose is drawn by `UITextView` in `SelectableText`, which a
  `.system(size:` grep never reaches, and it was pinned at 15pt with
  `adjustsFontForContentSizeCategory` unset: the reading surface of a reading
  app, fixed. The in-app **Text size** picker now means what Books' and Safari
  Reader's do — the base that the system setting scales, instead of a private
  re-implementation that overrode it.
- **Nine chrome glyphs stay fixed, and say so.** A checkmark in a 22pt circle
  grows 3.1× at AX5 while the circle does not, and spills out of its own
  background. `badgeGlyph` is that decision stated once instead of nine silent
  exceptions — which is what #67 means by a remaining fixed size having a
  reason that holds. The three sites that are *not* chrome went the other way:
  the quiz score, the mastery percentage and the daily-goal count are read, so
  their rings grow with `@ScaledMetric`.

**Verified**

- Unit suite **518 tests, 0 failures** (498 before; 20 added). Embedding cluster
  absent throughout — the environment was warm on the first run and stayed so.
- The journeys are what caught the one real regression, and the unit suite
  structurally could not have: `.accessibilityIdentifier` applied *before*
  `.accessibilityElement(children: .contain)` does not land on the container
  that modifier creates, so `knowledgeGraph` stopped resolving and
  `testCoreJourney` died at the pinch in both appearances, costing 7 of 45
  screenshot steps. 510 green tests said nothing, because none of them launch
  the app. Fixed by ordering the identifier last; core journey re-run and
  passing, the query resolving at t=81.76s.
- Before/after screenshot pairs, light and dark. No new clipping, no new
  overlap. The largest diffs are content, not layout — a different concept in
  the sheet, a different live headline, the force layout's per-launch scatter.

**Learned**

- **`Font.system(size:)` does not scale, and `relativeTo:` is not available for
  the system face** — it lives on `Font.custom(_:size:relativeTo:)`, which wants
  a family name. Hence the `UIFontMetrics` layer rather than a one-line fix.
- **`scaledValue(for:)` and `scaledFont(for:).pointSize` are not
  interchangeable, and choosing wrong is invisible at the default setting.** A
  new test caught the two paths disagreeing by ⅓pt, and the first fix — routing
  both through `scaledFont` — was wrong: a `UIFont`'s size is a whole number, so
  it turns the design's 11.5 into 12.0 and lets two adjacent Dynamic Type steps
  land on the same size. The monotonicity test caught that within one run. The
  gap is structural, not drift, because prose must hand UIKit a `UIFont`; the
  test now pins that the two stay within a point, which still fails the moment
  either stops reading the reader's setting.
- **Removing an animation removes an invalidation.** With the `TimelineView`
  gone, nothing re-ran the Canvas after `configure` rebuilt the simulation —
  and all three `configure` calls happen in handlers that fire *after* the body
  that produced the current Canvas. The 30fps redraw had been papering over that
  ordering for free, within 33ms, and the `edgeSignature` comment describes
  exactly the scenario it silently fixed. A generation token replaces it.
- **An accessibility setting must not cost the reader performance.** `settle`
  first ran inside the `Canvas` renderer: the full 240-frame cap of an O(n²)
  pass, ~2.4M square roots at the full map's 141 dots, on the main thread during
  a draw. Turning Reduce Motion on bought a hitch instead of a still map.
- **Light is the failing mode for contrast here, not dark.** Measured off the
  journey screenshots: `textTertiary` 2.96:1 and `danger` 3.96:1 both fail WCAG
  AA in light while passing in dark, which inverts this repo's own standing
  advice that dark is where drift hides. And `Theme`'s claim that mode-constant
  mastery colours keep a colour-blind-safe ordering "in both modes" is true
  relative to each other and false against the chassis — `stateNew` swings
  2.26:1 to 7.55:1 and inverts the map's hierarchy. Filed as #77 rather than
  fixed here: that is colour, and it touches a decision made on purpose.
- **A doc named a test that never existed.** `test-baseline.md` promised a
  `testVoiceOverCanWalkTheMap` that appears nowhere in `Tests/`, and it read as
  accessibility coverage for two months. Corrected in the same pass.

---
## 2026-08-31 — arXiv not answering stops being reported as arXiv having nothing (#63)

**Built**
- **A third answer, in the Probe's vocabulary.** `TopicSearchService.findArticles`
  returned `Int`, and returned `0` for a 429, a timeout, no network and an
  over-cap response alike; the sheet rendered `0` as "No new matches right now".
  So a host that refused to answer was reported to the reader as a host with no
  papers — a claim about arXiv's contents that nothing supported. It returns
  `Outcome` now: `.found(Int)`, where zero is a real answer, and
  `.nothingLearned`, which is not an answer about arXiv at all.
  [ADR-0011](docs/adr/0011-a-source-is-offered-not-delivered.md) already had the
  words — "a host that refused, timed out or said nothing has said nothing about
  its URL" — and #14 already had the lesson, which is Kaggle's blog dying in 2020
  with nothing saying so. This path had two answers where both say three.
- **The information was there and was being dropped.** `ResponseLimit.verdict`
  returns `.refused(status: 429)`. `findArticles` called `accepts(_:_:)`, which
  `ResponseLimit` documents as the variant "for the callers that have nowhere to
  put the reason". It has somewhere to put it now.
- **A refusal no longer strands the reader.** The button was
  `.disabled(foundCount != nil)`, so one silent failure ended the feature until
  the sheet was closed and reopened — for a condition whose whole remedy is to
  try again. `.nothingLearned` leaves it enabled and says so.
- **Ten results, not three.** The offer only appears below three Articles and
  disabled itself after one use, so the ceiling of this feature was a Concept
  going from two Articles to five, once, ever. Ten is what the sheet displays
  (`recentArticles.prefix(10)`), so it is the point past which more stops
  reaching the reader.

**Verified** by the unit suite — **510 tests in 49 suites**, three new: a 429 is
`.nothingLearned`, an empty Atom reply is `.found(0)`, and a full reply files all
ten. And live, which is the part worth having: arXiv was returning **HTTP 429
"Rate exceeded"** to this network throughout (15.6 s, 0.4 s, 11.2 s across three
attempts with the app's own User-Agent), so `testCoreJourney` ran against the
real fault and `5b2b-topic-search.png` shows the sheet saying **"arXiv didn't
answer — tap to try again"** under "APPEARS IN 0 ARTICLES". The screenshot used
to be of the app saying something untrue.

**Learned: the journey was asserting the bug.** Its wait condition was
`says.contains("Added") || says.contains("No new matches")` — so it passed by
being told the false thing, and would have hung for 45 s and failed on the honest
one. A test that waits for a specific sentence is coupled to that sentence being
right. It accepts the third outcome now, and `foundNothing` became
`addedNothing`, because a search that was refused also leaves no Article row to
drill into.

**One self-inflicted delay worth recording.** The first journey run failed at
onboarding — "onboarding never appeared on a wiped store". Nothing to do with
this change: the #62 device work had written `hasOnboarded = YES` into the
simulator by hand, and `resetStore` wipes the store but not `UserDefaults`.
Debugging state left on a simulator outlives the session that wrote it.

**No new Egress.** `export.arxiv.org` is entry 4 and stays entry 4. Raising
`max_results` widens what that entry carries without lengthening the list, which
is a change to the promise worth writing down rather than a new one.

**Review found six things, and two of them were the same bug wearing other
clothes.**

- **A 200 that is not a feed still said "no matches".** Only a transport failure
  and a `ResponseLimit` rejection reached `.nothingLearned`; an interstitial or
  an error page parses to zero items and came back `.found(0)`. `RSSParser.read`
  reports `isFeedDocument` — #58 added it for exactly this distinction — and this
  path was calling `parse`, which drops it. Worse for arXiv in particular: it
  answers a query it cannot run with **HTTP 200 and a valid Atom feed whose one
  entry is the error**, which was being filed as an Article titled "Error" and
  reported as "Added 1 fresh article ✓".
- **Ten results quietly spent the Feed's day.** `syncAll` computes `addedToday`
  over every Article with no filter on `sourceName`, so topic-search papers
  consumed the 30/day intake allowance — while `TopicSearchService`'s own comment
  claimed they "bypass the daily intake cap". They bypassed being *limited* by
  it, not *spending* it. Three searches at ten papers each silenced every Source
  until midnight, which reads as the subscriptions having died. The comment was
  right about the intent; `addedToday` now excludes them, and a test holds it.
- **A successful search deleted its own confirmation.** The button renders only
  while the Concept has fewer than three Articles, so adding three or more
  removed the button — and its "Added N ✓" and its haptic — at the instant it
  worked. At the old limit of three a partial result still showed; at ten a
  typical success showed nothing but a vanishing control.
- **The new tests raced the old ones.** `StubTransport.Route` is keyed by host
  and path, deliberately not by query, so a second suite stubbing
  `export.arxiv.org/api/query` is stubbing the same route — and suites run in
  parallel. Both suites now live in one `.serialized` suite, which makes the
  collision impossible rather than unlikely.
- **The retry had no pacing.** `.nothingLearned` invites a retry, and its
  commonest cause is a 429. `HostPacing` documents itself as the app's "whole
  answer to *how fast will you ask one host for things*, named once so that a
  second fetcher cannot answer it differently" — and this was a second fetcher
  answering it differently. The retry waits `HostPacing.betweenRequests` now.

## 2026-08-31 — The charge the Feed was supposed to be paying is not there (#60)

**Nothing was built.** #60 described a 60-130 ms main-actor charge on the first
Article after launch, and asked three questions. The phone answers all three.

**Measured** on the physical iPhone 14 Pro (A16, iOS 26.6.1), one sample per
process, the same harness and protocol as every simulator number in the ticket:
**80 samples, 0 above 10 ms, maximum 2.9 ms.** The whole range was 2.5-2.9 ms,
and the tightness is itself the finding — the simulator's steady state wanders
2.4-4.2 ms with 60-136 ms excursions, the A16's does not move.

The first 20 samples were not enough to say so. At the simulator's ~8% session
rate, 0/20 happens about one time in five by luck; 60 more were run for that
reason alone. **0/80 against an 8% rate is ~0.13%** — absent, rather than
unobserved.

**So there is nothing to fix**, and the ticket is closed as a simulator
artefact. The strictly supportable claim is "absent on the reference device at
iOS 26.6.1" — hardware and OS both differ from the simulator and this cannot
separate them. For the question the app cares about, whether the Feed hitches on
the phone this app targets, the distinction does not matter.

**Learned: the fix the ticket proposed does not work, and that was worth finding
out before the device run rather than after.** #60 suggested paying the charge
off the main actor while `ConceptIndex.prepared` is already there. That was
built — one throwaway embedding at the end of `SemanticLinker.meanings`, which
is `nonisolated async` and therefore already off the caller's actor — and a
simulator run still measured **124.8 ms on the main actor with it in place**.
One counterexample is enough. Reverted, and the avenue is recorded as closed.

**And no assertion was added, deliberately.** The ticket's third bullet asked
for one, on the grounds that nothing in the suite would notice this cost
doubling. It cannot be written: on the simulator the charge is intermittent at a
rate that drifted between ~40% and 0% inside an hour, so any tight main-actor
bound is a test that fails for reasons unrelated to whatever change is being
tested. On the device there is no charge to bound. A flaky assertion guarding a
cost that does not exist on real hardware is worse than no assertion at all.

**What the simulator investigation did pin down**, before the phone made it
moot: the charge is once per *process* rather than once per batch (eight
successive 600-name batches: round 0 elevated, rounds 1-7 flat at 2.0-2.1 ms);
it lands only ever on the first embedding, `second` and `third` measuring
2.0-2.6 ms on every one of ~200 runs; and it needs the map rather than the
batch — 6/32 through `ConceptIndex.prepared` over a store, against **0/24** for
a bare `SemanticLinker.meanings` over the same 600 names.

**One process habit worth keeping.** Five green runs early on nearly produced
the report "does not reproduce". It reproduces about one run in three, and the
five greens were luck. A performance claim measured once is not measured.

## 2026-08-27 — A Pack file tapped outside the app opens in it (#62)

**Built**
- **The fourth way to come by a Pack, decided first and built second.** ROADMAP
  item 16 had parked a "Pack marketplace" as a conversation before it was a
  ticket, blocked on who authored a Pack and what a generated one may claim.
  [ADR-0016](docs/adr/0016-packs-are-found-outside-the-app.md) settles it: Packs
  are listed in a **Directory** — a page outside the app — and the app is not
  told a Pack came from one. It cannot be. A file from a Directory and a file
  from a friend are the same bytes arriving the same way, so a fourth
  `PackOrigin` would be a claim about trust with nothing behind it, which is why
  ADR-0008 refused an authored `id` for the same reason. A Directory Pack is
  Imported. The glossary gained **Directory**; "marketplace" is now a word it
  avoids, because it carries a price the thing does not have.
- **`CFBundleDocumentTypes`, narrower than the picker on purpose.** `public.json`
  at `LSHandlerRank: Alternate` — TechPulse can open a Pack file and never claims
  to be the system's handler for JSON. The document picker takes `[.json, .data]`
  because "a Pack the reader was handed may carry any extension"; that is the
  reader saying *this file is my Pack*, where a document-type registration is the
  app volunteering for every file on the device. `public.data` there would put
  TechPulse in the Open In list for photos.
- **`AppLink`, and the guard that is the point of it.** The `techpulse://` tab
  allowlist had lived inside `RootTabView.onOpenURL` where nothing could reach
  it. It is a pure function now, and it answers `nil` for an `http(s)` URL:
  the read it would otherwise reach is `Data(contentsOf:)`, which fetches a web
  address *synchronously over the network*. Routing one to `.installPack` would
  have made the app download a Pack — a request PRIVACY.md does not list, and the
  one connection ADR-0016 says the app never makes. A test fails if anyone
  loosens `isFileURL`.
- **`PackImport`, so the file→Pack step has two callers and a test.** It was a
  `private` method on a `View`. The opened file goes through
  `PackLibraryView.importPack` rather than installing at the root, because that
  screen is what offers a Pack's suggested Sources — installing from `onOpenURL`
  would have skipped the offer entirely (ADR-0011) along with the rejection alert
  and the widget refresh.

**Verified** by the full unit suite — **507 tests in 49 suites, up from 498** —
and on the simulator, which is the only place the plist entry can be shown to
work at all. `simctl openurl` with a `file://` Marine Biology Pack: the app
routed to the Pack screen, installed, and presented the Source offer with
nothing subscribed. The container then read `activePackField => "Marine
Biology"`, `activePackOrigin => "imported"` — ADR-0016's central claim, observed
rather than asserted.

**Learned: the obvious cleanup would have deleted the reader's own documents.**
Without `LSSupportsOpeningDocumentsInPlace`, iOS *copies* an opened file into
`Documents/Inbox` and the app is meant to delete the copy — otherwise every file
ever opened accumulates somewhere invisible, un-deletable and backed up forever.
The one-line fix is `removeItem(at: url)` after the read. It is also a way to
destroy someone's file: the *other* caller of `load` is the document browser,
where the URL belongs to the reader's own storage, and deleting there would mean
the app destroyed a document because it read it. The deletion is gated on the URL
sitting inside our own Inbox, and there are two tests — one that the copy goes,
one that a file outside it survives. The second was green before the fix and
stayed green after, which is the only reason the first one is trustworthy.

**One thing fixed on reasoning, not on a reproduction.** A Pack opened before
onboarding finishes would install behind the `fullScreenCover`, and the Source
offer would be presented from a covered controller and dropped — SwiftUI does not
retry it. The file is held rather than handed over until `hasOnboarded`. I did
not drive that path on the simulator to watch it fail; the fix stands either way,
because installing behind a cover the reader cannot see through is wrong whether
or not the sheet survives.

## 2026-08-26 — The eight lookups were timing a charge that is not theirs (#59)

**Built**
- **A perf assertion that had been measuring the wrong thing.**
  `dedupeAtScaleIsPrompt` read 110 ms against a 100 ms bound, having been written
  at 19 ms. Neither explanation #59 offered was it: the machine had not drifted
  6x, and nothing had regressed in `findOrCreateConcept`, `ConceptIndex.match` or
  `SemanticLinker.distance`.
- **Timed one at a time, the eight lookups were 104, 14, 2.3, 2.3, 2.3, 2.3, 2.4,
  2.4 ms** — and a second eight on the same warm index cost 18.6 ms. The steady
  state was the 19 ms the comment recorded all along; the overage was a single
  charge landing on the first lookup and being billed to all eight.
- **Isolating each first touch after `prepared` returns** named it:
  `ConceptMatch.fold` 0.0 ms, `SemanticLinker.distance` 1.6 ms, `context.insert`
  0.1 ms, and **`SemanticLinker.embed` 86.3 ms**, after which the eight lookups
  took 18.0 ms. It is paid before the clock now, and named. The bound stays at
  0.1: the assertion sits on a measured 18 ms with the 5x headroom it was
  designed to have.
- **The `vDSP` path is intact**, since #59 asked — all 4,800 comparisons cost
  2.9 ms measured on their own. The second half of the test had not drifted.

**Verified** — isolated runs of the original repro went 5/5 green, against 1/3
before. Full bundle: 498 tests in 47 suites, green.

**Learned: a green test can be green for the wrong reason.** The assertion passed
behind the rest of the suite and failed when run alone, because an earlier
600-name batch elsewhere in the process had already paid the charge. A test whose
result depends on what ran before it in the same process is not measuring what
its name says.

**What this deliberately did not fix** is now #60: the first `SemanticLinker.embed`
after the map's own batch costs 60–130 ms where the next costs 2, it is not
per-thread (a fresh detached thread cost 6.3 ms), and on the analysis path that
charge lands on the main actor for the first Article after launch. What it
actually is belongs to `NLEmbedding` and is not established here.

## 2026-08-23 — A reader can generate the field they want a map of (#27)

**Built**
- **`PackGenerator` and `PackDraft`, the last thing ADR-0005's inventory still
  tracked.** ADR-0001's port list named "the draft and generator types"; #3, #4
  and #5 brought everything else across and nothing covered these, so epic #2 has
  promised a reader who "picks a field, **or generates one**" since June with no
  way to generate one. The port is closed in both senses now.
- **Model output is never trusted, and the sanitizer is the feature.** A model
  asked for fifty Concepts hands back duplicates, Concepts that depend on
  themselves, Dependencies on Concepts it never emitted, cycles, and a specialty
  Cluster missing from its own list. `sanitize` mends each of those and
  `PackValidator` — the same code an imported Pack faces — has the last word.
  Where there is a choice it mends rather than refuses: a cycle costs one
  Concept its Dependencies, because a flat Concept is a worse map and a far
  better outcome than "generation failed" over an edge the reader cannot see.
- **The one agreement that had already broken, held by a test now.** #22 made the
  validator reject Concept names differing only in case. `sanitize` had folded
  case since CareerPulse and happened to agree; nothing held them together, so
  the *next* rule would not have been noticed. It is a table test over five
  hostile replies now — whatever goes in, what comes out validates.
- **And the same rule found a real defect in the ported code.**
  `PackDraft.renameConcept`'s guard compared the new name exactly, so renaming
  "RAG" to "vector database" beside "Vector Database" produced a draft that would
  not install. True in CareerPulse, false here since #22. A port is not finished
  when it compiles.
- **Three tiers, and the third one talks.** On-device (staged, a Cluster at a
  time — the small model does better in steps), else the reader's own Claude key,
  else a reason on screen. `PackGenerator.Tier` is deliberately not `ExplainTier`
  — Explain's third tier says nothing, and a reader who tapped Generate asked a
  question — but *which* tier a device reaches is one policy, so a test holds the
  two enums to the same answer for all four inputs rather than a comment asking
  the next reader to remember.
- **The reader gets the last word before anything is installed.** `sanitize` can
  only mend what the validator would refuse; it cannot tell a Concept that
  belongs in the field from one the model invented. So the draft is reviewed —
  grouped by Cluster, swipe to drop, tap to rename, with `PackDraft` keeping
  Dependencies and Stages in step so the thing being reviewed stays installable.
  Installing itself stays in `PackLibraryView`, so a generated Pack gets the same
  Source offer and the same widget refresh an imported one does.
- **The generator asks no host anything.** The ported version probed its
  suggested Sources itself. #58 has since put that question where every
  suggestion meets it — the moment the reader accepts one — and a second copy
  here would spend a host's patience on suggestions nobody ticked. The on-device
  path suggests nothing at all: a small model asked for feed URLs invents
  plausible ones, and an invented URL costs the reader a decision about a Source
  that never existed.
- **`PRIVACY.md` gained the paragraph its closing note promised**, and the note
  went. The opt-in path sends **the field name the reader typed** and a fixed
  instruction, and nothing else — no Concepts, no Mastery, no Sources, no
  passage of anything read. That is a test (`remotePrompt` is pure) rather than a
  sentence, which is #29's whole lesson. **Egress gains no entry**: generation's
  opt-in path *is* the fifth one. A feature can widen what an entry carries
  without lengthening the list, and `README.md` and `ROADMAP.md`'s standing
  constraints say so alongside the file.

**Verified** by the full unit suite — 498 tests in 47 suites, up from 471 — and
all twelve UI journeys. Three rules that carry the design were mutation-checked:
comparing rename targets exactly again turns "rename onto a case variant is a
no-op" red, dropping the case-folded dedupe fails the sanitizer table, and
removing the suggested-source cap fails it in five different ways at once.

**The journey needed a seam, and it is the reply rather than the pipeline.** A
simulator reports Apple Intelligence *available* and then has no model assets
behind it, so every real generation there ends on the reason screen — which is
worth exactly one screenshot (`13f-generation-answered`, asserting only that
Generate always answers, because which of the three answers depends on which
machine the suite runs on) and is not the feature. `-uitest-canned-generation`
stands in the model's **reply**; `parseRemoteJSON`, `sanitize` and
`PackValidator` all really run over it.

The first version of that stand-in also made `PackGenerator.tier` report the
opt-in path, so the button would enable — and the review caught what that cost:
the screen then said "your own Claude key designs this map" on a device with no
key, and the journey's own screenshot certified a screen no reader in that state
could see. **What the device *is* is never stood in.** `tier` answers honestly
now and the stand-in says whatever line that tier would have said. The price is
that this journey needs a device reaching some tier at all; on one that reaches
none, Generate stays refused and the journey fails saying so, which is the loud
failure rather than the quiet one. The canned reply is deliberately as dirty
as a real one, and `UITestLaunchTests` holds it to being both dirty and mendable
— a fixture quietly cleaned up would walk the journey past the code the feature
is mostly made of and still be green, which is #30's failure wearing a different
hat.

**Learned: a wait that is satisfied by the wrong thing is not a wait.**
`testPackSelectionJourney` failed once in the full run and passed alone. It taps
Add, waits for `"Security Engineering"`, then taps the navigation bar's first
button to go back — but that label is *also* the built-in row's own, sitting in
the library behind the still-open sheet, so the wait was already satisfied and
the tap landed on "Not now". Latent since #58 made answering an offer a network
call; adding a second sheet to that screen was enough to surface it. The fix is
one `waitUntilGone`. The lesson is the one #48 and #53 keep teaching from a new
angle: a journey's wait has to name a condition only the state it is waiting for
can satisfy.

---

## 2026-08-23 — A suggested Source is asked whether it is a feed (#58)

**Built**
- **`FeedDiscovery`, ported from CareerPulse for its shape and none of its
  parts.** #20 answered "may this suggestion become a Source" statically — is it
  a URL, is it https — and asked the host nothing, so a Pack suggesting a 404 or
  a homepage was subscribed exactly like a working feed. Answering an offer now
  asks each ticked suggestion, and does not subscribe what answers with
  something else.
- **Three verdicts, and the third is the point.** A refusal is not a verdict
  about the URL: reddit 429s a feed that is unquestionably a feed (ADR-0003), and
  refusing to subscribe on that basis would cost the reader a Source because a
  host was busy for a second. Only a host that *answered*, with something that is
  not a feed, has said anything. `couldNotTell` is subscribed, and if the trouble
  persists the Source says so on its own row — which is what #14 built yesterday.
- **What the app turns away is not what the reader declined.** The reader ticked
  it; it is the app that could not use it. Recording it as a decline would bury
  it close to permanently under ADR-0011's rule, so it stays in the standing
  offer and the sheet says why rather than dismissing over it.
- **Being a feed is a property of the document, not of how much is in it.**
  `RSSParser` grew `read` alongside `parse` — same parse, one more fact: whether
  the *root* element was `<rss>`, `<feed>` or RDF. Judging by "has at least one
  item" would have turned away a brand-new feed, which is exactly the Source a
  Pack is most likely to be recommending early. Yesterday's `SourceFailure.empty`
  makes the same distinction from the other side.
- **The pacing moved to where its number already lives.** `HostPacing.askInTurn`
  is what `FeedSyncService.fetchInTurn` was: group by host, groups concurrent,
  one at a time within a group. Probing 30 suggestions at once would have been a
  new unpaced fan-out in an app that spent #44 removing one. Every request handed
  in is sent — refusing http stays at the caller, which is also what keeps the
  pause a property of requests rather than list positions.
- **One fetch, not a fourth copy of one.** The ported original carried its own
  User-Agent, its own 5 MB check (`<`, not `<=`) and its own acceptance of
  `http`. All three are questions this app answers once — `FeedSyncService.fetch`
  is now shared, with the timeout as its one parameter, because a sync runs
  unwatched and a reader holding a sheet open does not.

**Verified** by the full unit suite — 467 tests in 43 suites, up from 453 — with
fourteen new ones against `StubTransport` and no network. The two rules that
carry the design were mutation-checked: never refusing anything fails "a
suggestion that answers with a page instead of a feed is not subscribed", and
refusing anything not confirmed a feed fails "a throttled suggestion is still
subscribed". `SourceAcquisitionTests` had to start serving its own suggestions —
answering an offer is a network call now, and `feed-0.test` was about to become a
real DNS lookup. All ten UI journeys pass, including the standing-offer one,
which now runs the probe against live hosts.

**Learned: the seam was the work, and the port was twenty lines.** #27 read like
three ports of similar size. `FeedDiscovery` itself collapsed to six lines once
the fetch it needed already existed; what took the session was deciding *where*
the probe attaches, given that `PackSourceOffer.pending` is called from a SwiftUI
body on every toggle. Asking at accept rather than at offer is what makes it one
burst on an explicit action instead of a burst on a screen the reader is looking
at — and it is the reason the reader waits a moment on Add, which is a cost worth
naming rather than hiding.

**One exposure worth writing down.** `testStandingSourceOfferJourney` taps Add
and then asserts an accepted Source reached Settings, so it now depends on real
hosts. It is safe in the direction that matters — offline, every probe is
`couldNotTell` and everything is still subscribed — but a host answering 200 with
a landing page would fail it. Left as is rather than stubbed, because the journey
already syncs for real; if it flakes, that is the first thing to look at.

---

## 2026-08-23 — A Source that is being throttled says so (#14)

**Built**
- **Every fetch writes what it was, on the Source it was for.** `syncAll`
  discarded failures with `try?` and returned `Data?`, so a Source that 429ed,
  timed out, or answered over the response limit contributed nothing and said
  nothing — indistinguishable, from the reader's side, from a quiet week. The
  fetch returns an outcome now, and the Source carries a `SourceFailure` when
  the outcome was one. ADR-0003's consequence records it: the pacing half was
  #44, this is the half that tells anyone.
- **Two records, not one, and never both.** `lastFetched` is when the Source
  last *worked* and a failure leaves it alone; `lastFailure` is what is wrong
  with it *now* and a success clears it. Both `nil` is the third state — never
  tried — which one field could not have told apart from working, and which a
  Settings row must not accuse of anything.
- **`SourceHealth` derives what a row says and stores none of it.** What the
  last fetch did and what is cached under the Source's name are both already in
  the store; a third copy would only be something to keep in step. Batched for
  the screen, so the Articles are tallied once rather than once per row.
- **A 200 carrying nothing is not an answer.** ADR-0003's finding is two
  failures and the second nearly got away: reddit returned **429 and then zero
  bytes**, and a zero-byte 200 passes every question `ResponseLimit` asks. It
  would have dated `lastFetched` and read as a quiet week, which is the exact
  confusion this issue exists to end. Judged at the feed fetch rather than at
  the shared cap, because "zero bytes is not a feed" is a fact about feeds and
  the other two fetchers behind that cap are not fetching one.
- **The Kaggle case, which nothing on the wire can see.** A Source that answers
  perfectly well and has published nothing since 2020 is `likelyDead` past six
  months (ROADMAP item 12's number). The hedge is the point — nothing separates
  a publisher that stopped from one between posts — so the row says the month it
  last heard anything and lets the reader judge.
- **What a Source publishes is recorded on the Source, not read off the cache.**
  The first version derived "newest item" from the cached Articles, and that
  flag deleted itself for exactly the Source it was written for: `prune` drops
  read Articles over 60 days old, and *every* Article a blog that died in 2020
  has to offer is over 60 days old. A reader who finished the last of Kaggle's
  posts turned its row back to healthy. `FeedSource.newestOffered` is written
  from the feed at sync, so the judgement survives the reader reading.
- **`ResponseLimit` answers with a verdict as well as a yes/no.** Recording
  *why* needs the difference between a refusal and an oversized reply, and
  `accepts` is now a wrapper over `verdict`, so there is still one reading of
  what makes a response acceptable. That is the property `PRIVACY.md`'s sentence
  about 5 MB rests on.
- **The http Source is a failure too.** It is never sent — Egress leaves over
  TLS only — so nothing on the wire can ever explain it, which is exactly why
  the record is written at the guard that turns it away. A sync cancelled
  mid-group writes nothing for the Sources it never reached: not asked is not
  refused, and an expiring background refresh must not fill Settings with
  failures it invented.

**Verified** by the full unit suite — 453 tests in 42 suites, up from 438 —
including twelve new ones at the feed-sync seam against `StubTransport`, written
red first: every one of them failed on `lastFailure == nil` before the recording
existed. All ten UI journeys still pass. A UI journey (`12-source-health.png`) photographs the two states a
reader is meant to see, and was mutation-checked — looking for "Likely undead"
fails it, so the assertion is reading the row and not the fixture. The journey's
Sources are planted with a recent `lastFetched`, which is also what stops the
Feed's launch sync going to the real network and overwriting the states the
journey came to photograph.

Two of the three fixes above came out of the review rather than the build: the
zero-byte case and the pruned-cache case were both *green* first time round, and
both were the issue's headline example. The tests that caught them are the ones
that name the real finding — "a Source answering 200 with nothing in it is not a
Source that answered" — rather than the ones that name the mechanism.

**Learned: "silently swallowed" was two different silences.** The obvious one is
the failure — a 429 that leaves nothing behind but the fact that it happened, so
if the attempt does not write it down, it is gone. The other one has no failure
in it at all: a Source that answers 200 with a feed whose newest entry is from
2020 is working exactly as designed, and only the *age of what it offers* can
say otherwise. One is a fact about a request and had to be recorded at the fetch;
the other is a fact about the cache and had to be derived from it. Trying to
give them one home would have meant either storing a verdict that goes stale, or
asking the network something only the store knows.

---

## 2026-08-22 — A suite that forgot a model type inherited its rows (#40)

**Built**
- **One `TestStore`, holding one in-memory container per suite and emptying it
  before each test.** Nine suites carried a near-identical `makeContext()` —
  fetch every model type, delete the rows, save, hand back the shared context —
  and they disagreed about which types they bothered to clear. The disagreement
  was silent: a suite that forgot a type passed on the previous test's rows
  rather than failing.
- **The model list is read back from `AppSchema` rather than written out
  again.** That is the list #21 was about — a hand-written one at a single call
  site migrated the store *down* to it and took the reader's installed Packs
  with it — and the tests then hand-wrote it fourteen more times. The clear
  walks `AppSchema.models` and opens each existential metatype far enough to
  build its `FetchDescriptor`, so a model added to the app is cleared by every
  suite without a test being edited. Row-by-row, not `delete(model:)`, so the
  Article↔Concept inverse still nullifies.
- **The process-global state a Pack install writes is cleared for every suite.**
  Installing remembers the Pack outside the store (`ActivePackIdentity`) and
  caches it in the process (`ActivePack`), so a suite clearing only rows starts
  on its predecessor's Pack. Two of the nine knew that; the rest did not, and
  which ones needed it was decided per suite by whoever wrote it — the "stays
  true by everyone remembering it" that #36 folded away for the URLProtocol
  stubs.
- **Fourteen suites, not the nine the ticket counted.** Nine was the number of
  copies *named* `makeContext`. Five more carried the same shape under
  `freshContext`, inside `makeMap`, or inline in a test body, and
  `WeeklyLearningIntentTests` shared a store and cleared nothing at all, staying
  honest only by never reusing a date across two tests.
- **What is genuinely one suite's stays in that suite**: the `builtinPackVersion`
  stamp in `PackMigrationTests`, `PackSourceOffer.forgetDeclined()` in
  `SourceAcquisitionTests` — a decline is written by a reader refusing an offer,
  not by an install — and Feed sync's stub routes.
- **`TestStoreTests` asserts the fixture** the other suites read their own
  assertions against. In `Tests/UnitTests` rather than `Tests/Support`, because
  `project.yml` compiles `Support` into the UI-test bundle too; the placement
  #36 settled.

Verified by the full unit suite: 436 tests in 41 suites before, 438 in 42 after,
passing on three consecutive runs, and the UI-test target still builds. No suite
turned out to be leaning on rows it inherited, which the ticket asked to be
found rather than hidden — so the answer is that there was nothing to find. The
two new tests were mutation-checked rather than trusted: dropping one model from
the clear fails the row test, and leaving the two Pack globals set fails the
other.

**Learned: the ticket counted a spelling, and the hazard was in the shape.**
Nine `makeContext` bodies was an exact count of one name. The same fetch-delete-
save shape was living under five other names, and both review axes found them
independently — which is what turned a nine-suite change into a fourteen-suite
one. The grep that would have found them up front is for the shape (a
`FetchDescriptor` and a `delete` inside a fixture) rather than for the helper's
name. Worth doing on the next fold-away, because the copies that got renamed are
exactly the ones a survey by name misses.

**Learned: the suite that produced the leak was not among the nine.**
`SeededReadingTests` installs a Pack — so it writes both globals — and cleared
neither. Every suite the ticket named was a *consumer* defending itself against
state someone else wrote, which is why the two that knew to clear looked like
careful outliers rather than like the rule. A fixture that clears at the start
of each test makes the producer/consumer distinction stop mattering, which is
the part worth keeping: the container can be per-suite, but these two are one
per process by definition, so clearing them for every suite is clearing them
under the suites running alongside. What makes that safe is not the clearing but
who reads them — only `ActivePack.inUse` reads the cache, and the two tests that
do are synchronous `@MainActor` bodies that reach their assertion without ever
yielding the actor.

---

## 2026-08-22 — A wait is handed what a control said, not the control (#53)

**Built**
- **`journey.waitUntil` takes the element as a parameter and hands the condition
  an `ElementState?`.** #48 closed three call sites that were reading a control
  twice; it closed nothing structurally, because `find.label` still compiled and
  the next wait anyone wrote was one keystroke from the same thrown query. The
  condition is now given one reading — `label`, `isEnabled`, `isSelected`, taken
  in a single snapshot — and holds no element to ask a second question of.
- **Existence is the optional, not a field.** The ticket sketched `exists` as a
  third attribute; a control that has gone has no snapshot to report, so `nil`
  carries that meaning already, in the one place a condition can still see it.
  `waitUntilGone` is now one line of the new wait: `{ $0 == nil }`.
- **The raw `() -> Bool` wait is gone, which is what makes this a seam rather
  than a helper.** Every condition in the journeys turned out to be about
  exactly one control, so nothing needed the old form — and with it deleted
  there is nowhere left to write the two-query shape. `becomesTrue` went the
  same way, replaced by `appears(_:within:)` for the four soft existence checks
  that used it. `Journey`'s own `poll` stays private.
- **Thirteen call sites converted**, nine of which read an attribute: four tab
  `isSelected` waits, the "I know this" and quiz `isEnabled` waits, the two
  find-articles label reads and the quiz's. The feed's sync-banner wait turned
  out to be a `waitUntilGone` wearing a closure.

- **Three assertions outside a wait converted too.** `continueButton.isEnabled`,
  `know.isEnabled` and `start.isEnabled` each read a property of a control the
  journey had merely waited for, so a control that went in between made them
  *throw* rather than fail — the same reading-as-broken-rather-than-false shape,
  outside the seam that now prevents it. They go through `Journey.state(of:)`.
  What is left is two `isHittable` reads, which nothing can fold: XCUITest does
  not carry hittability on a snapshot, so it cannot be read in the same query as
  the rest and would be a second round trip wearing `ElementState`'s clothes.
  It is off the type by design, and polled inside `Journey.tap`.
- **`waitUntilGone` asks the element, not the snapshot** — caught in review, and
  the one real bug this change introduced. Rewriting it as `{ $0 == nil }` on
  the new wait was tidy and wrong: `try?` swallows *every* snapshot failure, not
  just "no matches", so an app too busy to answer would have read as *dismissed*
  and passed. An assertion that passes when something is gone must not pass on
  silence. Presence now goes through one private `waitForPresence`, which asks
  `exists` — a query that answers false rather than failing, so it tells absence
  from silence — and `waitUntilGone`, `appears` and `tap` all share it.

**Verified** The read tests grew from two to four and run in 21 s: the read that
used to throw, the read that holds it to answering honestly for a control that
is there, and now both halves of the wait — that a vanished control arrives as
`nil` and a present one arrives with its attributes. Then the full suite: 436
unit tests in 23 s, and all five journeys. The tab waits were the conversion
worth doubting, since `isSelected` had only ever been read off the element — the
dismissal guard was run on its own first to settle that a snapshot reports it
the same way.

`testCoreJourney` also **priced the bug the review caught**. With `waitUntilGone`
polling a snapshot it ran 135.1 s and then 134.9 s alone, against the 120.9 –
124.2 s #48 recorded on this machine; with it back on `exists` it is 123.7 s.
A snapshot is a materially heavier query than `exists`, and eight dismissal
waits polling one every 200 ms cost about eleven seconds a run. That was visible
as a number before it was understood as a defect, and it was read as network
variance in the arXiv step — worth remembering, because the honest fix and the
faster run turned out to be the same edit.

**Learned: "51 closures, 8 of them reading properties" was the wrong count to
design against.** The number that mattered was that **every** condition in the
journeys was about a single control — which is what let the raw form be deleted
rather than merely discouraged. That was not knowable from the ticket, and it is
the whole difference between this and the lint alternative it weighed: a lint
catches the two-query shape where it looks for it, whereas a wait that never
offered the shape catches it everywhere, including in the code nobody has
written yet. The lint was never prototyped, and did not need to be: the survey
is what made the structural close free, and a lint would have cost a tool, a
config and a rule that only ever catches the spellings it was taught. Worth
checking for on the next deepening — the cheap structural close is often hiding
in a call-site survey the ticket did not do.

**Learned: the tidy rewrite is where the bug went.** Every converted condition
was semantically checked and correct. The defect was in the one call the ticket
never mentioned — `waitUntilGone`, rewritten on the new seam because it *could*
be, which quietly swapped a question that answers false for one that can fail
silently. Both review axes found it independently, which is the argument for
running them: it was invisible from inside the change, where the line reads as
the seam finally paying off.

---

## 2026-08-22 — The bound on pre-ticking made silence mean no (#20, follow-up)

**Built**
- **An unticked box is an answer only where the box arrived ticked.** #20 stopped
  pre-ticking offers past `PackSourceOffer.preCheckedUpTo` and did not touch the
  Add button, which records every unticked suggestion as declined. Those two are
  only compatible while the sheet arrives pre-ticked — ADR-0011 says so in as
  many words, and the premise is exactly what #20 removed. So a reader who ticked
  three of thirty-one silently declined the other twenty-eight, close to
  permanently, on a list they were never shown as ticked. `PackSourceOffer.accept`
  now records declines only when `opensTicked` was true; otherwise the leftovers
  stay in the standing offer, which is what unanswered is for. "Not now" still
  refuses the lot.
- **The consent policy moved off the View.** `preCheckedUpTo`, `opensTicked`,
  `preChecked` and the new `accept` all sit on `PackSourceOffer`, whose header
  already claimed that ground — "what is worth offering, what happens once the
  reader says yes, and what happens once they say no". Subscribing and recording
  a refusal are one call now, so no caller can apply half the rule.
- **ADR-0011's consequence amended in place, with a correction note.** It read
  "An unchecked box counts as an answer, **in both flows**" — an absolute that
  stopped being true. `docs/agents/domain.md` warns about exactly this: "'No X'
  is the sentence that gets restated without its exception."
- **The ADR-0009 derivation was wrong and is gone.** `maxSuggestedSources`
  claimed to be 30 "because that is `FeedSyncService.dailyIntakeLimit`". ADR-0009
  says the opposite — "round-robin needs no per-Source constant, so nothing here
  binds to how many Sources a Pack ships" — and calls that cap a habit decision
  free to move for habit reasons. The number stands on its own footing: twice the
  largest list the app itself ships. The agreement is now named as a coincidence.
- **The fan-out test could not fail.** It asserted `peakConcurrency <= 30` over
  thirty Sources on thirty hosts, which arithmetic guarantees; it would have
  passed against any implementation, and against a cap of 500. Replaced with
  thirty Sources over *ten* hosts asserting peak ≤ 10 — the property #44 actually
  established, and one that breaks when grouping does.

**Verified** 436 unit tests and both offer-sheet journeys. Both new claims were
checked by breaking the thing they protect: grouping by URL instead of host takes
the fan-out test to `peakConcurrency → 30` against a bound of 10, and restoring
the unconditional `recordDeclined` fails the consent test with fifteen Sources
buried. The old fan-out assertion passes under the first of those, which is the
point.

**Learned: a two-axis review earns its keep on the axis you think you own.**
This was self-review-proof territory — I had written the pre-check threshold,
tested it, and described it in a commit message and an issue comment as the
careful half of the change. The Standards agent found it by reading ADR-0011's
consequence against the diff, which is the one thing a self-review cannot do,
because the author already believes the ADR says what they remember it saying.
The Spec agent independently flagged the tautological test. Neither finding was
about the cap the ticket asked for; both were about what the change quietly
assumed.

**Learned: bounding consent is not the same as withholding it.** The fix for
"one tap subscribes thirty" was to stop pre-ticking, and pre-ticking turned out
to be load-bearing for a rule two files away. Removing a default is never only
removing a default — something downstream was reading it as a signal.

---

## 2026-08-22 — An imported Pack can suggest unlimited Sources (#20)

**Built**
- **`PackFile.maxSuggestedSources`, 30, checked by `PackValidator`.** The
  validator already bounded a Pack's Concepts (120), Clusters (10) and
  Dependencies per Concept (8), and put no bound at all on `suggestedSources`.
  An import is a file from outside the app, so the format is where it is told
  no: a Pack carrying 500 suggestions is now rejected as
  `tooManySuggestedSources`, in the same voice as the other thirteen reasons.
- **Thirty because that is the whole day's reading.** `FeedSyncService`
  shares `dailyIntakeLimit` — 30 articles — round-robin between the Sources the
  reader has (ADR-0009), so a Pack suggesting more Sources than the day has
  articles is suggesting Sources that cannot all be heard even once. The
  built-in Packs suggest 14 and 13, so this is a bound on the absurd rather
  than a budget an author works inside. The number is *not* read from
  `FeedSyncService`: the validator is pure by construction, with no store, no
  network and no main actor in reach. The reasoning is what the two share.
- **Rejected before the record, not at the sheet.** Capping at the offer would
  have been too late — reaching the sheet at all means the suggestions are
  already on the installed record, and `PackSourceOffer.standing` would raise
  them at every launch from then on (#47). The guard sits beside the Cluster
  count, so an over-cap Pack changes nothing about the map.
- **Pre-checking is bounded too — `PackSourceOfferView.preCheckedUpTo`, 15.**
  The sheet opened with every suggestion ticked, whatever the length, so "Add
  500" was one tap. Pre-checking is consent by default and is honest only while
  the reader can see what they are agreeing to. All-or-nothing rather than the
  first fifteen: which suggestions a Pack listed first is the author's
  ordering, not a ranking the app may read as consent.

**Verified** 433 unit tests, ten new, plus `testPackSelectionJourney` and
`testStandingSourceOfferJourney` — both tap "Add" without ticking anything, so
both would have failed had the threshold landed under the built-ins' 14. The
fan-out is asserted at the worst case the cap allows: thirty Sources, each on a
host of its own so `HostPacing` helps as little as it ever can, and
`StubTransport.peakConcurrency(among:)` gained a list-taking overload to ask
about thirty hosts at once.

**Learned: the issue's own diagnosis was one commit stale.** It described
`syncAll` as adding "one task per source to an unbounded `withTaskGroup`". That
was true when it was filed; #44 had since regrouped the fan-out by host, so it
is one task per *host*. The bug survived the correction — 500 suggestions still
buy up to 500 hosts — but the fix landed as a cap on the format rather than a
limiter on the task group, because the number of requests a sync opens is
bounded by how many Sources a reader can end up with, and that is a question
about what a Pack may ask for.

**Learned: a threshold set from the shipped Packs has to keep holding them.**
`preCheckedUpTo` is 15 because the built-ins suggest 14 and 13 — the largest
list the app itself vouches for. That makes the number quietly load-bearing for
two UI journeys, which tap Add on a sheet they never ticked. So it is pinned by
a test that walks `BuiltinPacks.all` and asserts each one's offer still opens
ticked: a built-in that grows past the threshold now fails in a second rather
than in a journey.

---

## 2026-08-22 — A Source is offered, not delivered (#47)

**Built**
- **`SeedData.defaultSources` is gone, and with it the second list.** The
  flagship's Sources lived in `ai-engineer.json` *and* in a compiled array, and
  only the array reached anybody: the offer fires when a reader installs a Pack
  from the library by hand, not on the launch-time reinstall a
  `builtinPackVersion` bump triggers. #46 had to add its Source to both. Now
  suggestions are read off `ActivePack.inUse.suggestedSources` — the installed
  record — so there is one list, and the Pack file owns it.
- **Launch stopped subscribing.** `seedIfNeeded` used to insert any default the
  store lacked, on every launch, "so app updates deliver new feeds to existing
  installs". It cost consent twice over: the Source arrived unasked, *and*
  because `PackSourceOffer.pending` filters out what is already subscribed, its
  arrival suppressed the offer for it permanently. The gap closed itself.
  `acquireSourcesIfNeeded` now subscribes only on a store with nothing to read
  at all.
- **A standing offer, in Settings.** Everything after the first launch arrives
  as `PackSourceOffer.standing` — suggestions neither subscribed nor turned
  down — surfaced as a row that opens the `PackSourceOfferView` the library
  already used. Declines are recorded in `UserDefaults`, next to
  `ActivePackIdentity`, because a decline is about what the reader was *asked*,
  not about what their map holds.
- **The seeder reads the Pack the reader is on.** It never did: `defaultSources`
  was the AI list unconditionally, so a Security Engineering reader received
  arXiv cs.AI, OpenAI News and r/kaggle. That meant reordering `seedIfNeeded` —
  `ensureBuiltinInstalled` settles which Pack is active, so acquiring Sources
  has to run after it, not before.
- **`KnowledgePack.suggestedSources` keeps the pin and delivers nothing.** The
  compiled list survives beside `concepts` and `stages` as the fixture
  `BuiltinPacksTests` compares the Pack file against. What made #46 subtle was
  not the duplication — it was that one copy was also the delivery path.

- **A decline had to be forgettable by a store wipe.** `UITestSupport.resetStore`
  promises a wipe leaves "exactly as a fresh install ... remembers nothing
  anywhere", and keeps a list of the `UserDefaults` keys a store wipe cannot
  reach. `declinedSourceSuggestions` is exactly such a key and was missing from
  it, so a journey that declined an offer would have poisoned the next one's
  fresh install. Found by the standards review, not by a failing test — which is
  the point of that list existing.

**Verified** 423 unit tests, twelve new, and all seven UI journeys — including
`testStandingSourceOfferJourney`, added because the Settings row is the *only*
surface the offer has, and it had none. It leaves the offer unanswered by
dismissing the sheet rather than tapping either button, which is the one state
that puts a suggestion in neither list; run four times for the swipe. The two
consent tests were checked against the old behaviour by restoring the
unconditional insert: both fail, and the pack-switch test reports a reader
holding all 27 Sources from both Packs.

**Learned: the offer was already correct, and was being outvoted.**
`PackSourceOffer` said "Nothing is subscribed until you say so" and meant it;
`PackInstaller` subscribed to nothing on purpose. Neither was wrong. The
mechanism that actually reached readers was a third one that predated both and
had never been reconciled with them — and the tell was in the tests, where
`voteRankedSourceIsSeeded` existed only to assert that a Source was in *the
other* list. A test whose reason for existing is that two lists must agree is a
question about which one is real.

**Learned: the first-launch exception wanted to be measured before the sweep.**
Retiring a dead Source and deciding "has this reader had a first launch" are one
line apart, and counting what is *left* after the sweep quietly reopened the
first launch for a store the sweep had emptied — re-subscribing fourteen Sources
to a reader who was never offered them, the exact behaviour being removed. The
spec review caught it against the ADR's own consequences. Counting before the
sweep is both simpler and right.

---

## 2026-08-22 — The journey read a button that had already gone (#48)

**Built**
- **`Journey.label(of:)` — one snapshot, so "not there" is a value.**
  `testCoreJourney` failed about one run in two, always at the topic-search
  step, always with `Failed to get matching snapshot: No matches found…`. Not an
  assertion: a *thrown query*, which is why it read as a broken journey rather
  than a failing one and got shrugged at for as long as it did.
- **The cause is that `exists` and `label` are two round trips to a live app.**
  `!find.exists || find.label.contains("Added")` short-circuits, so `find.label`
  runs only when `find.exists` just returned true — and the find-articles button
  is removed the moment its Concept reaches three Articles, which is exactly
  what the search that step just triggered is trying to make happen. Between the
  two queries the button can go, and the second one has nothing to resolve.
- **Three sites, not one.** The ticket named the poll condition. The line
  *after* it does the same thing outside the poll, so it had no retry at all,
  and the quiz step does it a third time. All three now read through the helper.

**How it was found**

A probe, before any theory: a UI test reading `.label` on a query that matches
nothing. It reproduced the ticket's exact error in **6.9 seconds,
deterministically** — against a journey that takes two minutes and fails half
the time. Everything after that was mechanical. The probe also settled two facts
the ticket did not state: `.label` **throws** rather than returning `""`, and
`try? element.snapshot()` **is** catchable, which is not obvious given how much
XCUITest reports outside the Swift error channel.

**Verified** The regression pair runs in 12 s — one for the read that used to
throw, one holding the helper to returning a real label for a control that is
there, because a helper that answered nil for everything would make every wait
built on it return true immediately and turn all four journeys silently green.
Then `testCoreJourney` three consecutive times on the full UI suite: 122.9 s,
124.2 s, 120.9 s, all passing. Worth stating plainly — at the observed failure
rate, three passes in a row happen by luck about one time in eight. The
deterministic pair is the proof; the three runs are corroboration.

**Learned: the fix closes three call sites, not the hole.** `find.label` still
compiles and still throws. `journey.waitUntil` takes `() -> Bool` and the caller
closes over raw `XCUIElement`s — 51 such closures in the journeys, 8 of them
reading element properties — so every author has to independently know the app
may change between two reads. `Journey` owns polling, timeouts, screenshots and
the ledger, then hands the hardest part back as a raw handle. Written up as a
deepening opportunity rather than left in this entry.

## 2026-08-22 — Two taps on one chip made two Concepts (#42, found reviewing #50)

**Built**
- **`HotTopics.adopt` reads the map again on the far side of its suspension.**
  #42 made `adopt` `async` so the de-duplication index could be built off the
  main actor. What that added was a window: the pass fetches every Concept,
  awaits `ConceptIndex.prepared`, and only then matches. The chip that started
  it is still on screen for the whole of that await — two seconds on a large
  map — so a second tap starts a second pass that reads the same map, before
  either has written to it. Both missed, and both created. The synchronous
  version could not do this.
- **Reconciled through `insert`, not by rebuilding.** After the await, the store
  is fetched again and anything that arrived meanwhile is inserted into the
  index — the same seam a Concept created part way through an analysis batch
  goes through. Rebuilding the index would have paid the embedding twice.
  `isNewlyCreated` is asked against the settled map rather than the one the pass
  started from, so a Concept another pass just created is not set back to unlit
  by this one.
- **`ConceptIndex.insert`'s doc comment said this could not happen.** "Never has
  anything to overwrite: a Concept only reaches `insert` because `match` found
  nothing" was true of the analysis path and of nothing else. It now names the
  two callers outside it — a name folding to the empty key, which `match` skips,
  and this reconciliation.

**Verified** 410 unit tests, one new, and the four UI journeys.
`concurrentAdoptionsMakeOneConcept` starts two main-actor Tasks against one
term, which is what two taps make, and expects one Concept. It fails against the
code as #42 left it, which is the only reason to trust it.

**Learned** `acceptingTwiceIsIdempotent` already existed and covered the same
sentence in English — accepting twice makes one Concept — while testing the
sequential case, which was never the one at risk. Making a function `async` does
not change what its tests assert; it changes which orderings can reach it, and a
test written before the suspension existed cannot know about the ones it added.
Found by the spec axis of the review on #50, not by the suite.
## 2026-08-21 — The 🔥 lane stops embedding the map on the main actor (#49)

**Built**
- **`HotTopics.candidates` is `async`, and gets the map's meanings from
  `SemanticLinker.meanings`.** It judged whether a rising term was already on
  the map by meaning, and embedded every Concept name to do it — synchronously,
  on the main actor, from two places in `FeedView` that both hold it. That is
  #42's two seconds again, on the same screen, in the same `task`.
- **Why #42 did not already cover it.** The memo in `SemanticLinker.embed` is
  shared and keyed the same way both paths key it, so when analysis runs first
  the lane finds every vector already computed and costs nothing. But
  `analyzePending` early-returns when no Article is waiting for a summary —
  which is every launch where the reader is caught up — and `.onChange` never
  had analysis in front of it at all. The cost landed on the first rising term
  the map cannot name, which is the case the lane exists to catch.
- **One batch primitive, two callers.** `ConceptIndex.prepared`'s private
  `meanings` moved onto `SemanticLinker` as `meanings(of:using:)`, where it sits
  beside the `embed` it calls. `nonisolated async`, so calling it from the main
  actor leaves it, and it hands back a whole table — which is what lets both
  callers' rules stay synchronous: `ConceptIndex.match` has nowhere to await,
  and `candidates` weighs a lane against a map in one pass.
- **Spelling first, and it can end the whole thing.** The fold and the
  containment check run before the suspension, over names already in memory. A
  reader with nothing rising the map cannot name embeds nothing at all; what
  survives is embedded in the same batch as the map, so a lane costs one
  suspension however long it is.
- **The Feed awaits it in a cancellable `Task`.** `rising` stays synchronous, so
  the 🔥 filter has its vocabulary the moment the feed changes; the strip fills
  when the pass returns. It deliberately does not show the spelling pass's
  answer first and narrow it: suppression is the point of the offer, not a
  refinement of it, and the chips withdrawn would be exactly the duplicates
  `candidates` exists to keep off the screen. The offer already on screen stays
  standing meanwhile rather than being cleared — collapsing the strip on every
  sync would move the article list under the reader's thumb to say nothing.
- **Late assignment needed two cancellations, not one.** A new observation
  cancels the one in flight, so a sync landing mid-pass cannot be overwritten by
  an older one. Accepting a chip cancels it too: `adopt` drops the term from
  `candidates` by hand rather than recomputing — the comment there has always
  said `allConcepts` does not refresh in time — and a pass started before the
  adoption would land afterwards and put the chip back. Assigning synchronously
  used to make that ordering safe for free.

**Nothing caps the map size.** No count-based cut-off went in, here or anywhere
near it. Making the lane smaller to dodge the cost is the shape of #11's
500-Concept ceiling — switching the check off at the size where a reader has
most to gain from it.

**Verified** 411 unit tests; the full suite passes, and the four UI journeys
with it.
`HotCandidateTests.candidatesDoNotBlockTheMainActor` is the new one, at the seam
both Feed callers reach the check through: 600 Concepts with names unique to the
test so the launch-long memo is cold whichever order the suite runs in, the real
embedding, and main-actor time measured rather than wall clock. 57 ms held, of a
2.2 s pass, against 1.46 s held before; it carries an absolute bar as well as the
ratio, which is what bounds the arithmetic left on the main actor after the
embedding hops off — a distance per Concept per term, at 600 Concepts. Every other
assertion in `HotCandidateTests` is unchanged — the lane offers what it offered
and suppresses what it suppressed — and the eleven tests that called
`candidates` synchronously now await it.

**Learned: the heartbeat was not measuring the failure it was named for.**
`mainActorStall` — #42's harness, now shared out of `ConceptDedupeTests` into
`Tests/UnitTests/MainActorStall.swift` — started its heartbeat task and went
straight into the work. Work that never yields runs to completion before the
heartbeat's first beat, so it set its clock *after* the freeze and reported no
stall at all: the new test passed against the unfixed code, at 1.4 s of frozen
main actor. One `await Task.yield()` between starting the heartbeat and starting
the clock fixes it, and the same test then failed honestly. Both of #42's
measurements still pass under the stricter harness, which is the evidence that
what it claimed was true and only its proof was thin.

## 2026-08-21 — The de-duplication threshold is measured rather than guessed (#41)

**Built**
- **`ConceptIndex.sameIdeaDistance` is 0.50, calibrated.** It was 0.25, and
  0.25 admitted nothing: not a plural (`world model` ~ `world models`, 0.449),
  and not "LLM" ≈ "Large Language Models" (1.26), the pair
  `findOrCreateConcept`'s doc comment advertised from the day it was written.
  Matching by meaning was doing nothing matching by name did not already do,
  above the old 500-Concept ceiling and below it. The new number comes from
  every pair of the 120 Concept names the two built-in Packs contain — 7,140 of
  them — measured against restatements of those same names, and the table lives
  beside the constant rather than in a commit message.
- **Spelling is folded before meaning is asked**, reusing `ConceptMatch.fold` —
  the fold Explain has used since ADR-0007. One band cannot be reached by any
  threshold: a plural of a *one-word* name (`Benchmarks` ~ `Benchmark`, 0.67;
  `Guardrails` ~ `Guardrail`, 0.75) sits among the distinct pairs, because one
  word of a one-word name is the whole of its meaning. Spelling has those for
  nothing, and ADR-0007 had already left "widening dedupe" as a decision for
  someone with measurements. ADR-0010 takes it.
- **`HotTopics.candidates` folds too.** It asks the same question with the same
  constant, and without the fold it could offer "Benchmarks" to a map holding
  "Benchmark" — a chip that adds nothing when tapped, because `adopt` goes
  through `findOrCreateConcept` and merges straight back.

**What the measurement said**

Splitting the restatements by which half has to catch them is what set the
number. What is left for the distance:

| what is left for the distance to merge | measured |
| --- | --- |
| "&" spelled "and": `Identity & Access Management` | 0.24–0.30 |
| one letter of spelling: `Defence`, `Modelling`, `Quantisation` | 0.33–0.38 |
| an article in front: `The Transformer Architecture` | 0.392 |
| **nothing the fold does not already have** | **0.39–0.62** |
| closest two distinct names ship: `Vision Language Models` ~ `Reasoning Models` | 0.620 |
| `Batch Normalization` ~ `Layer Normalization` | 0.635 |
| `Supervised Learning` ~ `Unsupervised Learning` | 0.691 |

The ticket had five pairs and guessed the gap was 0.45–0.63; over 7,140 pairs
nothing distinct is below 0.620, and the fold takes everything between 0.39 and
0.57 — plurals and separators — whatever their distance. So 0.50 goes in the
middle of what is genuinely left: 0.11 above the widest restatement the distance
carries, 0.12 below the closest distinct pair. The first draft of this was 0.55,
which is the middle of the stretch with nothing measured in it at all; the
review pointed out that every restatement between 0.39 and 0.57 is one the fold
already has, so the extra 0.05 bought nothing measured and spent it on the side
where being wrong takes a reader's Mastery and history rather than their
tidiness.

**Verified** 409 unit tests, four new and one rewritten; the full suite passes,
and the four UI journeys with it. The tests over the real embedding are the
calibration kept runnable rather than written down twice:
`builtinPacksHoldNoPairInsideTheThreshold` measures every pair of names both
built-in Packs contain, on both halves of the match, so a Pack that adds a name
0.45 from one already there fails the suite instead of losing a reader's history
in the field; `realEmbeddingMergesRestatements` runs seventeen restatements
through `findOrCreateConcept` with the model that ships;
`theCalibrationTheThresholdCameFrom` pins the band and the limits; and
`realEmbeddingStillOffersWhatIsGenuinelyNew` covers the direction the widening
could have cost something — rising terms against the whole flagship Pack, still
offered. The tests that inject vectors decide nothing about where the threshold
sits: they are about what the index does — no ceiling, a Concept created part
way through a pass matchable by the end of it, which thread waits — and three of
their fixtures were renamed off "World Model" ~ "World Models" and "LLM" ~
"Large Language Models" so that neither the fold nor a documented impossibility
is standing in for the path they exist to test.

**What is still not caught, stated where the constant is** An abbreviation:
`rag` ~ `retrieval augmented generation` is 1.32, further apart than two
unrelated Concepts, so no threshold on a sentence embedding can have it. And one
letter inside a one-word name — `Quantisation` merges at 0.377, but
`Tokenisation` is 0.578 and folds differently.

## 2026-08-21 — Embedding a large map is no longer the Feed's problem (#42)

**Built**
- **`ConceptIndex.prepared`, an async factory that embeds the whole map off
  the main actor.** The first inexact de-duplication lookup used to embed every
  Concept name on the map inline — 2.1 s on a 600-Concept map, with no
  suspension point in it — and `analyzePending` is awaited from `FeedView.task`,
  so that was the Feed frozen for two seconds on the first Article after launch.
  The work is unchanged and unconditional: same names, same threshold, no
  count-based cut-off, because switching de-duplication off above 500 Concepts
  is exactly what #11 was. Only the thread moved.
- **`SemanticLinker.embed` is `nonisolated`**, which is what makes that
  possible. It was main-actor isolated only because its enclosing type is, and
  `NLEmbedding.vector(for:)` asks for no such thing. The memo and the model
  moved with it into a lock-guarded `VectorStore` — behind a lock rather than on
  an actor because both callers are real and neither can become the other:
  `ConceptIndex.match` is synchronous and has nowhere to await, and the batch
  must not be on the main actor. The lock is taken per name, so a synchronous
  caller arriving mid-batch waits for one name, not for six hundred.
- **`match` stays synchronous**, which is the point of handing back a whole
  table rather than making callers await a name at a time. `findOrCreateConcept`
  is called inside loops that already hold the main actor and none of them had
  to change shape. Names the map did not have — the incoming name of a lookup, a
  Concept created part way through the pass — are still embedded one at a time,
  so a twin arriving in the same pass as its original is still merged.
- **`SemanticLinker.distance` through `vDSP`.** With the embedding moved, what
  was left on the main actor was the scan: 600 comparisons per lookup, eight
  lookups per Article, and written out with `zip`/`reduce` that was still a
  second per Article in a debug build. Same arithmetic, 50× cheaper — measured
  down to 19 ms. A test pins it against the hand-written form over real Concept
  names, both for value and for which side of `sameIdeaDistance` each pair
  lands on, because that threshold was calibrated against the loop as written.
- **`HotTopics.adopt` and `IntelligenceService.apply` became async**, being the
  other two places that build an index. The Adopt chip does the same three
  things in the same order, now inside a `Task`; the offer that drew the chip
  has already embedded every name, so the pass finds the memo warm.
- **One spelling for an injected embedder**, `@Sendable (String) -> [Double]?`,
  across `ConceptIndex`, `SemanticLinker.link`, `HotTopics.candidates` and both
  `PackInstaller` entry points. Moving one of the six to `@Sendable` and leaving
  five behind would have left the same idea with two types.

**Verified** 405 unit tests, 4 new; all four UI journeys pass. Measured on a
600-Concept map with the real embedding: the map costs 1.2 s to embed and holds
the main actor for 47 ms of it; a full Article's eight lookups cost 19 ms; the
second index of a batch costs 3.7 ms. `dedupeAtScaleIsPrompt` — which recorded
this number under an assertion of "under three seconds", a freeze the test was
happy with — now asserts against what is left on the main actor. Its
merge-and-create siblings are untouched and pass unchanged.

**What the review changed** The spec axis caught that `HotTopics.candidates`
has the same shape and is not fixed: it embeds every map name lazily, on the
main actor, inside a view update, and `FeedView.task` calls it right after
`analyzePending` — which early-returns when nothing is pending, leaving the memo
cold. So on a launch with no unanalysed Articles the two seconds are still
there, one line further down the same `task`. Left for its own issue rather
than widened into here, but it is the reason this fix is not the whole of the
freeze.

It also caught that the main-actor test proved the claim at `ConceptIndex`
rather than at `analyzePending`, which is the seam the criterion names. There
is now a test at each: the heartbeat is shared, and the one over
`analyzePending` uses Concept names unique to itself so the launch-long memo is
cold whatever order the suite runs in. And it read `stall < 0.25` for what it
was — a quarter-second freeze the test would have licensed. The claim is the
ratio now, with the absolute bar kept only so a slow machine cannot pass on it.

The standards axis found an absolute in new prose, of the kind `docs/agents/domain.md`
warns about: "waits a few milliseconds, not the two seconds the batch takes" was
untrue for the first name of the launch, which holds the lock across the
several-MB model load. Named rather than glossed. It also read the Adopt button
right — dropping the chip before `adopt` returned was a behaviour change nobody
asked for, since a pass that declines to create leaves the offer gone and
nothing on the map.

**Learned** The fix depends on a language rule, not on anything this code says:
under Swift 6.0 a `nonisolated async` function runs on the generic executor.
Adopt `nonisolated(nonsending)` as the default and the batch quietly returns to
the caller's actor with #42 behind it. That is exactly why the test measures how
long the main actor went unserved rather than how long the build took — a
wall-clock test would pass just as happily with the freeze back.

---

## 2026-08-21 — The flagship gains one Source that is ordered by what people thought (#46)

**Built**
- **One vote-ranked Source**, `r/MachineLearning/top/.rss?t=week`, in the
  flagship's LLMs cluster. That is the entire feature: no field marks a Source
  as popularity-ranked, nothing in `HotTopics` changed, and no code path treats
  it differently from `KDnuggets`. Popularity ordering is a property of the URL
  the reader subscribed to (ADR-0003), so the 🔥 lane starts reflecting what
  practitioners are discussing without the app learning that popularity exists.
- **One, not several.** Every extra reddit.com Source multiplies the throttling
  #44 had to pace around — they share a host, so they share a queue. r/kaggle
  is untouched: it serves the Data Science Cluster chronologically, which is a
  different job.
- **Added to both lists that carry the flagship's Sources**, at the same index,
  because `BuiltinPacksTests` pins them in step. The Pack file is what a
  reader's installed record gets; `SeedData.defaultSources` is what actually
  reaches an existing install, since `seedIfNeeded` runs on every launch and
  inserts defaults that are missing. Pack-file-only would have been inert — the
  Source offer fires when a reader *installs a Pack from the library*, not on
  the launch-time reinstall a version bump triggers, so a reader who never
  opens the Pack library would never have been asked.
- **What that costs, said plainly.** Seeding subscribes rather than offers, so
  every existing reader gains this Source at next launch without being asked —
  including a reader on the Security Engineering Pack, and once subscribed the
  offer is suppressed for good, because `PackSourceOffer.pending` filters URLs
  already subscribed. That is not new behaviour: all thirteen AI defaults
  already reach every reader this way, whatever Pack they are on. It is the
  pre-existing update path being used for what it was built for, and it sits
  awkwardly beside the offer sheet's own promise that nothing is subscribed
  until you say so. Worth revisiting as its own issue rather than settled here.
- **`PackMigration.builtinPackVersion` 1 → 2**, which is the live lever
  (`KnowledgePack.packVersion` has been historical since Packs became data), so
  launch reinstalls the built-in Pack and the record's suggestions move on with
  the file.
- **No new line on the Egress list.** `PRIVACY.md`'s first entry is "the public
  RSS/Atom feeds of the Sources you enabled" — one more feed URL is not a new
  kind of traffic, which is the test of whether that list changed.

**Verified** 401 unit tests, 5 new; all four UI journeys pass. Three of the new
tests fail against the previous Pack file. The parity test between the compiled
defaults and the Pack file passes unchanged, which is what says the two lists
are still in step.

Also fixed a test written an hour earlier in #45 that was flaky rather than
wrong: it left one unit of the day's allowance for two Sources, so which of
them got it depended on the order SwiftData handed the Sources back. It now
leaves two, one turn each. It had passed on every run until this one.

**What the review changed** Both axes independently found the same two stale
documents, and they are the reason this entry has a version of the ADR rule in
it. `ADR-0003`'s second consequence — "a 'top this week' entry carrying a
six-day-old timestamp loses to same-day arXiv papers by construction" — was
true of the allocator #45 replaced and false the moment it landed, while
`SeedData` was busy citing that same ADR as the authority for adding the
Source. Amended in place, linking forward to ADR-0009. `ROADMAP.md` item 12
still listed "reserve a minimum slot per enabled source" as open work; ADR-0009
rejects that option by name, and the fairness half has now shipped as
round-robin.

The rest were smaller and all in new prose: "feed" used where **Source** was
meant, inside the very comment citing `CONTEXT.md`'s entry for it; "is six days
old" where the ADR says "up to six days"; a comment describing the rare branch
of a guard whose common case is a Source that never had a ration at all; and a
`SourceQueue` that had been called `Offering`, one word away from
`PackSourceOffer`, which means something else entirely. The spec axis also
caught that nothing asserted the Source reached `SeedData.defaultSources` — the
list that actually delivers it — only the Pack file, with the parity test
covering the gap by accident.

**Learned** "Add it to the Pack file" was the obvious reading and would have
shipped nothing. The Pack file is what a Pack *suggests*; the compiled defaults
are what an existing install actually receives — and the offer path that
bridges them only runs when a reader installs a Pack by hand. Three mechanisms
that all look like "the flagship's Sources" from a distance.

---

## 2026-08-21 — The day is shared between Sources, not won by whoever published this morning (#45)

**Built**
- **`syncAll` allocates the daily cap round-robin.** Each Source offers its
  own items and the cap is spent one item per Source per turn, until the day
  is gone or nobody has anything left. The pooled newest-first sort this
  replaces let three arXiv feeds offer `perFeedLimit` same-day items each and
  take the whole day between them; ADR-0009 has the reasoning and the rejected
  alternatives, including why reserving N slots per Source fails on arithmetic
  at 13 Sources and a cap of 30.
- **A Source's own order is left alone, and that is the load-bearing part.**
  Round-robin decides *how many* items a Source contributes, never *which*.
  Items are taken from the front of what the Source served, so a chronological
  feed gives its newest and a vote-ranked one gives its best, and the app never
  learns which kind it is holding.
- **ADR-0009's decision sentence was wrong and is corrected in place.** It said
  "each Source offers its own newest-first". Sorting a Source's own items by
  date reproduces that ADR's whole fault one level down: a "top this week"
  entry is up to six days old, so newest-first *inside* the Source hands over
  its newest items rather than its best ones, deleting the popularity ordering
  exactly as the global sort did. The rule that settles it was already in the
  ADR a paragraph earlier — *what a Source is ordered by is part of what you
  subscribed to*. Most feeds are newest-first anyway, which is why the wrong
  sentence read as harmless.
- **What a turn is, precisely.** A Source that cannot pay — its bootstrap
  ration spent and the day's allowance gone — is passed over without losing its
  place, rather than being treated as empty. An item whose guid is already
  cached is not something offered, so passing over it does not cost that Source
  its turn. And a Source that has run dry is skipped rather than ending the
  round, so one short feed cannot leave the day two-thirds unspent.

**Verified** 396 unit tests, 6 new. Four of the six fail against the pooled
sort: the quiet Source gets nothing beside a firehose, a six-day-old item never
lands, and the vote-ranked shape hands over its newest two entries instead of
its first two. The remaining two are guards on the loop rather than on the old
fault — the cap spent exactly and fully, and a Source running dry not stopping
the round. The cap is exercised by pre-caching articles to spend the day, never
by overriding `dailyIntakeLimit`.

**Learned** An ADR can be right about the decision and wrong about the
mechanism in the same sentence, and the wrong half survives review because it
describes the common case correctly. "Newest-first per Source" is true of
twelve of thirteen seeded Sources and fatal to the thirteenth — the one the
decision was written for.

---

## 2026-08-21 — One host is asked one thing at a time (#44)

**Built**
- **`syncAll` fetches by host, not by Source.** Sources are grouped by URL
  host; the groups still run concurrently in one task group, so the cold-sync
  win survives for every Source alone on its host, and the Sources inside a
  group go one at a time with `HostPacing.betweenRequests` between them. Host
  is the unit because host is what the far end counts by — two subreddits are
  two Sources and one server.
- **Who actually pays, today.** The seeded set is 13 Sources across 11 hosts,
  and the three that share one are the arXiv feeds (`cs.AI`, `cs.LG`, `cs.CL`
  are all `export.arxiv.org`), not the reddit Source this was written for. So a
  cold sync gains four seconds of deliberate waiting before #46 adds a second
  reddit.com Source at all — and arXiv, the host that has never throttled us,
  is the one being paced. That is the cost of not classifying Sources: the rule
  is about hosts, and it does not get to know which host deserves it.
- **`HostPacing` is the whole answer to "how fast will you ask a host for
  things"**, two seconds, in one file, for the reason `ResponseLimit` is one
  value and not three. It is explicitly not a number that makes throttling go
  away: ADR-0003 and #43 both watched `r/MachineLearning/top/.rss?t=week`
  return 429 and then zero bytes on *sequential* fetches two minutes apart,
  with the descriptive User-Agent set. The agent is unchanged and still sent —
  the finding is a reason to pace, not a reason to stop identifying ourselves.
- **The pause separates requests, not list positions.** It is paid only after
  this host was actually asked something, so the first Source waits for nothing
  and no sync ends on a wait — and it *is* paid after a request that failed,
  because a failure is most likely the throttling it exists for, which is the
  worst moment to ask again at once. A cancelled sleep ends that host's group
  rather than releasing the rest of it back to back.
- **The stub answers after a moment now, and remembers when each request was in
  flight.** `StubTransport` replied inside `startLoading`, which meant it was
  finished before its caller could issue a second request: two requests fired
  at once never overlapped, so "these did not overlap" was true of every sync,
  paced or not, and a pacing test would have been green before the pacing
  existed. Replies go out on a queue after 50 ms and each request's interval is
  recorded, so `peakConcurrency(among:)` can be asked of whichever hosts a
  suite owns. Scoped to named hosts for the same reason `requests(to:)` is —
  suites run in parallel and the record is shared. Every stubbed response in
  the process now costs 50 ms; that is the price of the stub being able to
  express concurrency at all.
- **ADR-0003's consequence was wider than it claimed and is amended in place.**
  It recorded a 429 on a *back-to-back* fetch; #43 saw 429 and then zero bytes
  two minutes apart, which is a different claim about what pacing can buy. The
  ADR now says both, says the pacing half shipped here, and says the
  visible-health half is still #14.

**Verified** 390 unit tests, 8 new; three of the four UI journeys pass (see
below for the fourth). The two pacing tests were run against the
unpaced `syncAll` and failed there, reporting a peak of 2 requests in flight on
one host. Non-overlap is not the whole claim — back-to-back requests overlap no
more than paced ones do — so the same-host test also pins the pause as a lower
bound on how long that sync takes, which a slow machine cannot fail and a
deleted `Task.sleep` cannot pass. The stub's own new tests pin both directions:
two requests issued at once read as overlapping, two issued in sequence do not
— without the first, the pacing tests would pass against a stub that can only
ever report 1. The name-collision tests moved their second Source to a second
host: their subject is a ration keyed by name, and a test should not pay a
two-second pause to assert something pacing has nothing to do with. The paced
pair carries the shared name instead, so the #23 shape still runs the paced
path without a second slow test.

**What the review changed** Both findings were about paying a pause for a
request that was never sent. `fetchInTurn` slept before every list position
after the first, so an http Source — turned away by the scheme guard without a
byte leaving — made the Source behind it wait two seconds for a request no host
received; the pause is charged per request *asked* now, with a test that fails
against the old shape. And the stub filed hosts verbatim while `syncAll`
grouped them lowercased, so a suite writing `Reddit.com` beside `reddit.com`
would have been told there was no overlap in a pair production had already put
in one group — a green bought from a disagreement about spelling. The stub keys
hosts one way now, everywhere it files or is asked about one.

Left standing deliberately: nothing caps a host group's total latency, so the
three arXiv Sources, if they all hit the 30-second timeout, serialise to ~94
seconds. Other hosts are unaffected, which is what #44 asked for; a cap on a
group would be a new decision and belongs with the visible Source health in #14.

The `testCoreJourney` UI journey fails intermittently — `find.exists` then
`find.label` on the topic-search button, which can vanish between the two. It
was checked against the unmodified tree and fails there identically, so it is
not this change; noted rather than fixed, because it is a race in the journey's
own polling.

**Learned** A test fixture can quietly decide what a test is capable of
noticing. The stub was correct in everything it claimed about itself and still
made concurrency unobservable, because answering instantly is not a property
anyone thought to write down — the honest fix was to give it a duration, not to
give production a seam.

---

## 2026-08-20 — Two records answer to one field, and only one is yours (#39)

**Built**
- **The record a remembered Pack names is found by three questions, narrowest
  first**, in `PackMigration.intactRecord`: the built-in file name where both
  sides have one (#19), then the `(field, origin)` pair `ActivePackIdentity`
  remembers, then the field alone. `installedAt` breaks a tie inside whichever
  answers — it used to *be* the match, which is how a Pack the reader was not
  on could win by being the more recently installed.
- **What that was costing.** Since #18 the store keeps one record per (field,
  origin) pair, so a reader who has both a built-in "Security Engineering" and
  a Pack of their own by that name has two records — with different Stages, a
  different specialty Cluster and a different set of the author's suggested
  Sources. Launch reactivated whichever was installed later. #19 had already
  settled the built-in half by file name; this settles the half where the
  reader was on their own Pack, and the half where the built-in predates file
  names.
- **The field alone is still the last thing tried, and it is not a formality.**
  `ActivePackIdentity.recalled` reads an unrecorded origin as `.imported` — a
  missing origin and an imported one are the same two strings to it — so a
  reader from before origins were stored falls past the pair and is found here,
  rather than falling through to `adoptSurvivingMap`, which rebuilds narrower
  than the record they still have.

**What the review changed**

The doc comment first justified that third step as what a memory written before
origins were stored "has to go on" — which the code does not do, because such a
memory arrives carrying `.imported` and the pair is tried against it first. The
comment now says what is true, including the case it cannot settle: with both
records present and no origin recorded, the memory is indistinguishable from a
real import and step 2 answers. A guess, but a settled one, and the reader's own
Pack rather than whichever record is newer.

The review also caught a test that pinned nothing. The built-in case was written
against a record installed *through* `installBuiltin`, so it carried a file name
and step 1 had already settled it before this change — it passed against the
previous commit untouched. Rewritten against the case that actually regresses: a
built-in remembered before file names existed, with a later imported record of
the same field.

**Verified** 382 unit tests, 3 new. Both acceptance tests were run against the
implementation with the pair step removed and failed there — the built-in one
only after the rewrite. All four UI journeys pass.

**Learned** A default that stands in for missing data is invisible at the point
it is read. `?? .imported` reads like a harmless fallback in `recalled` and
becomes an assertion about the reader three call sites away.

---

## 2026-08-20 — A Pack's field is copy, and copy gets rewritten (#19)

**Built**
- **Every built-in install goes through one door.** `PackMigration.installBuiltin`
  is now the only way a Pack that ships with the app gets installed — launch and
  the library both. The version it records is the point: `PackLibraryView` called
  `PackInstaller.install` straight, so a reader who picked a built-in out of the
  library while the stored version was stale had the next launch re-run a full
  install of the Pack they had just installed, deleting and recreating every
  `ConceptDependency` row for nothing.
- **A built-in is recognised by its file name, not by its `field`.**
  `InstalledPack` records which shipped file it is a copy of, and
  `BuiltinPacks.matching` is the one place that answers "is this record that
  Pack?" — for the launch refresh, for the rebuild after a lost record (#37),
  for superseding an earlier record (#18), and for the tick in the library.
- **The thing a rename could not survive.** A Pack's `field` is reader-visible
  prose, so rewriting one is a normal thing to want to do — and matching on it
  meant that the moment anyone did, no launch would recognise that reader's
  record again. Not a stale Pack: no built-in Pack updates, ever, silently, with
  no way back short of switching Packs by hand.
- **Records written before this get adopted, not stranded.** A built-in record
  with no file name is recognised by field the once and has the file name
  written onto it, whether or not there is anything to install — so the single
  field-based match each such record ever needs is spent on the first launch
  after this ships, while the field still matches. Which is the one ordering
  rule this carries, and it is written where it can be acted on: **a built-in's
  `field` must not be rewritten in the same build that first stores file
  names.** One shipped build apart is enough.
- **`ActivePackIdentity` remembers the file name too**, so a reader whose record
  is destroyed (#21) comes back on their own Pack rather than the flagship,
  however it is called by then — and a record that is merely inactive is
  reactivated by file name rather than rebuilt narrower.

**What the review changed**

Both axes ran against the finished diff, and three findings were real. The
"file name, else field" rule had been written twice and could drift, so it is
one private function two call sites share. Matching a stored file name this
build no longer ships used to return nothing at all — the same permanent stall,
reachable by renaming the JSON instead of the copy — and now falls back to the
field. And `current`, for the built-in behind the active record, was the one
word `CONTEXT.md` tells us not to use for a Pack.

**Verified** 379 unit tests, 7 new. Each new test was first run against a
mutated implementation — the version write removed, the match put back on
`field` — and each failed there before passing here. All four UI journeys pass,
including the Pack selection journey that drives the library.

**Learned** An identifier the app controls and a string the reader reads are two
different things, and `field` was quietly doing both jobs. The failure mode that
matters is not landing on the wrong Pack — it is a guard that falls through
forever and takes a reader off the update path with no symptom at all.

---

## 2026-08-20 — The ceiling was real, and the threshold under it was doing nothing (#11)

**Built**
- **`guard cache.count < 500` is gone**, and with it the thing that made it
  necessary. `NLEmbedding.distance(between:and:)` embeds *both* arguments on
  every call, so matching one name against a 500-Concept map cost a thousand
  embeddings — and analysis attaches up to eight Concepts per Article.
  `ConceptIndex` holds each name's meaning instead of recomputing it, and
  `SemanticLinker.embed` memoises across passes, so the second Article in a
  batch pays arithmetic rather than the whole map again.
- **One metric, in one place, on the right scale.** `NLDistanceType.cosine` does
  not return cosine distance: it returns the Euclidean distance between
  L2-normalised vectors, `sqrt(2·(1 − cos))`, over 0…2. Computing `1 − cos` and
  keeping a threshold calibrated against the other made the radius eight times
  wider, and the first draft of this merged **"supervised learning" into
  "unsupervised learning"** — taking its Mastery and its history with it. Also
  "layer normalization" into "quantization", and RLHF into RL.
- **`ConceptDedupeTests` runs the real embedding**, which nothing did before.
  Every other test here injects vectors, so the threshold had never met the
  model that ships.

**What the measurement actually said, which is the finding**

At the shipped threshold of 0.25, on `NLEmbedding`'s own scale:

| pair | distance |
| --- | --- |
| `world model` ~ `world models` | 0.449 |
| `large language models` ~ `large language model` | 0.421 |
| `supervised learning` ~ `unsupervised learning` | 0.691 |
| `llm` ~ `large language models` | 1.262 |
| `rag` ~ `retrieval augmented generation` | 1.322 |

Nothing merges. Not a plural, and not the example the doc comment has advertised
since it was written — "LLM" ≈ "Large Language Models" sits five times outside
the threshold it claims to be inside. So the ceiling was never the only reason
near-duplicates accumulate: below it, matching by meaning has been doing nothing
that matching by name did not already do.

The threshold is left exactly where it was. Widening it is destructive if it is
wrong — a merge takes a reader's history — and the honest version is a
calibration against real Concept names, the way `SemanticLinker`'s floor was
derived and written up. That is the open half, and ADR-0002's consequence about
the cliff is amended in place to say so.

**Verified** 372 unit tests, 7 new. The pairs that must stay apart are asserted
against the real embedding, and so is the limit: a plural is not caught. All four
UI journeys pass. The unit suite dropped from 21s to 8s, because the memo speeds
up every test that embeds anything.

**Not met: "does not noticeably slow down analysis at realistic map sizes."**
The first non-exact lookup on a 600-Concept map embeds all 600 names inline —
2.1s, on the main actor, with no suspension point, once per launch. Every pass
after it is free. Moving that off the main actor is real work and wants its own
ticket rather than being smuggled in here.

**Learned** Three of this session's tickets have now turned on a claim that was
never measured: a glossary forbidding its own word, an ADR denying a seam beside
it, and now a similarity threshold advertising a match it has never made. The
tell each time was a sentence describing behaviour, sitting where a number could
have been printed instead.

---

## 2026-08-20 — A term the field keeps saying, offered rather than added (#13)

**Built**
- **`HotTopics.candidates` is what #12 was for.** A rising term with nothing on
  the map that already means it is offered in the 🔥 lane, where the reader is
  already looking at the Articles the term came from.
- **Already on the map means three things**, and the third is why this is not a
  string comparison: a Concept named it, a Concept whose name covers it, or a
  Concept that *means* it. "Retrieval augmentation" against a map holding "RAG"
  is a duplicate the reader would have to notice was a duplicate.
- **Offered, never added.** ADR-0001 makes the map the reader's; a dot that
  appeared because an article said something twice would not be. `candidates`
  writes nothing and a test asserts it, and `adopt` has exactly one caller — a
  button.
- **Accepting lands the Concept in its own Cluster.** `WordSelection.cluster` is
  kept outside `clusterOrder` so looked-up words can never inflate the Pack's
  progress; a term the reader accepted arrives the same way, so it goes to
  "Rising" rather than into the flagship's own "Hot Topics" Cluster.
- **Meaning is judged on vectors, embedded once each.** `NLEmbedding.distance`
  embeds both arguments per call, so a full lane against the flagship Pack was
  1,088 embeddings — measured at 3.1s on the main actor, inside a view update.
  Embedded once each it is 76, and the guard that caught it stays in the suite.

**What review caught**
- **The membership test was symmetric and should not have been.** It reused
  `HotTerm.shares(words:)`, which collapses a ranked lane where either direction
  is the same story. As a map test it also suppressed "attention sinks" for a
  map holding "Attention" — silencing precisely the extensions this feature
  exists to catch.
- **The accepted term was offered again.** The strip re-ran the ranking after
  adopting, reading `allConcepts` — the `@Query` array of the body pass that had
  not refreshed yet. Dropping the chip directly is both correct and cheaper.
- **The chip said "+ world model" and made "World Model".** The offer now names
  what it will create.

**Verified** 365 unit tests, 14 new. All four UI journeys pass.

**One criterion is not fully met, and it is worth being exact.** "Behaves as any
other Concept" holds for Mastery, the map, marking known and being lit by
reading — but an adopted Concept arrives with no definition, and `QuizEngine`
only asks about Concepts that have one. Writing a definition means asking a
model, and `IntelligenceService.define` routes through `ExplainTier`, which can
choose the opt-in path: sending a term to Anthropic because it got hot, rather
than because the reader asked what it means, is egress ADR-0006 never
enumerated. That is a decision to take deliberately and record, not a side
effect of a button, so the ticket ships with the gap named in `adopt`'s own doc.

**Learned** Two of this ticket's defects came from reuse: a symmetric helper
borrowed for an asymmetric question, and a `@Query` array read a moment before
it could have been right. Both looked like the tidy option. The one that cost
three seconds of main-actor time was reuse too — of a convenience API that
re-does the expensive half of its work on every call.

---

## 2026-08-20 — What is hot is what your own Sources started saying (#12)

**Built**
- **The alias list is gone.** `HotTopics.aliases` was sixteen terms typed in
  2025 — "vibe coding", "world model" — matched against article text. ADR-0003
  rejected both alternatives to observing on the record, and `CONTEXT.md` has
  said "observed from your own Sources, never declared by hand" the whole time.
  The glossary was right and the code was not; this makes the sentence true
  rather than editing it.
- **A term is hot when it has risen in the reader's own reading.** Document
  frequency over a recent window against the fortnight-and-a-bit behind it,
  scored as the difference in log-odds divided by its own standard error.
- **Windows key on when an Article *arrived*, not when it was written.**
  ADR-0003 records that Reddit's vote-sorted feeds are ordinary Sources carrying
  timestamps days old. Judging those by publication files the evidence of a rise
  in the baseline it is rising against — `addedAt` was already there.
- **The Concept half of the filter went too.** It matched names of Concepts in a
  Cluster called "Hot Topics", which exists only in the flagship Pack and was
  also written by hand: the same declared list wearing the store's clothes, and
  it would have left the lane working for one Pack and empty for every other.
- **An empty lane says why.** "No articles yet — connect to the internet" is
  about an empty feed; a full feed with nothing rising is a different sentence,
  and a reader who has just arrived has nothing to compare this week against.

**Two rules were tried and rejected, both measurably**
- **Ranking by frequency** fails the way `CoreadScoring` records for raw
  co-occurrence: the top terms in an AI feed are "model", "AI" and "data" every
  single day.
- **Ranking by the ratio of shares** — the obvious repair, and what shipped in
  the first draft — fails the other way. A term appearing three times where it
  never appeared scores near-infinitely; a term going from a fifth of the feed
  to two thirds scores about three. So one new Source saying hello outranks the
  story of the week, and `newSourceAllowance` guarantees a new Source does
  exactly that. Review built the corpus that proved it: the lane came back
  `six launches today`, `gpt six launches`, `hn my weekend`, `weekend project`,
  `show hn` — and the term that had actually risen was deleted by the dedupe for
  sitting inside a headline fragment scoring a hundred times higher.

**Verified** 351 unit tests, 18 new. The ones that matter are the ones that were
red: a term rising a lot beats a term rising from nothing; one story takes one
slot rather than five; the same corpus ranks the same way twice; the window
follows arrival. All four UI journeys pass.

**Named, not fixed.** Bare numbers are dropped, so "Llama 4" surfaces as
"llama". Keeping them was tried and was worse — nothing separates a version from
an index, and the lane filled with "long documents 0". The topic is right, one
release late.

**Learned** The first scorer passed twelve tests I wrote and produced garbage on
the first realistic corpus anyone else built. Every test encoded the shape I had
already assumed; none of them asked what the rule does to a feed that is mostly
noise, which is what a feed is. The review compiled the thing standalone and ran
it — and that is the difference between testing a rule and trying it.

---

## 2026-08-20 — The cue that reaches you (#15)

**Built**
- **A Reading Intention, stated at onboarding.** A third step asks when reading
  happens and what it follows — four suggested routines and "something else"
  with a field, then a time. Atomic Habits' point is that a new habit sticks to
  an existing one, so the reminder names the thing the reader already does:
  *"After your evening coffee — read one article to keep your 12-day streak."*
- **Every decision is in `ReadingReminder`, which is pure.** When it fires, what
  it says, whether it fires at all, all taking an injected `now` and `Calendar`.
  So the arithmetic is testable and the system call is not worth testing: 21:00
  stays 21:00 across a daylight-saving change and across time zones, because the
  fire time is matched on wall-clock components rather than by adding a day's
  worth of seconds.
- **Quiet on a day already read.** `WidgetRefresh` re-arms the reminder from the
  same snapshot it hands the widget — both are the day's state pointed outward,
  and both are wrong the moment a read lands and nothing tells them.
- **Local, and nothing new leaves the device.** `Egress` is unchanged: a local
  notification is scheduled on the device by the device. `PRIVACY.md` says so
  under "Where your data lives" rather than in the enumerated list, because
  there is nothing to enumerate.

**What review caught, which was most of the value**
- **The first evening's reminder would never have arrived.** Onboarding stored
  the intention and armed nothing; the only other caller runs at launch, before
  onboarding is on screen.
- **A reader who stopped opening the app would have got exactly one reminder,
  ever** — a single non-repeating request, re-armed only by a read or a launch.
  That is precisely the reader this feature exists for. Now a week of days is
  armed at once, one request each, so being quiet on a read day stays possible;
  a repeating trigger cannot skip a day.
- **"Asking again is free once refused" was false.** iOS asks once, and a later
  request returns a silent no — leaving a switch on with nothing behind it.
  Settings now says where the switch really lives.
- **`replacingOccurrences(of: "my ")` is a substring match**, so "after my tummy
  time" became "after your tuyour time". And an empty routine — what "something
  else" sets before anything is typed — rendered a notification with no title at
  all. Both are `ReadingIntention.displayRoutine` now, matched on a word
  boundary and treating whitespace as nothing stated.
- **A midnight intention lost a day** on an already-read day: `startOfDay` plus
  an exclusive search skipped the day it belonged to.
- Typing a routine in Settings re-ran a three-model store fetch, a snapshot and a
  widget reload **per keystroke**. Storing is cheap and still per-edit; arming
  waits for the time to move or the section to close.

**Verified** 333 unit tests, 17 new — the whole of the scheduling and the copy,
including the day boundary, the daylight-saving change, the time-zone move, the
seven-day window, and the promise that the reminder never scolds. All four UI
journeys pass, with `0b-reading-intention` as a required step whose screenshot
has to be from this run.

**Then somebody looked at it.** 333 tests and four green journeys had passed on
a screen that was two-thirds empty and used a blue selected chip where the whole
app uses a near-black one with a tick. The suite proved the arithmetic, the
wiring and the copy, and had nothing to say about whether anyone would want to
look at it. The chip now matches the topics step it sits one screen after, and
the space is filled by the thing the reader is actually agreeing to: a preview
of the notification, built from the same `ReadingReminder.copy` the notification
uses, so what is promised on screen cannot drift from what arrives. It also puts
the "my" → "your" rewrite in front of the reader, which is where a wrong one
would have been noticed.

The journey now settles before the shutter. Its screenshot had caught the chip
mid-tap, which cost a round of reading contrast off a pressed state and nearly
cost a fix to a chip that was never wrong.

**Learned** The two product decisions worth asking about — how the routine is
captured, and what the reminder says — took one question each and would have
been guesses otherwise. Everything after that was mine to get wrong, and the
review found six of them, four in the seam between a correct pure function and
the system that was supposed to call it. The arithmetic was never the risk.

---

## 2026-08-20 — The filed hypothesis was wrong, and two real ways to reach the symptom were under it (#38)

**Built**
- **The loop came first, and killed the theory.** #38 was filed saying analysis
  waits on an unbounded model call, so the vocabulary fallback cannot run until
  the model answers. Forty runs of the real `analyzePending` over the planted
  Article: slowest 0.57s, nothing empty, and `model did not answer; falling
  back` every time. The model is *reported* available on this simulator and
  never answers, so the path the ticket blamed is the one path that was always
  fast. Filing a hypothesis is cheap; that is the argument for the loop.
- **A wipe that left the reader's Pack behind.** `-uitest-reset-store` says it
  leaves the app "exactly as a fresh install". It emptied every table and four
  seeding defaults, and left the two that say which Pack the reader was on —
  which live in `UserDefaults` precisely so a store wipe cannot reach them
  (#37). So a wiped launch called `openOnTheRememberedPack`, found no record,
  and reinstalled the *remembered* Pack. Plant an Article naming AI
  Engineering's Concepts into a store that came back on Security Engineering
  and analysis matches none of them: the reader gets an Article with no chip,
  which is the 90 seconds the journey spends waiting for one.
- **An Article analysis found nothing in was retired from it for good.**
  `analyzePending` offers Articles whose `summary` is nil, and `apply` writes a
  summary whatever it attached. So one pass with the wrong vocabulary — or none
  at all — is permanent: the map can change underneath it forever and that
  Article is never looked at again. Installing a Pack is exactly the event that
  changes the answer, so it now reopens Articles that came out bare. Ones that
  did attach Concepts keep their summary, which may have cost a model call.
- **A model answer naming nothing no longer beats the Pack's own words.** The
  same trap from the other side, on hardware where the model does reply: an
  answer with an empty `concepts` array was taken over a fallback that can see
  seven of the Pack's Concepts in the text, and taking it retired the Article.

**Verified** 316 unit tests, 5 new. The two that carry the diagnosis are
end-to-end at store level and take 1.3s between them: a wiped store must not
remember the last run's Pack, and a wiped store plus the app's own seeding must
leave the planted Article with Concepts. Both were red before the fix, with the
second reporting `active?.field == "Security Engineering"` and zero Concepts —
the journey's symptom, in one and a third seconds instead of ninety. All four UI
journeys pass, core at 112s.

**What is not proven.** Neither defect is confirmed as the trigger of the one
failure actually observed, on 2026-08-19. The suite papers over the first one:
`testPackSelectionJourney` deliberately switches back to the flagship at the end
"so the flagship Pack is what the next launch opens on", so the leftover only
bites when that journey does not finish — an interrupted or failed run poisoning
the next one. The run before the failure completed cleanly, so that chain does
not explain it. Five journey runs since have passed. What can be said is that
two ways to produce exactly this symptom were real, are gone, and are now
covered by tests that run in seconds.

**Learned** The ticket I filed yesterday named a mechanism, and writing the loop
took forty minutes to prove it wrong — which is the whole value. Both real
causes were in the *setup*: what a wipe forgets, and what analysis records about
an Article it could not do anything with. Neither is in the model path anyone
would have stared at. Worth naming as a class: a journey's correctness resting
on another journey's cleanup is the same defect #26 and #30 were about, and it
survived both because the compensating switch-back is in the test that cleans
up, not in the one that depends on it.

---

## 2026-08-19 — Every Pack switch left a full record behind (#18)

**Built**
- **Retiring was a flag, and nothing ever swept.** `PackInstaller.install` set
  `isActive = false` on every existing record and inserted a new one, so since #7
  made switching a tap, each tap added an `InstalledPack` carrying its
  `conceptNames`, `stages` and `suggestedSources` JSON. Flipping between the two
  built-ins ten times left ten records, and nothing in the app could reclaim
  them.
- **One record per Pack, not one per tap.** Install now deletes any record of
  the Pack it is about to write. Identity is the field *and* the origin, because
  that pair is what decides whether a record is recoverable from anything else:
  a built-in ships in a file and comes back whole, where a Pack the reader
  brought or generated has only what its row holds. Two Packs sharing a field
  but not an origin stay two Packs.
- **The retired record stays, and it is load-bearing.** #37 made launch
  reactivate an intact but inactive record rather than rebuilding a narrower
  Pack from the surviving map — that is what keeps the Stages, the specialty
  Cluster and the author's Sources. Pruning duplicates must not take the record
  that path reads, so it does not: what survives is exactly one per Pack, which
  is what `PackMigration` was already picking with `max(by: installedAt)`.
- **Nothing the reader learned is at stake.** A record holds no Mastery — that
  lives on `Concept`, which install deliberately leaves alone — so this is
  bookkeeping the reader cannot feel, which is why it could grow unnoticed.
- **"Storage used" was reading one file of the two that hold data.** SQLite runs
  in WAL mode, so a recent write — including the deletes that reclaim a retired
  Pack — sits in `default.store-wal` until a checkpoint. `StoreSize` sums the
  store and its log. Not `-shm`: it exists only while the store is open and is
  the same size whatever the reader has, so charging it to them says nothing.

**Verified** 311 unit tests, 7 new. Eight taps between two Packs leave two
records, one active; reinstalling the same Pack three times leaves one; a
built-in and an imported Pack of the same field keep a record each. Mastery,
`isMarkedKnown`, `LearningEvent` history and the Streak all survive six switches,
and the retired record still carries its Stages and Sources for the recovery
path. Mutation-checked: disable the prune and the two storage tests go red while
the three guarding what must not be touched stay green, which is the split the
ticket asked for. The four UI journeys pass — but one full-suite run in the
middle of this work failed at `openSeededArticle`, "analysis attached no Concept
to an Article that names seven of them (waited 90s)", and passed on the two runs
after it. Same first assertion #33 chased, in a path this change does not touch:
`b1d7a60` made it rarer, not gone. Recorded rather than shrugged at, because a
journey that passes on retry is the thing #26 and #30 were both about.

**The one criterion not met, plainly.** #18 asked that "Storage used" reflect
the reclaimed space. It does not, and cannot without a `VACUUM` that SwiftData
does not expose: deleting rows frees SQLite pages for reuse rather than
returning them, so the figure stops climbing rather than dropping — and right
after a switch it can rise, as the deletes sit in `-wal` waiting for a
checkpoint. What shipped is a more accurate figure and a stated limit, not a
number that goes down. Review is what made that explicit; the first draft had
the caveat in a doc comment on a type the reader never sees, which is not the
same as saying it.

**Two things review found in the fix.** The prune was also wired into
`adoptSurvivingMap`, where it can never fire — that path runs only when no
record of the field survived — and where firing would have been actively wrong:
it would delete an authored record to insert the narrow one, costing the reader
ADR-0004's authored reading order to save a row. And `StoreSize` carried a
double-`??` that documented a belief about `try?` that has not been true since
SE-0230; the compiler said the second one was dead.

**Learned** The record was the wrong thing to make cheap to create. Switching
Packs went from a launch-time event to a tap in #7, and the write it performs
was never revisited — the cost per tap was fine when taps were rare. Worth
asking of anything a new gesture now does often: what did this cost when it was
hard to do?

---

## 2026-08-19 — The ADR said there was no seam, next to the seam (#34)

**Built**
- **ADR-0006 named the wrong thing.** "The client is deliberately **not** made
  injectable" sat five lines from its own correct diagnosis — that
  `IntelligenceService` constructs `AnthropicClient()` inline, so the *call site*
  has no seam. The type has had one since `e199533`, before the ADR was written:
  `var session: URLSession = .shared`, which is how the API gets stubbed.
- **Corrected in place with a dated note**, the form `docs/agents/domain.md`
  gives for a decision that stands on a sentence that was wrong — the same shape
  #32 used in this document. The sentence now names the call site; the note
  quotes what it said and says why the wider reading was the dangerous one.
- **The risk was a confident edit, not a confused reader.** "Deliberately not
  made injectable" next to `var session: URLSession = .shared` reads as an
  unused seam to delete, and deleting it does not fail a test — it fails the
  *build*, taking the five tests that assert what reaches Anthropic. An ADR
  written to make egress checkable would have caused the regression it exists to
  prevent. The property now says at its declaration that it is load-bearing for
  the tests and why.
- **The claim was restated in two more live places**, which is the half of this
  that a grep finds and a reading does not. `ExplainPrompt`'s doc comment said
  `AnthropicClient` "is deliberately *not* injectable here"; `ByoKeyTests` had a
  comment from #36 flagging the contradiction as unsettled. Both now say what is
  true. `StubTransport` cited #34 for a question that was never #34's — whether
  `FeedSyncService` and `TopicSearchService` should take a session — and now
  gives the reason directly instead — and, on review, without attributing to
  ADR-0006 a decision about those two fetchers that it never made, which would
  have been this same defect in a fresh comment.

**Verified** 304 unit tests green, unchanged — nothing here is behaviour. The
claim the correction rests on is checked rather than asserted: close the seam
(`private let session`) and `ByoKeyTests.swift:67` stops compiling, which is the
sentence "deleting it takes those five tests with it", demonstrated. `e199533`
does introduce the property, and `IntelligenceService` does still build its
client inline at both call sites.

**Corrected in this log too.** The #29 entry said `AnthropicClient` "stays
non-injectable deliberately", naming the type — the strongest form of the wrong
claim, and the one most likely to send someone to delete the property. My first
instinct was to leave it as a dated record and let the ADR carry the fix; review
pointed at this log's own precedent for the better answer, which is to correct
the sentence and add the dated note beside it. A record of what was believed
survives either way; only one of the two also closes the trap.

**Learned** Three tickets against one document, and this one had the smallest
words and the sharpest edge: #31 and #32 corrected claims about what leaves the
device, and this corrected a sentence about a seam. The tell is the same each
time — an absolute standing next to the exception it does not admit. What makes
ADR-0006 in particular worth this fuss is that it is the load-bearing document
for `Egress`: a reader who checks it against the code and finds a contradiction
has been given a reason to stop checking, and that is the failure mode, not the
sentence.

---

## 2026-08-19 — Three URLProtocol stubs became one, and the two properties that made them safe stopped being remembered (#36)

**Built**
- **`StubTransport` is the only `URLProtocol` subclass left in `Tests/`.**
  `StubURLProtocol`, `ArxivStub` and `FeedStub` differed in four things —
  how they were installed, what they matched, what they served, and whether they
  recorded the request — and agreed on everything else, including the three
  lines of `didReceive` / `didLoad` / `didFinishLoading` that are easy to get
  subtly wrong and were written out three times.
- **Narrow matching is now a property of the type, not of each copy.** Routes
  are keyed by host and path, and `canInit` says yes only to a host some test
  has registered. The old stubs each had to re-derive this: two matched a host
  because they were registered process-wide, one matched *everything* because it
  was scoped to an injected session, and a fourth stub copied from the wrong one
  of the three would have broken the other two intermittently. The rule is one
  line now, and `StubTransportTests` asserts it.
- **The shared state is behind a `Mutex`, so the ordering is by construction.**
  Every old copy was `nonisolated(unsafe)` static state written on the main
  actor before a fetch and read on `URLSession`'s queue after, sound because the
  suite carried `.serialized` — a happens-before that lived in a different file
  from the `unsafe` it justified, restated as a comment three times. Suites keep
  `.serialized` because one test's routes should outlive its own body, but
  nothing about memory safety rests on anyone remembering it.
- **An unregistered path fails rather than serving an empty 200.** `FeedStub`
  had worked this out — a setup mistake must not read as a Source with no news —
  and it was the one behaviour of the three that the other two lacked. Now every
  caller gets it.
- **The requests are recorded per host**, so `ByoKeyTests` keeps asserting the
  request shape, and a test that wants to know what was *asked for* rather than
  what came back can read `requests(to:)`.
- **What one class made shared, the type scopes back.** Three classes were three
  private worlds: unregistering one could not disarm another, and one suite's
  "last request" was unreachable from the next. One class hands all of that to
  everybody, and Swift Testing runs suites in parallel even when each is
  `.serialized` within itself — so routes and recorded requests are held per
  host, `lastRequest(to:)` takes the host it means, and global registration is
  counted so the first suite to finish leaves the stub installed for the one
  still fetching. Both of those were review findings, and both were regressions
  against the isolation the three separate classes had for free.

**Verified** 304 unit tests, 7 new — the fixture's own suite, which asserts the
properties the three suites used to state in comments: it serves what it was
given, fails what it was not, leaves foreign hosts alone, records what it
served, works both installed ways, and forgets one host without disarming
another. Mutation-checked one suite at a time, which is the criterion #36 set:
make the stub misfire and `FeedSyncTests` goes red on all five, and
`AnthropicClientTests` on all five. `TopicSearchCapTests` goes red on its
control test only — `overCapIsNotParsed` asserts `tagged == 0`, which a failed
fetch produces too. That is exactly why the control test was written, and it is
unchanged from the old stub's behaviour. The counted registration is checked the
same way: drop the count and the fixture's own test escapes to the real network,
which is the failure it exists to prevent.

**Learned** Folding three fixtures into one takes isolation away before it gives
anything back: three classes could not unregister each other and could not read
each other's last request, and one class can do both. The review found both, and
neither was visible in a green suite — parallel suites fail this way
occasionally, which is the worst way to find out. The rest holds: the three
copies did not drift in the way duplication usually does.
They drifted in what each one *knew*: one knew that an unregistered path must
fail, another knew why matching everything was safe in its own scope and
dangerous in the others', and the comment explaining the cross-actor write was
the same paragraph three times over. Folding them together was less about the
line count than about which of the three the next person would have copied.

---

## 2026-08-19 — Analysis waited on the network, so the planted Article lost its Concepts (#33 follow-up)

**Built**
- **The journeys were failing on this machine, and the on-device model was not
  why.** `testCoreJourney` timed out waiting for a Concept chip on the planted
  Article, and the simulator's missing model catalog was the obvious suspect —
  the log is full of it. It was the wrong suspect: `IntelligenceService` already
  falls back to matching the Pack's vocabulary when the model does not answer,
  and a store-level test proves it attaches Concepts to that exact Article in
  half a second with no model at all.
- **`FeedView.task` synced before it analyzed.** So nothing already in the store
  got looked at until a network round trip finished, and when it did finish,
  `analyzePending` takes the newest eight — thirty articles the sync had just
  brought in, against one planted moments earlier. The planted Article could
  lose that race outright, which is the state-dependence #30 set out to remove,
  wearing a different hat.
- **Analyze first, then sync.** Local work does not wait on the network, and an
  article that arrived before this launch does not compete with a batch that
  arrived during it. `sync()` still analyzes what it brings in, so the trailing
  catch-up call went away. A reader opening a cached article now sees its
  Concepts without waiting on a sync — the same fix, on the user-facing side.

**Verified** All four UI journeys pass, 191.8s against #30's 187.5s baseline —
`testCoreJourney` 114.1s, and `5b4-related-concept-jump` runs as a required step
rather than being asserted and hoped for. 297 unit tests, 3 new: the planted
Article's text names Pack Concepts, analysis attaches them with no model
available, and reading it leaves Co-read Links behind. Those three take 1.7s and
cover the premise the journey spends three minutes reaching, so the next time it
breaks the log will say whether the app or the UI is at fault.

**Learned** The failing environment was loud about one thing — a missing model
catalog, printed hundreds of times — and the actual defect was silent and
elsewhere. Reaching for the loud explanation would have left a real ordering bug
in the app and a journey step marked required on faith. What settled it was
cheap: reproduce the journey's premise at store level, where a wrong answer
arrives in a second instead of three minutes.

---

## 2026-08-19 — The map drew the connection; the sheet, where you follow it, did not (#33)

**Built**
- **The sheet read one edge kind out of three.** `ConceptSheetView.relatedConcepts`
  came from `@Query var allLinks: [ConceptLink]` and nothing else, so "Related
  concepts — tap to jump" rendered only for a Concept your reading had already
  joined to another. `FullMapView` has queried `SemanticLink` since ADR-0002 and
  draws it as the "Related" edge. So the map showed a fresh install joined up,
  you tapped a dot, and the sheet said nothing about the neighbours you had just
  seen — ADR-0002's day-one failure surviving in the one surface a reader uses
  to act on it.
- **`ConceptNeighbours` answers the sheet's actual question**: given this
  Concept, what can I offer as a jump, and on what grounds. It reads both
  undirected kinds through one `UndirectedConceptEdge` protocol, drops a link
  whose other end this store has no Concept for, and takes the strongest link of
  a repeated pair. The sheet keeps a computed property and a render; the rule is
  testable without a view.
- **The two claims stay apart.** "Read together" is a record of your reading;
  "Related in meaning" was computed from the Pack's definitions at install.
  ADR-0002 stores and draws them differently, and the sheet now says which is
  which — the map's legend says "Read together" and "Related", and inside a
  section already headed "Related concepts" the second needs its extra word to
  say anything. A pair that earned both kinds is claimed once, by the reading:
  the stronger claim, and the same chip twice under two headings would be a lie
  about one of them.
- **Six chips, and the row fills.** Half is reserved for whichever kind has
  fewer to show and only for as many as it actually has, so one Co-read
  neighbour and six Semantic ones is 1 + 5 rather than four chips and a gap.
  Neither kind can crowd the other out; neither leaves the row short.
- **`5b4-related-concept-jump` is a required step now.** It was the last
  declared exception #30 left, and its reason was this defect. Both drill-
  throughs now name the heading they rely on and assert it, because one chip
  identifier serves both rows — without that, a sheet offering only the other
  kind would pass while the failure message blamed the wrong edge.

**Verified** 294 unit tests, 12 new. The rule's tests are pure, but a pure rule
cannot say whether a real install leaves anything to jump to, so the one that
carries the ticket installs the flagship Pack with the embedding the app ships
with — no injected vectors — and asserts that every one of the six frontier
Concepts has Semantic-Link neighbours and no Co-read ones. Mutation-checked:
make the rule ignore Semantic Links and it goes red six times, once per frontier
Concept.

**Correction (2026-08-19):** this entry first said the UI journeys could not run
here and that `5b4` was required on the strength of the install test alone,
because `testCoreJourney` failed at `openSeededArticle` and failed identically
on a clean tree at `a06e069`. The pre-existing failure was real; blaming the
simulator's missing on-device model for it was wrong. The cause was analysis
ordering, fixed in the entry above, and the four journeys now pass — `5b4`
included. The install test still stands, and still proves the data premise
rather than the render.

**Learned** ADR-0002 was implemented in the renderer and not in the reader. The
Semantic Links existed, were correct, and were drawn — and the feature they were
computed for still didn't work, because the surface that acts on a connection
queried the other table. Worth asking of any new edge kind: every place the old
one is read, not just the place it is drawn.

---

## 2026-08-19 — The widget aged a streak forward on a grace day already spent (#25)

**Built**
- **The widget ages its own file forward, and it aged one day too generously.**
  `WidgetSnapshot.rolledForward(to:)` dropped the streak to zero once two days
  had elapsed since the file was written, mirroring the one grace day
  `HabitEngine.streakDays` allows. The mirror is only right when the file's own
  day was read. A snapshot carrying `readToday == 0` already means "last read
  was yesterday" — the grace is spent in the file itself — so a second day's
  worth of it showed a live N-day streak, and the "read one article to keep it
  alive" prompt with it, on a morning the streak rule calls broken.
- **How much grace is left is a property of the snapshot, not a constant.**
  `readToday > 0` leaves one further day; `readToday == 0` leaves none. That is
  the whole fix — the file already carried what distinguishes the two cases, so
  no new field and no format change (the widget reads this JSON out of the App
  Group; adding to it is not free).
- **`streakAtRisk` and `isEmpty` are derived, and came right on their own** once
  the aged streak did. The widget cannot now prompt you to save a streak that
  has already ended.

**Verified** 282 unit tests green, 4 new. The one that matters pairs
`rolledForward(to:)` against `HabitEngine.streakDays(articles:now:)` over the
same reading history across four viewing days, for a streak written on an
unextended day and one written on an extended day — the ageing rule is an
approximation of the engine, so the test asserts the two agree rather than
restating the arithmetic. Before the fix it fails exactly where #25 says: one
day after an unextended snapshot, 5 against the engine's 0. The existing
roll-forward tests (same day untouched, next day keeps the streak, two days
breaks it) assert the same things and still pass — that path was never wrong.
They and the new ones now build their snapshot through one helper, so each test
reads as the single value it varies.

**Learned** The bug was a rule copied into a second place where its input had a
different meaning. `elapsed >= 2` was a correct reading of the grace day, then
was applied to a snapshot that had already consumed one. Where a cheap
approximation shadows an authority, the useful test is not "does the
approximation return what I expect" but "does it return what the authority
returns" — the same history through both, at several times. That test would
have caught this the day the roll-forward was written.

---

## 2026-08-19 — The row that said which Pack you were on had no second copy (#37)

**Built**
- **Losing the record meant losing the Pack.** `PackMigration` read which Pack
  the reader was on from one place — the `InstalledPack` row — and treated its
  absence as "fresh install, or a store from before Packs were data". Both of
  those want the flagship installed over the top, so that is what a store which
  had simply *lost* the row got: a Security Engineering reader came back on AI
  Engineering, and a reader on a Pack they imported came back on AI Engineering
  with `PackInstaller` rebuilding `ConceptDependency` from the flagship on the
  way, taking their edges too. #21 closed the way in; this is the hole it lit up.
- **`ActivePackIdentity` keeps the answer where a store migration cannot reach
  it.** Two strings in `UserDefaults` — the Pack's field and its origin —
  written by every install, and by the ordinary launch too, so a reader who
  upgrades into this build and installs nothing still ends up with a memory.
  The record is still the Pack; this is only its name.
- **Launch now tells the cases apart.** Nothing remembered still means the
  flagship, which is right for a fresh store and for a pre-Packs one. A record
  that is merely *inactive* is reactivated rather than rebuilt — nothing was
  lost, and rebuilding would throw away Stages and Sources it still has. A
  remembered built-in is reinstalled by field, so it comes back whole; a
  remembered built-in that no longer ships falls back to the flagship rather
  than minting a record claiming to be a built-in no build has, which the
  version bump — which finds built-ins *by field* — could never repair.
- **A Pack the reader brought has no file to reinstall from, so the map is read
  back instead.** `PackInstaller.adoptSurvivingMap` rebuilds the record out of
  what outlived it, and the membership question has an exact answer: Semantic
  Links are written in exactly one place, over a Pack's own Concepts, so the
  edges that survived name the Pack and a Concept the reader's own reading
  discovered has none. That matters beyond tidiness — ADR-0001 keeps non-Pack
  Concepts out of the Frontier because a Concept with no Dependencies is
  trivially ready, so a recovered Pack that swept up everything would put a
  word from yesterday's article forward as the Next Dot.
- **What comes back is still narrower, and says so.** No Stages — ADR-0004
  already derives a reading order from Dependencies, so the path still means
  something. No specialty Cluster, so no Side Quest lane. No author-suggested
  Sources; the reader's own subscriptions are `FeedSource` rows and were never
  in question. And a Pack whose Semantic Links never computed has none to read
  back, so there the whole map is adopted — the best answer available, with the
  Frontier cost named in the comment.
- **Stores damaged before this ships have nothing to remember with.** They keep
  today's behaviour and land on the flagship. The app is not on the App Store,
  so that population is dev devices — accepted rather than worked around.

**Verified** 278 unit tests green, 7 new, all at the launch seam
(`ensureBuiltinInstalled`) the existing suite already tests through, plus the
four UI journeys re-run because this changes what happens on launch. Delete the
`InstalledPack` row from a Security Engineering store and the reader comes back
on Security Engineering with its six Stages, its Mastery and its history — that
path reinstalls over the top, so it is the one where what was learned could
plausibly be lost. Do it to an imported "Product Design" store and the two
Concepts, their two Clusters in order and their single Dependency are all there
under the right name, with a Concept the reader picked up from an article left
on the map but out of the Pack. Disable the branch and the recovery tests go red
in the shape #37 describes — 68 flagship Concepts poured over a two-Concept map.

**Learned** "No record" was several situations wearing one face, and the code
could only see two of them because the others had never happened yet. The fix
was not smarter inference from the store — the store cannot say whose map it is
— but a second, cheaper copy of the one fact that mattered, kept where the
failure could not reach it. Then the review found the fact I *could* infer:
Semantic Links have exactly one writer, so they were already a record of Pack
membership, sitting in the store the whole time. Worth asking of any single row
the app cannot recompute: what reads it, and what happens the day it is gone.

---

## 2026-08-19 — Siri's weekly question opened the store with a schema that deleted your Packs (#21)

**Built**
- **`WeeklyLearningIntent` opened the app's own store with a schema missing
  `InstalledPack`.** The list of models was hand-written at the call site, and
  the Pack work added a model to the app's list and to `PreviewData`'s but not
  to this one.
- **The ticket predicted a throw. It is worse than that.** A `ModelContainer`
  opened with *fewer* models than the store holds does not refuse to open it:
  SwiftData migrates the store down to the schema it was handed and drops the
  tables that schema doesn't name. So asking Siri "what did I learn this week?"
  deleted the reader's installed Packs — the Active Pack, its Stages, its
  authored Concept list — and the app came back next launch to a store with no
  Pack in it. The generic Siri error the ticket describes never appeared,
  which is why nothing caught this: the intent answered fine, and the damage
  showed up somewhere else entirely.
- **`AppSchema` declares the models once.** Two doors, both onto the same
  schema: `container()` for the reader's store on disk, `inMemoryContainer()`
  for the previews and the ten test suites that had each been writing out the
  model list *and* the in-memory flag by hand. Adding a model is one edit, and
  there is no list left to remember.
- **Stores already damaged are not repaired here.** A reader who asked Siri on a
  build before this one lost the `InstalledPack` row, not their reading:
  `Concept`, `LearningEvent` and the Links were all in the intent's schema and
  survived. `PackMigration.ensureBuiltinInstalled` puts a builtin reader back on
  the flagship Pack at next launch, but a reader on an imported or generated
  Pack comes back on AI Engineer with their Mastery intact and their Pack gone.
  That is #37, fixed the same day in the entry above.
- **`conceptsAdvanced(inWeekBefore:context:)` and `spokenAnswer(for:)` came out
  of `perform`.** The week window, the "Mastery actually moved" filter and the
  sentence itself are the parts worth testing, and `perform`'s own return is an
  opaque `some IntentResult & ProvidesDialog` a test cannot read — so a test
  that only calls `perform` cannot tell a right answer from a wrong one.
  `perform` is now the store, those two calls and nothing else. The window
  itself is untouched — naming it invited an upper bound (a week ending now
  does not contain tomorrow, and a future-dated Source timestamp has reached
  this store before), and that is a question about the week rather than about
  the schema, so it stays as it was and says so in a comment.

**Verified** 271 unit tests green, 6 new. The one that counts writes an
`InstalledPack` into the store the app itself created — the unit bundle's test
host *is* the app, so this is the real on-disk store, not a fixture — asks the
intent its question, reopens the store and requires the Pack still to be there.
Put the old hand-written schema back in the intent and it goes red, with
SwiftData logging the truncation on the way past; the first version of that
test, which only asserted `perform` didn't throw, passed against the bug. The
rest pin the week window (an event 30 days old and one that moved no Mastery
are both left out) and the three sentences Siri can say. Two suites that had been
quietly building containers without `InstalledPack` now build the app's schema
and stayed green.

**Learned** "Incompatible schema" was the wrong mental model, and it made the
first test useless. A narrower schema is not rejected, it is *applied* — the
mismatch is resolved by deleting the difference. So the test for a drifted
schema can't be "does it open"; it has to be "is the data still there
afterwards". And the reason the drift lasted: a list of every model, written
out at each call site, reads as configuration at all three, so nothing about
the third one looked incomplete.

---

## 2026-08-18 — One cap, named once, and a test that drives the fetch (#28)

**Built**
- **`TopicSearchService` had no size cap at all.** Its two siblings each had
  one — `FeedSyncService` behind a named `maxFeedBytes`, `FullTextService` as a
  bare `5_000_000` — and the topic search took whatever `URLSession` returned
  and handed it to `RSSParser`. Its URL is built from a Concept name rather than
  from a Source the reader enabled, so the bytes are no more trustworthy than a
  feed's.
- **`ResponseLimit` asks the two questions once.** Did it come back OK, and is it
  a plausible size. All three fetchers now go through it, so `PRIVACY.md`'s
  sentence is true of the app rather than of the two fetchers that happened to
  carry a copy of the number.
- **One byte changed hands.** `FeedSyncService` used `<=` and `FullTextService`
  `<`, against a documented promise that responses *over* 5 MB are discarded.
  `<=` is the promise, so a page of exactly 5,000,000 bytes is now read where it
  used to be dropped. Small, deliberate, and a test pins it.
- **`PRIVACY.md` no longer needs its qualifier.** The bullet read "Feed and
  article responses" — narrowed at some point to stay true of the code, which is
  the quieter half of the failure #32 was about: a document bent to fit rather
  than overclaiming. It now says every response the app fetches.
- **Which turned out to be four fetchers, not three.** Widening the sentence made
  it false again immediately: `AnthropicClient` fetches from `api.anthropic.com`
  and decodes the reply with no size check. It now refuses an over-cap reply
  *before* the status check, because the error path renders the body into a
  message — an over-cap reply must not be worked on in order to be complained
  about. It shares the number rather than the predicate: `accepts` folds in a
  status test this call site answers for itself, in 401-specific language the
  reader needs.

**Verified** 260 unit tests green, 9 new. The one that counts drives
`findArticles` over a stubbed 5 MB arXiv response and asserts no Article is
filed — with a control that runs the *same* feed under the cap and asserts one
is, so the refusal is the cap and not a stub that never intercepted. Removing
the cap turns four assertions red, including `tagged == 0` becoming `tagged == 1`
with an Article in the store: the over-cap body really is parsed without it. The
Anthropic path has the same pair, through the session `ByoKeyTests` already
injects.

**Learned** Widening a claim is where you find out how many places it has to be
true of. The grep that closed #32 asked which documents said a thing; the grep
that closed this one asked which *call sites* had to earn it, and the honest
answer was one more than the ticket named. Both reviews found the fourth fetcher
independently — the Spec axis by grepping `URLSession` against the new sentence,
which is the check the sentence now deserves every time it is restated.

Also: the transport seam this needed does not exist in production, and did not
need to. `URLProtocol.registerClass` intercepts `URLSession.shared` itself,
scoped by `canInit` to one host, so the test drives the real code path with
nothing in the app that exists only for tests.

---

## 2026-08-18 — "No article text" was an absolute, and the word you select is article text (#32)

**Built** (prose only — no behaviour changed; the three Swift edits are doc
comments)
- **ADR-0006's decision sentence is corrected, and says what it used to say.**
  It read "the opt-in path sends the selected term, the Active Pack's field, and
  its Cluster names. **No article text.**" The second sentence contradicts the
  first: the selected term *is* article text, a fragment of an RSS body bounded
  by `WordSelection.normalize` to six words and sixty characters. It now reads
  "No *passage* of the article", with a dated `**Correction (2026-08-18):**`
  paragraph under it quoting the original. Both halves are the point — quoting
  keeps the record of what was restated elsewhere while it stood, fixing removes
  the sentence that would be restated next.
- **The absolute was in three places, not one.** `PRIVACY.md`'s Explain bullet
  carried it too, and contradicted *itself* five lines later ("the word itself is
  article text, and it is the only article text there is"). Its Go deeper bullet
  carried it as well — and there it is not quite true either: a Concept's name
  may be a word the on-device analysis lifted from something you read. Both
  bullets now make the passage claim, and the Go deeper one says the quiet part.
- **`CONTEXT.md`'s `Egress` entry now carries the shared phrasing**, so the term
  defines the sentence every other document has to match: *no passage of what you
  are reading leaves, and a word you select is the most of an article that ever
  does*. `README.md` and `ROADMAP.md` already said exactly that — #29's review
  caught them before they landed. The ADR that generated them was the one still
  carrying the absolute.
- **The code said it too.** `ExplainPrompt`'s type comment and its `optIn`
  builder, and `IntelligenceService.define`'s comment, all carried "no article
  text" — the absolute restated inside the very files written to make the claim
  checkable. All three now make the passage claim. The grep is the check the
  documents could not do for themselves.
- **The convention for correcting a landed ADR is written down** in
  `docs/agents/domain.md`, since this is the second correction ADR-0006 has taken
  and the first time the *form* mattered: supersede when the decision changes,
  correct in place with a dated note when the decision stands and a sentence was
  wrong, amend a consequence in place when it turned out narrower than claimed
  (#31 was that third case). It also says a correction touching `Egress` changes
  five documents together, and to grep the old wording across Markdown *and*
  Swift — because doc comments restate these claims too, which is how three of
  them kept this one alive.

**Verified** 251 unit tests green, unchanged — no Swift behaviour was touched.
The check that mattered was a grep across Markdown *and* Swift: `no article text`
no longer appears as a live claim in either. What remains is the correction note
quoting the retired sentence, and dated DEVLOG entries — including the #29 one
three entries below, which already recorded *"'No article text' was not true: the
word you select is article text"* while the ADR that wrote the phrase went on
saying it.

**Learned** Both corrections ADR-0006 has needed were absolutes that were nearly
true — "never reach a model at all" (#31) and "No article text" (#32) — and both
were written by the document whose own diagnosis is *a claim with an exception is
a claim somebody will restate without the exception*. Knowing the failure mode
does not stop you writing it; the bounded sentence has to be the habit. Saying
what **is** sent, and what is the most that ever leaves, survives restatement in
a way that any "no X" does not.

---

## 2026-08-18 — Explain matches the map on spelling, not on meaning (#31)

**Built**
- **ADR-0007, because the sentence was load-bearing.** ADR-0006 accepted a
  quality cost — a word ambiguous inside your own field is no longer separable
  once the excerpt stops being sent — on the grounds that such words are
  "disproportionately words already on the map, which never reach a model at
  all". `ArticleView.explain` matched a Concept by name, case-insensitively and
  nothing else, so **"LoRAs", "low-rank-adaptation" and "RAG systems" each fell
  through to a generation**: on the opt-in path, one more selected word leaving
  the device. A consequence accepted on a mitigation is only as accepted as the
  mitigation is true, so this is an ADR rather than a patch.
- **`ConceptMatch` folds spelling — case, separators, English plurals — and
  stops.** "LoRAs" finds `LoRA`; "low-rank-adaptation" finds `Low-Rank
  Adaptation`. An exactly-spelled name still beats one that merely folds the
  same, so the fold only widens what matches: nothing that opened a Concept
  before opens a different one now. Synonyms and phrases ("RAG systems") still reach a
  model, stated as a test rather than left as an oversight.
- **The rejected option was the more capable one.** Moving the embedding match
  ahead of generating would catch synonyms too — and would put an `NLEmbedding`
  pass on every selection, and would reuse a 0.25 distance threshold chosen for
  *deduping a result the model already returned* to decide *not to ask at all*.
  A false positive there hands the reader a definition of a Concept they did not
  tap, offline, with nothing to signal the substitution.
- **The call site is the claim, so the call site is tested.** `ExplainRoute`
  lifts the decision out of the view: map first, model second, with `canDeepen`
  asked *after* the map, so a word you already have is explained on hardware
  that can explain nothing. #29's own review had found tested builders behind an
  untested call site (`1f8334e`); this is the same shape, caught before shipping.

**Verified** 251 unit tests green, 12 of them new — 8 in `ConceptMatchTests`,
4 in `ExplainRouteTests`. The `-es` rule went red first on a real case, not a
hypothetical: a stem test of a single "s" took "databases" to "databas" and lost
`Vector Database`. It now strips "es" only after stems that cannot take a bare
"s" ("ss", "x", "z", "sh", "ch"), so "losses" → "loss" and "databases" →
"database". Both halves mutation-checked: neutering `singular` to return its
word unchanged turns five assertions red, and dropping the exact-match
preference from `first` turns the tie-break test red on its own.

**Learned** Over-folding and over-matching fail differently, and that asymmetry
is the whole design. The fold runs on *both* sides of the comparison, so folding
too hard produces a wrong answer only where two Concept names fold together — a
map that would already confuse its reader — while an embedding threshold is
one-sided and fails silently, in the direction of showing a definition nobody
asked for. A rough plural rule is acceptable where a similarity score is not.

---

## 2026-08-18 — A skipped step is now a failure, not a green run (#30)

**Built**
- **Every journey declares its steps, and a step that does not run fails.**
  `JourneyLedger` and `ScreenshotEvidence` (`Tests/Support/`) are the
  bookkeeping: a journey lists its steps up front, `snap()` records one and
  writes its PNG, and `finish()` names every declared step that never ran, every
  step that ran without being declared, and every screenshot that is not from
  this run. `Journey` (`Tests/UITests/`) wraps that around `XCUIApplication`.
- **The bookkeeping has its own tests, in the *unit* bundle.** `Tests/Support` is
  compiled into both test targets, so the 13 tests that cover "a required step
  that never ran is named" and "a file left over from an earlier run is not
  evidence" run in 0.02s instead of three minutes. Both were mutation-checked —
  with `missing` stubbed to `[]` and the staleness comparison forced false, five
  and one of them go red respectively.
- **Screenshots are checked like evidence.** Each journey deletes its own PNGs
  before it starts and asserts, on writing and again at the end, that the file
  exists, is non-empty and post-dates the run. #26 was cracked by noticing that
  `4-marked-known.png` was four days old — by comparing file timestamps by hand.
- **15 `if element.exists` branches became assertions; three are declared
  optional and say why.** Only one of the three is skipped in a normal run —
  the frontier Concept's related-Concept jump — and it is announced in the log
  and the result bundle rather than passed over. Both related-Concept branches
  also assert that the sheet's "Related concepts" section and its chips agree,
  so a section promising jumps and offering none is a failure.
- **A planted Article (`-uitest-seed-article`).** The store wipe made the *store*
  known; it did not make the *reading* known. Analysis attaches Concepts by
  matching the Pack's vocabulary, so whether the newest Article had a Concept
  chip depended on what the news said that morning — and on 2026-08-18 it said
  nothing on the map, which is how the whole concept-sheet block had been
  skipping. `UITestSupport` now plants one unanalyzed Article naming seven
  flagship-Pack Concepts, and the app's own analysis is still what finds them.
  It is planted **already read**, because `rebuildCoreadLinks` scores *readings*
  — without one in the store, the Concepts on that sheet are Co-read with
  nothing and `3b-related-concept-jump` could never run. A step that can never
  run is not a step, so the reading is planted and the step is required.
- **47 `sleep()` calls became 0.** Waits name their condition: the feed header's
  own "Syncing…", the arXiv button's own "Added N fresh articles ✓", a Concept
  that has become Known, a tab that has become selected. Where the thing being
  waited for is an animation, `settle()` returns as soon as two consecutive
  frames match and prints when it gives up — the full map is still drifting at
  three seconds and says so.

**Verified** The suite as it stood was run first, green in 191.2s — and five of
its documented steps did not run in it. Their PNGs kept the dates of runs one to
five days earlier (`3-concept-sheet`, `3b`, `3c` from 17 Aug 16:52,
`4-marked-known` from 17 Aug 15:21, `5b4` from 13 Aug), so the previous day's
green run had skipped four of them too. The timestamps are the whole argument,
and they are exactly what nobody was looking at.

The rewritten suite is green with every required step run and the one skipped
step reported: **187.5s against the baseline's 191.2s**, while doing five steps
more than it did (190.1s on the full scheme, still under). Three of the four
tests are individually faster (16.9 vs 21.0, 39.0 vs 46.0, 19.0 vs 20.9); the
core journey is 112.6 against 103.4 because it now walks the block it used to
skip. 239 unit tests pass in 14.8s, and
Release still builds with the test hooks compiled out.

**Reviewed, then changed** The two-axis review earned its keep. The `Standards`
axis caught an unused `FileManager` seam in `ScreenshotEvidence` — ADR-0006
decided against exactly that ("a seam bought for a hypothetical is one more
thing to maintain") — and three constants hand-mirrored between the app and the
journeys under "if one changes, change both" comments. `Tests/Support` compiles
into the unit bundle, which *does* link the app, so `UITestLaunchTests` now
asserts the copies match instead of asking the reader to remember, and a third
test checks the planted Article still names at least five Pack Concepts. The
`Spec` axis caught the sharper one: `3b` and `5b4` were both declared optional
for a reason that is *always* true, so the coverage #30 wanted to save was still
evaporating — loudly, but evaporating. Planting the reading fixed half of that;
the other half is a defect in the Concept sheet, recorded below. Also gone: an
unreachable `else` in the import-picker step whose written reason described a
case the assertion above it had already ruled out, and a bare
`if action.exists { action.tap() }` in the quiz loop — the one branch left in
the file that was the exact shape the issue names.

**Flagged, not fixed: the Concept sheet ignores Semantic Links.**
`ConceptSheetView.relatedConcepts` reads `ConceptLink` only, so "Related
concepts" is empty for any Concept your reading has not joined to another.
ADR-0002 computes Semantic Links at install precisely so day one is not
"unconnected dust" — the map draws them, the sheet does not. That is why
`5b4-related-concept-jump` is optional, and it is a defect in the sheet rather
than in the journey: filed as **#33**, which carries "this step becomes
required" as one of its acceptance criteria.

**Learned** Two things. **The wipe was only half the state**: #26 made the store
known and everyone (this log included) treated the journey as deterministic
afterwards — but the feed is fetched from the internet at launch, so the
*reading* was still whatever the morning brought. A test whose subject arrives
by RSS is a test whose steps are optional. And **a conditional is a claim about
the world that nobody reads**: `if element.exists` said "this might not be here"
to no one, and the four steps it was silently skipping cost four days of a stale
screenshot going unnoticed. Saying it in a declaration, with the reason, turns
the same claim into something the run can print and the reviewer can argue with.

---

## 2026-08-18 — Explain now sends your Pack, and a test says so (#29)

**Built.** The decision from the entry below is in the code. `ExplainPrompt` is a
new pure type that builds both Explain prompts as data; `IntelligenceService.define`
asks it for one instead of assembling a string at the call site.

- **The opt-in path sends the term, the Active Pack's `field`, and its
  `clusterOrder`** — `Term the reader selected: LoRA / The field they are
  studying: AI Engineering / Areas of that field on their map: …`. No article
  text. Both values were already on `ActivePack`, so this needed no new data and
  no new fetch: `define` is already `@MainActor` and reads `ActivePack.inUse`.
- **The on-device path still sends the ±220-character excerpt**, and its
  instructions still say to use it. Two paths, two prompts, on purpose.
- **The system prompts diverged too, not just the payloads.** The opt-in one had
  to stop saying "use the excerpt to disambiguate" — there is no excerpt — and it
  now says the model is told the reader's field *and nothing about the document
  the term came from*. The injection rule is built per path for the same reason:
  a shared wording that mentioned "an excerpt" would invite the model to ask for
  one. That was a real red test, not a hypothetical — the first version shared
  one rule string and the exactness test caught the word.
- **The Cluster list is capped at 12.** A Pack author picks these so the count is
  not truly unbounded, but a payload that is a promise needs a ceiling, and the
  first Clusters carry the field's shape anyway.
- **Empty field or Clusters drop their line** rather than sending a blank one. A
  Pack is data and an imported one need not fill everything in; the model gets
  less signal, not a malformed prompt.

**What the review changed, which was the interesting half.** The first version
had pure, well-tested prompt builders and a *call site nothing covered*: swapping
the opt-in branch to `ExplainPrompt.onDevice` — one line, the exact #29
regression — left every test green. Tested builders were not the same thing as a
tested payload. So the tier became a value: `ExplainTier.choose(modelAvailable:hasKey:)`
and `ExplainPrompt.forTier`, called once in `define`, with the prompt and the
transport both following from the answer. `.optIn` is deliberately *handed* the
excerpt and must ignore it, which is what the test asserts. That mutation was then
run for real: red, three assertions, reverted.

Two more from the same review. The degradation test's skip branch asserted
`isModelAvailable || hasAnthropicKey` — which is `canDeepen`'s own definition read
back, so it could never fail; it now cross-checks the property the UI gates on
against the tier the prompt layer picks, two expressions that can actually drift.
And `ExplainPrompt.maxClusters = 12` collided with `PackFile.maxClusters = 10`,
which the validator already enforces — one ceiling now, the validator's.

**Verified** 223 unit tests pass, and the seam was mutation-checked rather than
assumed.

**The documents overclaimed, and the review caught that too.** "No article text"
was not true: the word you select *is* article text. Three documents now say what
is actually true — no *passage* of what you are reading leaves, and a word you
deliberately select is the most of an article that ever does. Fixing it by
restating the absolute would have been the #29 failure repeated inside the commit
that closes #29. `IntelligenceService`'s own file header still read "Nothing
leaves the device" — in the one file that owns the `AnthropicClient` call — and
onboarding still promised it unqualified where Settings already qualified it.
Both corrected.

**Learned** The seam was worth more than the fix. Changing the payload was twenty
lines; what took the failure off the table was that prompt construction is now a
pure function over the term and the Pack, so *what leaves the device* is a value
a test can hold. The `AnthropicClient` *call site* stays non-injectable
deliberately (ADR-0006): transport was never what anyone got wrong, and the seam
that would have caught this is the one that got built — though the first attempt
at it stopped one level too shallow, and only a review that asked "what one-line
change would this miss?" found the gap. The documents were the other half:
`PRIVACY.md`, `README.md` and `ROADMAP.md` now say the same thing as the code,
and ROADMAP records the fallback-first precedence rather than listing two
absolutes and leaving the collision to be rediscovered.

**Correction (2026-08-19):** the paragraph above read "`AnthropicClient` stays
non-injectable deliberately" and named the type, which was never true — the type
has taken a session since `e199533`, and only the `IntelligenceService` call site
has no seam (#34). Corrected in place rather than left as a dated curiosity,
because this was the strongest form of the claim ADR-0006 was corrected for: it
reads as a licence to delete `AnthropicClient.session`, which does not fail a
test but fails the build. What was written here on the day is otherwise
untouched.

---

## 2026-08-18 — Explain will disambiguate from your Pack, not from the article (#29)

**Decided, not yet built.** A grilling session settled #29, which #16's audit had
raised and left open. Recorded as
[ADR-0006](docs/adr/0006-explain-disambiguates-from-your-pack-not-from-the-article.md)
and a new `Egress` entry in `CONTEXT.md`; the code and the document corrections
are the implementation ticket.

- **The opt-in path will send the term, the Active Pack's field, and its Cluster
  names** — no article text. The reader's own map does the disambiguating the
  ±220-character excerpt used to. Anthropic learns "someone studying AI
  engineering asked what LoRA means" and never sees a document.
- **The on-device path keeps the excerpt**, deliberately. Nothing leaves the
  device there, so the better signal is free. Two paths, two prompts, on purpose.
- **Where fallback-first and the privacy stance conflict, fallback-first wins.**
  Both were listed as absolutes, which is how they came to contradict each other
  unnoticed. Dropping Explain on hardware without Apple Intelligence was the
  cleanest privacy answer and would have deleted the feature on the iPhone 14 Pro
  this app is actually read on — the device that is the reason the opt-in path
  exists.
- **`Egress` is now a term**: the closed, enumerated list of what leaves the
  device. The stance had no name, so "on-device by default", "nothing leaves the
  phone", "concept name/definition only" and "opt-in exception" were four
  phrasings of it that nobody could check against one another.
- **arXiv stays and joins the list** — a search term reaching a search API is the
  feature working, and proxying it would need the first-party server the product
  does not have.

**The cost, taken knowingly.** A word ambiguous *inside* the reader's own field —
"bias" statistically against "bias" in fairness — stops being separable, where the
sentence would have separated it. The field resolves the common collisions, and
the sentence-level cases are disproportionately words already on the map, which
never reach a model: `ArticleView.explain` matches an existing Concept first and
returns offline.

**Learned** Two things the interview surfaced that reading the code had not.
The first is that **the decision was upstream of the fix**: the issue offered
three options, and all three took "send an excerpt or don't" as the question,
when the real question was what the promise protects. Once that was *egress*
rather than *any model seeing article text*, a fourth option appeared that none
of the three had — use the Pack. The second is that **the missing word was the
root cause**. `CONTEXT.md` has had 17 precise terms and nothing for the privacy
stance, so four phrasings of it drifted apart across four documents with no
way to notice. The map has a name for everything the reader can see and had none
for the promise the product is built on.

---

## 2026-08-17 — The journey's verdict came from leftover data, not from the code (#26)

**Built**
- **`UITestSupport`** (`#if DEBUG` only) — a `-uitest-reset-store` launch argument
  that empties every model type and clears the seeding defaults before the first
  frame, so a journey starts from a known install. This had to come *first*: the
  bug could not be diagnosed without it, because the diagnostic loop kept
  mutating the state it depended on. Deletes row by row, not with
  `delete(model:)` — a batch delete does not maintain inverse relationships.
- **The core journey dismisses the Concept sheet through the affordance built for
  it** (`closeSheet`), not `app.swipeDown`. All four journeys now start from a
  wiped store, and the journey asserts the sheet closed and the tab became
  selected, so a swallowed tap names its own step.
- **A new guard, `testConceptSheetDismissesWhileScrolled`** — scrolls the sheet,
  then dismisses it, and checks the tab bar is live afterwards. It locks the
  invariant the fixed journey now leans on, and it asserts the sheet *did* scroll,
  so it cannot pass by not exercising the case.

**How it was actually found.** The reported cause — `swipeDown` absorbed by the
sheet's inner `ScrollView` — turned out to be **half right, and the missing half
was the whole bug**. A 15-second probe against a frontier Concept's sheet showed
`swipeDown` dismissing it perfectly. Only after scrolling the sheet first did the
probe go red, with the journey's exact symptom:
`sheetWasScrollable=true sheetStillOpenAfterSwipeDown=true knowledgeTabReached=false`.
So the gesture is *conditional*: it dismisses a sheet at scroll-top and merely
scrolls one that is not. Which is why the journey's fate depended on data — a
Concept with 17 Articles fills the sheet, XCUITest scrolls a row into view to tap
it, and the drill-through leaves the offset non-zero by the time line 81 swipes.

Then the loop broke the same way the journey had: the probe that was red twice
came back **skipped**, because an earlier probe had opened an Article, marked it
read, bumped Mastery and consumed the cluster's Frontier. Diagnosing a
state-dependent test with a state-dependent loop does not work, and that is what
forced the reset hook to be built before the fix rather than after.

**Verified** The full journey suite twice back to back, four tests green both
times (~193s each) — consecutive runs agreeing is the actual claim, since a
single green run is what this bug always produced. 211 unit tests still pass, and
Release still builds with the hook compiled out. Proof the wipe really wipes:
`10c-source-offer.png` now gets written, meaning the Pack-switch journey finally
exercises its source-offer branch instead of finding nothing left to offer.

**Learned** A gesture that competes with a scroll view is not a dismissal, it is
a coin flip weighted by content height. And the deeper one, filed as **#30**:
this suite has **15 branches guarded by `if element.exists`**, each of which
skips its own assertions and leaves the test green. That is how
`4-marked-known.png` went stale on 2026-08-13 and stayed unnoticed for four days
— the journey was passing while a documented step had silently stopped running.
Three defects today were the same shape: a test that could not fail. The stale
screenshot was the clue that cracked #26, and it was only found by comparing file
timestamps by hand.

---

## 2026-08-17 — CareerPulse is retired, and the port is closed (#16)

**Built**
- **ADR-0005 accounts for CareerPulse file by file.** ADR-0001 decided the
  retirement two and a half weeks ago but never took the inventory, so "retired"
  and "abandoned mid-port" were indistinguishable from this repo. Taken against
  `af8ab0c` by comparing tracked files: thirteen existed only there, and each is
  now *brought across*, *tracked*, or *dropped* with a reason.
- **The security tests came across, and they were the thing that mattered.**
  `KeychainStore` and `AnthropicClient` were back-ported on 2026-07-14 **without
  their tests**, and the XXE hardening landed the same day the same way — three
  shipped security-relevant behaviours whose only coverage sat in the repo being
  retired, against this repo's own standing testing gate. Now
  `Tests/UnitTests/ByoKeyTests.swift` (Keychain round trip, Anthropic request
  shape, 401, and a 200 carrying no text block) plus one test in
  `RSSParserTests`.
- **`PRIVACY.md` was rewritten, not copied** — and then rewritten again, because
  the first draft was wrong in the same way its predecessors were. The original
  described a product that generates Packs, probes suggested feed URLs and shows
  a regulated-fields banner, so those claims came out. But the draft then
  repeated what `README.md` and `ROADMAP.md` both said: that the BYO-key path
  sends a Concept's name and definition and **never article text**.
  `/code-review`'s Standards axis read the claim against the source instead of
  against the other documents, and `IntelligenceService.define` sends a
  ±220-character window of article prose on exactly that path — has done since
  Explain started using the same client. Also undisclosed: `TopicSearchService`
  sends a Concept name to `export.arxiv.org`, a third outbound host. Both are now
  described; **#29** carries the decision of whether the excerpt should be sent
  at all, and the README and ROADMAP claims were corrected to stop asserting
  something false in the meantime.
- **Three issues filed, not two.** The privacy finding became #29 because it is
  not a wording call: either Explain stops sending the excerpt, or "nothing
  leaves the phone" acquires a caveat. That is a product decision and belongs in
  an ADR.
- **ROADMAP Horizon 5 item 16 said the wrong thing** — it described exporting
  the Pack so two apps could coexist, the option ADR-0001 rejected. Rewritten,
  along with item 17 ("validate in CareerPulse first" — there is nowhere to
  validate but here now). The dropped theme palettes are pointed at from
  Horizon 4 item 12 so they are findable rather than lost.
- **What the inventory turned up, as tickets.** **#27**: `PackDraft` and
  `PackGenerator` were on ADR-0001's port list and never ported, with no ticket
  covering them — the one place the port was genuinely incomplete rather than
  deliberately narrowed. **#28**: `TopicSearchService` still has no response size
  cap, unlike both its siblings. **#29**: the privacy claim above.

**Verified** 211 unit tests in 18 suites pass (206 + 5 new). The two ported
suites were **mutation-checked** rather than trusted for being green: removing
`SecItemUpdate` from the Keychain save path turns the round trip red, and
renaming the `x-api-key` header turns the request-shape test red. The Keychain
suite really does run here — the simulator's Keychain is reachable, so its
entitlement guard is not silently skipping the whole test.

**Learned** A test can be green from the day it is written and never have been
able to fail. The ported XXE test asserts that an entity payload yields no file
contents — but flipping `shouldResolveExternalEntities` to `true` leaves it
green, because a `Data`-backed `XMLParser` never fetches the external resource
either way (checked against an external-DTD payload too; the flag only gates the
declaration callback). Worse, it asserted only through `allSatisfy` over an array
that is empty for this input — vacuously true twice over. Kept as a regression
guard on the outcome, with the limit written down instead of implied, and an
`isEmpty` assertion that can actually fail.

And the sharper version of the same lesson, from #29: **three documents agreeing
with each other look like corroboration and are one source.** README, ROADMAP and
a DEVLOG entry all said "never article text". Each was written from the one
before it, none from the code, and the claim was false for weeks in the document
a reader would trust most. The review caught it only because it was told to check
prose against source rather than against precedent.

The general shape: **a retirement is an inventory, not an announcement.** Every
item on the dropped list was easy to justify once written down, and impossible to
find while it wasn't.

---

## 2026-08-17 — Two halves that disagreed about case, and a crash loop from a file (#22)

**Built**
- **The validator now compares Concept names without case**, because the
  installer always resolved them that way. `PackValidator` rejected duplicates
  on the exact string, so a Pack declaring both `"RAG"` and `"rag"` passed;
  `PackInstaller` then resolved both onto one stored row (`byExactName` falling
  through to `byLowerName`), and wrote `conceptNames` naming that row twice.
  Two halves of the same rule, disagreeing — the file was valid by one and
  ambiguous by the other.
- **`topologicalOrder` tolerates a name it has already seen.** Both its indexes
  were built with `Dictionary(uniqueKeysWithValues:)`, which *traps* on a
  repeat. It is reached from `nextDot`, so the trap fired inside the importer
  and then on every launch that drew the next-dot banner: an unrecoverable
  crash loop, triggered by an imported file and surviving app restarts. Now
  both indexes keep the first mention and let the repeat collapse.

- **A stored record is now read as naming each Concept once**, at the point it
  is read rather than at the one call site that happened to crash.
  `/code-review` made the case: tolerating the repeat inside `topologicalOrder`
  fixed the trap and nothing else, so the same repeat still inflated the pack
  library's "N concepts" and the side-quest total, and `exportActivePack` still
  emitted it as two identical `PackConcept`s — a share file the *new* validator
  refuses to import. One `namedOnce` on the way out of the record fixes the
  ordering, the counts and the export together.
- **A rejection now names both spellings.** `duplicateConcept` carried only the
  second, so a file holding `RAG` and `rag` was reported as "two concepts named
  'rag'" — an author searches, finds one entry, and concludes the error is
  wrong. It carries both now, and words itself differently when the two are
  genuinely identical.

**Why both guards, when the first one closes the door.** The validator keeps the
bad file out from here on; it does nothing for a record already written to a
reader's store by a build that shipped without it. Those records are read at
every launch, so every path off one has to degrade rather than take the app
down — a recovery path, not a redundant check. The reproduction is exact: the
test crashed with `Fatal error: Duplicate values for key: 'rag'` before the fix.

**Note on what did *not* change.** Case-insensitive *resolution* is deliberate
and stays — a Concept the reader's own reading created as `rag` keeps its name,
its Mastery and its history when a Pack calls it `RAG`
(`installReusesCaseDifferingConcept`). The bug was never that resolution folds
case; it was that validation did not.

**Verified** 206 unit tests pass, including three new ones: a case-differing
duplicate is rejected naming both spellings, a record holding a name twice still
yields a path order, and such a record reports one Concept and exports a Pack
that re-validates. The review also checked that nothing legitimate is newly
rejected — no bundled pack, compiled `KnowledgePack` or test fixture contains a
case-differing pair.

`testCoreJourney` fails at "no cluster cards" — **pre-existing**, confirmed by
stashing this work and re-running on a clean tree at `b0f4157`. Filed as #26
with the diagnosis: the concept sheet is never dismissed, because `swipeDown` is
absorbed by the sheet's inner `ScrollView` and the journey ignores the
`closeSheet` button that exists for it. The screenshot proves it — the file
saved as `5-cluster-overview.png` is byte-identical to `3-concept-sheet.png`.
The deeper fault is that this journey alone runs against accumulated simulator
state, so what it asserts depends on what previous runs left behind.

**Learned** A validator and its consumer have to agree on what makes two things
the same thing. Where they disagree, the gap is not merely a bad message — it is
exactly the input that reaches code trusting a guarantee it never got. And the
first fix for such a gap is drawn too tight by default: I hardened the line that
crashed, when the untrusted value needed normalising at the point it is read.

---

## 2026-08-14 — Acting on the review: a Co-read Link now means what the glossary says

**Built**
- **Co-read Links come from articles you actually opened.** `rebuildCoreadLinks`
  had no `isRead` filter, so it wired the map from every *cached* article —
  and analysis attaches Concepts to all of them, read or not. `CONTEXT.md` has
  always said "Concepts you have met together in the same **reading**", and
  `isRead` is already the app's definition of reading: the same signal Mastery,
  Lit state and the Streak use. Only Co-read Links ignored it. #10 then put
  "Read together" on the map, which made the wrong semantics user-visible.
- **Not a regression — an inherited one.** The old `linkCooccurring` ran from
  `analyzePending`, which never looked at read state either. What changed is
  that #9 made the fix affordable: before Semantic Links, filtering to
  read-only would have left a new reader looking at dust. Now Semantic Links
  carry day one, so Co-read can afford to mean what it says.
- **The map on screen now redraws when edges change**, not when their *count*
  does. `rebuildCoreadLinks` deletes and reinserts the whole table, which
  routinely lands on the same count with different pairs — so a map open during
  a background analysis pass kept drawing stale edges. Keyed on a hash of the
  endpoints and strengths instead.

**Measured, rather than assumed.** The review also flagged the launch path as
blocking: `rebuildCoreadLinks` runs on the main actor in `TechPulseApp.init`
before the first frame. Measured across three store sizes, it costs **29ms at
300 cached / 100 read, and 44ms at 1200 / 500** — sub-linear, because the
`isRead` predicate filters in SQLite rather than in Swift. That does not justify
an async refactor, and deferring it would open a window where the engines read
an empty map at launch. Pinned with a budget test instead. The genuinely
expensive steps are both one-offs: installing a Pack, and the one upgrade
launch that backfills Semantic Links (~0.4s each).

**Learned** Three of the review's nine findings were in code from this session;
one of those (stale edges) was a real bug my tests could not have caught,
because every one of them called `configure` directly and never went through
SwiftUI's update path. Worth remembering that a unit-tested view model proves
nothing about when the view asks it for anything.

---

## 2026-08-13 — Three kinds of edge, and strength that moves the dots (#10)

**Built**
- **Each connection is drawn as its own kind of thing.** A Dependency is
  solid with an arrowhead, a Semantic Link is dashed and cooler, a Co-read
  Link is a plain line. Two cues each, not one — the dash and the arrow survive
  dark mode and colour blindness on their own, which colour alone would not.
- **Strength moves the dots.** The spring's rest length and stiffness now come
  from the edge, so strongly connected Concepts settle closer together.
  ADR-0002's complaint was that `weight` drove neither line width past 5 nor
  layout distance *at all*; a pair now settles between ~85pt and ~61pt across
  the strength range.
- **One line per pair.** A pair claimed by several kinds is drawn once, by the
  strongest claim — what someone asserted beats what you did, which beats what
  the words resemble. Two lines between the same two dots land exactly on top
  of each other and read as one thicker line, not as two facts.
- **The map has a key**, so the three kinds can be read rather than merely
  looked at, drawn from the same colours the Canvas uses.

**The bug the screenshots caught.** The first light/dark capture had no dashed
lines anywhere. Semantic Links are computed **at Pack install** — and the common
launch installs nothing, because the reader is already on the current Pack
version. So every store written before #9 would never receive them, and the map
would open as exactly the dust the feature existed to end. Only switching Packs
would have fixed it. `PackMigration.ensureSemanticLinks` backfills once, and a
test now reproduces the upgrade path directly. **This would have shipped**: the
unit suite was green, because every test installed a Pack first.

**Verified** 201 unit tests and all three UI journeys pass. Settling measured
before and after: both reach the same frame (238, just inside the existing
240-frame cap), so no regression. Journey captures the map in light and dark,
and at 3× zoom — at overview scale a 141-dot map is dense enough that any line
looks like any other, so a 1× screenshot would have proved nothing about
distinguishability.

**Learned** The second bad test of the day, same shape as #8's: `strengthMoves
TheDots` passed with the strength-driven spring reverted, because under the old
constant spring the two pairs settle **0.001pt** apart and `<` was a coin flip
on where the random start put them. Asserting a *meaningful* gap (>15pt) is what
makes it a test. Both times the mutation found it and the green suite did not.

---

## 2026-08-13 — Co-read Links stop being a hairball (#8)

**Built**
- **`CoreadScoring`** — pure, no store. Turns *readings* (groups of Concepts
  met together) into scored edges. Each of ADR-0002's three grievances against
  the old raw counter became one rule and one test:
  - every pair was linked → pairs form among a reading's **5 principal
    Concepts**, so an 8-Concept article emits 10 edges, not 28;
  - `weight` climbed forever unnormalised → strength is an **association**
    (Dice, tempered by how much reading is behind it), so a Concept that
    appears in everything scores near zero against each partner;
  - the weight was invisible anyway → strength keeps climbing instead of
    saturating at the old width formula's weight ≈ 4.4.
- **Mutual top-6**, the same shape #9 used, so no Concept keeps more than its
  strongest few and a hub can't reassemble itself out of other Concepts'
  shortlists.
- **Co-read Links became derived.** `KnowledgeEngine.rebuildCoreadLinks`
  recomputes the whole table from the reading record — `Article.concepts` plus
  the resume's projects — replacing incremental `linkCooccurring`.

**Why derived, and not just a better counter.** This was the load-bearing
decision. A counter that prunes itself cannot work: pruning a weak pair throws
away the very count that would later prove the pair mattered, so a pair read
together every few weeks would be pruned at weight 1 forever and could never
accumulate. Deriving from the reading record makes pruning free — the evidence
is the articles, which are untouched — so a pair that goes on being read
together earns its way back. It also gets AC 6 for nothing: a store written
before scoring existed is simply recomputed at launch.

**Verified** 189 unit tests pass (176 before). Mutation-tested all three
rules. The density test initially passed *with the group cap removed* — it was
asserting against the very constant it was meant to pin, and mutual top-K was
quietly masking it. Rewritten to assert the exact edge count (10) and that a
reading's trailing Concepts stay unlinked; it now fails at 21 edges without
the cap.

**Learned** A test that references the constant under test can't fail. The
mutation caught it; the green suite never would have. Worth checking any test
whose expected value is computed from production code rather than written out.

**Accepted regression** `IntelligenceService.deepen` no longer fabricates a
Co-read Link between a Concept and the sub-Concepts it generates. ADR-0002 is
explicit that a Co-read Link records what you actually read, and an invented
sub-concept is not that — the same call #4 made when it stopped mirroring
Dependencies. A deepened child now joins the map through the reading that
turns it up. Giving generated Concepts a proper derived edge belongs with #11
or #13.

---

## 2026-08-13 — Semantic Links: the map means something on day one (#9)

**Built**
- **`SemanticLink`, its own model.** ADR-0002's second edge kind, stored apart
  from `ConceptLink` (Co-read) and `ConceptDependency`. Separate rather than a
  flag on `ConceptLink` for one concrete reason: Semantic Links are *derived*
  and get rebuilt on every install, Co-read Links are a record of what the
  reader actually read and must never be thrown away. One table would make
  "recompute the derived ones" impossible to express safely.
- **`SemanticLinker`** — pure, on device, offline, no Apple Intelligence. Uses
  the `NLEmbedding` sentence embedding already present for Concept dedupe. The
  vector source is a parameter, so the graph rules are tested against
  coordinates a test chooses rather than against whatever Apple's model
  believes about AI jargon.
- **`PackInstaller.install` rebuilds the links** the same way it rebuilds
  Dependencies — the Pack owns its derived edges. Links are computed over the
  Concepts *as the store names them*, so an edge can never point at a name no
  fetch would find (the case-sensitivity trap #4 fell into).

**The measurement that changed the design.** The plan was a similarity
threshold. Probing the real Pack first killed it: raw cosine over 68 real
definitions gives a median pair of 0.47, same-Cluster pairs 0.52, and
"Sourdough Bread Baking" scores **0.46** against an AI Pack. There is no
threshold that both connects the map and excludes bread — generous (0.5) gave
909 links with one Concept joined to 53 others, ADR-0002's hairball; strict
(0.65) left 33 of 68 Concepts alone, ADR-0002's dust. Every English sentence is
a bit like every other, and that common component swamps the signal.

What works is judging relatedness two ways at once:
- **rank** on *centred* vectors (each Concept minus the Pack's mean meaning) —
  what makes this Concept distinctive, which ranks neighbours sensibly but has
  no absolute scale;
- **gate** on *raw* cosine, which does have a scale, so a foreign Concept is
  refused;
- **mutual top-5**, which is what actually delivers the readability criterion:
  no Concept can exceed 5 links, whatever the Pack looks like.

Result on the flagship: 119 links, nothing isolated, one connected component,
and all three foreign Concepts left unlinked.

**Verified** 176 unit tests pass (155 before). Both new guards were
mutation-tested rather than trusted: dropping the floor to 0.0 linked all three
outsiders and broke 3 tests; ranking on raw instead of centred vectors
fractured the flagship into 14 islands with 11 isolated dots. `vDSP` over
pre-normalised vectors made the similarity pass 130× faster than the scalar
version (0.86 ms vs 112 ms at N=68), which left the per-Concept embedding call
(~6 ms) as the entire cost: ~0.4 s for the flagship, once per install.

**Learned** Measuring the embedding *before* designing around it was the whole
ticket. The ticket, the ADR and my own first instinct all said "threshold"; 20
minutes of probing showed a threshold cannot satisfy two of the acceptance
criteria simultaneously, and pointed at the fix. Also worth knowing: the CI
simulator has no Apple Intelligence at all (`modelcatalog` errors in every run),
which makes it accidental but genuine proof of the "works without Apple
Intelligence" criterion.

**Not in this ticket** Nothing *draws* these links yet — `FullMapView` and
`ForceGraphView` still query `ConceptLink` only. Rendering three distinguishable
edge kinds with strength driving layout is #10, which ADR-0002 sequences after
this.

---

## 2026-07-31 — Agent skills configured; the tracker gets a vocabulary

**Built**
- **`docs/agents/`** — the config the engineering skills assume, previously
  absent. `issue-tracker.md` (GitHub issues via the `gh` CLI, with the
  wayfinder map/sub-issue/dependency conventions), `triage-labels.md`, and
  `domain.md`. A new root **`CLAUDE.md`** points at all three.
- **The triage vocabulary now exists as real labels.** `needs-triage`,
  `needs-info`, `ready-for-agent`, `ready-for-human` created on the repo;
  GitHub's stock `wontfix` reused as-is. This was the gap that mattered:
  `gh issue edit --add-label` *errors* on a label that doesn't exist, so
  `/triage` would have failed on its first run against a repo that, until
  today, had never had a single issue filed.
- **Single-context domain layout** recorded — `CONTEXT.md` + `docs/adr/` at the
  root. Neither exists yet, and that's deliberate: `/domain-modeling` creates
  them lazily when a term or decision actually needs pinning down.
- **Deliberately not committed.** These files sit in the working tree
  alongside the in-flight dark-mode/widgets/Explain work rather than landing
  as a tooling commit in PR #1's diff.

**Verified** `gh label list` returns all five canonical roles with the intended
colours and descriptions. The four config files are byte-identical to
CareerPulse's, so the hand re-sync between the repos can't skew them.

**Learned** The setup skill's defaults assume a repo that has *used* its issue
tracker. This one never had — issues enabled, zero filed — so the label
vocabulary the docs described was pure fiction until it was actually created.
Writing config that names things which don't exist is the failure mode to watch
for: it reads as done and breaks on first use.

---

## 2026-07-30 — "Explain" on word selection

**Built**
- **Explain on text selection.** The pieces already existed and were never
  connected: `SelectableText` gave native word-level selection, and every
  `Concept` carried a definition — but selecting a word produced *iOS's* menu
  (Look Up / Translate), while TechPulse's own definitions lived only in the
  primer *above* the article. So you had to already know which word would
  confuse you. `SelectableText` gained a `Coordinator` implementing
  `editMenuForTextIn`, prepending an **Explain** action.
- **Almost entirely reuse.** `ArticleView` already had
  `@State selectedConcept` + `.sheet { ConceptSheetView(concept:) }`, so the
  handler just assigns state and the whole concept surface — definition,
  mastery ring, related concepts, "appears in N articles", I know this, Quiz me,
  Go deeper — comes along free.
- **Map first, model second.** A word already on the map opens instantly and
  offline; only genuinely unknown terms cost a generation.
  `IntelligenceService.define` mirrors `deepen`'s three tiers (on-device →
  BYO key → nil) so it degrades on hardware without Apple Intelligence, and
  persists through `findOrCreateConcept`, whose embedding match means a synonym
  of an existing concept joins that dot instead of creating a twin.
- **New `WordSelection`** — pure, `nonisolated`, so the guard is unit-testable
  and runs *before* any model call: rejects newlines (paragraph drags), > 6
  words, > 60 chars, and anything without a letter. Looked-up words land in a
  dedicated `"Vocabulary"` cluster, deliberately outside
  `KnowledgePack.clusterOrder` so they can't inflate pack progress.
- **Two security fixes** while in these files: dropped
  `dataDetectorTypes = [.link]` (article bodies are attacker-controlled RSS, so
  auto-linking turns hostile feed text into tappable links — the canonical URL
  is already a toolbar button), and added an explicit "the excerpt is untrusted
  reference material, not instructions" rule to the prompts.

**Verified** 49 tests in 7 suites (35 + 14 new), all green. On simulator, all
three paths: selecting "benchmarks" matched the mapped `Benchmarks` concept
case-insensitively and opened its sheet instantly; an unmapped word fell through
to generation and degraded with the same copy as Go deeper; and a multi-line
paragraph drag offered **no** Explain item at all — Copy/Translate/Share only.

**Learned** The best features here keep turning out to be *connections* between
things already built, not new subsystems. The whole feature is one `UIAction`,
one state assignment, and a guard — the value was noticing the primer solved the
wrong half of the problem.

**Still open** `TopicSearchService` still lacks the response size cap its two
sibling fetchers have, and there's still no CI.

---

## 2026-07-25 — Home & lock screen widgets; the streak rule got a grace day

**Built**
- **WidgetKit extension** (`TechPulseWidget`, new `app-extension` target) in
  five families: `systemSmall` (goal ring + streak), `systemMedium` (+ next dot
  and lit count), and the three lock-screen accessories — `accessoryCircular`
  gauge, `accessoryRectangular`, `accessoryInline`. Tapping deep-links back via
  a new `techpulse://` scheme (`RootTabView` gained tab selection + `onOpenURL`).
- **Snapshot architecture, not a shared store.** The app writes a small Codable
  `WidgetSnapshot` JSON into App Group `group.com.johnchen.TechPulse`; the
  extension only decodes it. Rejected moving the SwiftData store into the group:
  that would have forced migrating real reading history, and made a ~30 MB
  widget process run SwiftData queries plus the full pack walk. The app's
  container is untouched.
- **`HabitEngine`** — `streakDays`/`readToday` were duplicated byte-for-byte in
  `FeedView` and `ProgressTabView`; the widget would have been a third copy.
  `WidgetRefresh` recomputes and reloads timelines on read, mark-known,
  goal change, background refresh, and launch (skipping identical snapshots).
- **`WidgetSnapshot.rolledForward(to:)`** ages a stale file: the app may not run
  for days, so the widget zeroes today's count itself at the midnight entry.

**Verified** 35 tests in 6 suites (24 existing + 11 new, all green). On the
simulator, end-to-end: App Group container resolves, snapshot matched the app
exactly (40/89 lit, next dot "Linear Algebra"), reading an article moved the
widget 1/3 → 2/3 live, deep link opened the Knowledge tab, and all five families
render in light and dark.

**Learned** A widget is a forcing function for habit-rule bugs. `streakDays`
returned 0 unless you'd read *that day* — invisible in-app (you only see it
after opening) but a home-screen widget would announce "0-day streak" every
morning on a 30-day run. Streaks now survive one unextended day. Also:
`-Simulated.xcent` is where simulator entitlements actually live; the entitlements
baked into the binary read empty and look alarming but aren't.

**Deferred** Live Activity, deliberately — a streak isn't a time-bound event.
Reasoning and the reading-session alternative recorded in ROADMAP.md item 5.

---

## 2026-07-19 — Concept-sheet navigation, chip contrast, Data Science sources, feed hardening

**Built**
- **Concept sheet became a navigation surface** (user request): the sheet now
  hosts its own NavigationStack — related-concept chips push the sibling
  concept's page ("tap to jump" across the map without leaving the sheet),
  article rows push the full ArticleView, and drilling in auto-expands the
  sheet to full height. Article list capped at 10 (was 4) with chevrons.
- **Second dark-mode contrast bug**, same shape as Settings: the selected
  feed category chip was `.white` text on `Theme.textPrimary` — white-on-white
  in dark mode. Fixed with the inverted-chip pattern (`Theme.card` text), now
  consistent with onboarding chips.
- **New sources, verified live before shipping** (curl: 200 + items):
  Kaggle Blog + KDnuggets under a new **Data Science** tag, TechCrunch — AI
  under Industry. Source seeding is now **incremental** (insert-by-URL), so
  app updates deliver new feeds to existing installs — previously seeding
  only ran on an empty table, meaning nobody updating would ever get them.
- **Feed fetch hardening** (template §6): https-only guard + 5 MB response
  cap on feed downloads (untrusted input; caps memory). Swift 6 gotcha again:
  the cap constant needed `nonisolated` to be readable from the task group.
- UI journey now drills the sheet deterministically via the frontier card
  (related-jump + article-row + close), so this UX has regression coverage.

**Verified** 21 unit tests + journeys green on the iPhone 17 sim in dark mode;
screenshots confirm readable selected chips, the Data Science tag populated
with KDnuggets/TechCrunch content on an *existing* data set (incremental
seeding), and the sheet jump: MLX → tap PyTorch chip → PyTorch page with back
button at full height. Installed on the iPhone 14 Pro.

**Follow-up (same day):** the Data Science tag arrived empty on the device —
three compounding causes, each now fixed:
1. Kaggle's Medium blog **died in 2020** — replaced with the live r/kaggle
   Atom feed and added a `retiredSourceURLs` mechanism that removes dead
   seeded sources from existing installs.
2. Reddit **403s default CFNetwork user-agents** — feed requests now send a
   descriptive `TechPulse/1.0` UA (plus a Reddit-style Atom fixture test:
   `t3_` ids, offset dates, html content — 22 unit tests now).
3. The daily 30-article cap was **already spent** before the update, so new
   sources starved until tomorrow — brand-new sources now bootstrap up to 5
   articles outside the cap (this also rescued DeepMind's quiet feed).
Also: **Data Science knowledge cluster** (8 concepts: EDA → features/CV →
GBT/ensembling → Kaggle Competitions, wired into Probability & Statistics),
`Class Imbalance` migrates from the resume seed into the new cluster, and
pack seeding is now **versioned** (`packVersion`) so existing installs merge
new pack content on update instead of being stranded by a one-shot flag.
Verified in the sim DB: r/kaggle = 5 fresh community posts after a forced
sync on an existing install.

**Also (same day): per-topic article discovery.** Topics the feeds never
cover ("Appears in 0 articles") can now pull content on demand:
`TopicSearchService` queries the arXiv API (Atom — the parser already speaks
it) for the newest papers matching the concept name and files them as
articles tagged to the concept, outside the daily cap (user-initiated, like
Go deeper). "Find fresh articles on arXiv" button shows in the concept sheet
whenever a topic has < 3 articles; separator-safe query builder
("LoRA / QLoRA" → quoted phrase) with 2 unit tests (24 total). Journey drills
it via the frontier card: MLX went 0 → 3 real papers in the screenshot.
Plus: Apple ML Research feed seeded (Research) — the authority source for the
On-Device AI cluster.

**Also (same day): Hot Topics radar.** The pack was strong on curriculum but
silent on the news cycle — no Vibe Coding, no Reasoning Models, no video
generation. Added a **Hot Topics cluster** (packVersion 3, 10 dots: Vision
Language Models [migrates from the resume seed, stays green], Reasoning
Models, Vibe Coding, World Models, Synthetic Data, Open-Weights Models,
Small Language Models, Diffusion Models, AI Video Generation, Humanoid
Robotics) wired into pack prerequisites, plus **Stage 8 · Staying current**
on the learning path. On the Feed, a **flame "Hot topics" chip** filters to
articles that either carry a Hot Topics concept or textually mention one
(alias list in KnowledgePack — works before analysis runs). Journey covers
the toggle; screenshot showed the filter surfacing AI-agent, robotics, and
agentic-AI stories from the live feed. 68 pack concepts total. (Swapped the
🔥 emoji for SF Symbol `flame.fill` — the sim rendered the emoji as a
placeholder box in chips.)

**Learned** An inverted chip (`textPrimary` bg + `.white` text) is a
dark-mode landmine — grep for the pattern after any theme change; two views
had it. Seed-only-when-empty silently strands existing installs: growth data
needs an upsert path, not an install-time path — the same lesson three ways
(sources, pack concepts, and the daily cap all needed an "existing install"
story). And check a feed's newest-item date before shipping it: a 200 with
items can still be a dead publication.

---

## 2026-07-17 — Adaptive dark mode, cluster-tree zoom affordances, graph perf, privacy-claim reconciliation

**Built**
- **Adaptive dark mode.** A device screenshot showed Settings half-broken in
  dark mode: system pieces (nav title, list rows) flipped dark while the
  hardcoded light tokens didn't — white "Settings" on a light background.
  Every `Theme` surface/text token is now adaptive via a `Color(light:dark:)`
  trait initializer; the three mastery state colors stay mode-constant on
  purpose (semantic vocabulary, color-blind-safe lightness order in both
  modes). All 41 stray view hexes were routed through new semantic tokens
  (ink scale, learning/known tint + border, track, danger, graph strokes),
  consolidating near-duplicate blues/greens along the way. The About footer's
  absolute "nothing leaves your iPhone" gained the BYO-key qualifier in-app.
- **Test-coverage gap closed**: the UI journey never screenshotted Settings —
  the one screen without capture was the one that shipped broken. The journey
  now snaps Settings top + scrolled footers. Also `GENERATE_INFOPLIST_FILE`
  for both test targets in `project.yml` (Xcode 26.3 stopped defaulting it).
- The cluster dependency tree ("what to learn next") already inherited
  `ForceGraphView`'s pinch-zoom, but silently — no "pinch to zoom" hint and,
  worse, no recenter, so a zoom/pan was a one-way trip until you left the screen.
  Added the hint to the legend and a top-right recenter button (same
  `.id(graphReset)` reset the full map uses).
- **Graph CPU fix** (from an on-device trace, below): `GraphSimulation.step()`
  was the #1 hotspot because the force sim never settled — a too-tight
  `maxSpeed < 0.05` threshold let sub-pixel jitter pin the O(n²) physics at 30fps
  forever. Added a hard 240-frame settle cap (net is visually done in ~3s, so no
  visible change) and cached the per-frame label-priority sort (rebuilt only on
  configure / frontier change).
- Reconciled the docs with the BYO-key reality: "no data leaves the device" is
  now "on-device by default, one opt-in exception" across README, Build-Spec §11,
  and Template §6 — only concept name/definition/cluster (never article text) goes
  to Anthropic, under the user's own key, so the "Data Not Collected" label still
  holds. Refreshed README milestones (was frozen at M6, missing four days of work).

**Verified** Full suite (21 unit + 2 UI journeys) green on the iPhone 17
simulator in **dark mode and again in light mode**; per-screen journey
screenshots reviewed in both — feed, article, cluster tree, full map,
progress, quiz, and the new Settings captures all legible. Rebuilt/reinstalled
on the physical iPhone 14 Pro (team H6V64XZ8VA); app launched on device. Real
10s on-device CPU trace (`xctrace record --template 'CPU Profiler'`) confirmed
`step()` as the top symbol pre-fix. Clean before/after still pending — needs
the app held on the graph screen for both traces.

**Learned** A feature can ship "working" yet read as broken purely for lack of an
affordance: the tree zoomed all along, but with no hint and no undo it felt like it
didn't. Docs are a shipping surface too — a privacy sentence copied into App Store
copy has to track the code, not the original intent. And a force-directed sim needs
an explicit stop condition, not just a settle threshold, or it burns battery idle.

---

## 2026-07-14 — BYO Claude key unlocks Go deeper (back-port from CareerPulse)

**Built** Added `KeychainStore` + `AnthropicClient` and wired the BYO-key path
into "Go deeper": on devices without Apple Intelligence (John's iPhone 14 Pro),
adding your own Claude API key in Settings → AI engine unlocks concept
expansion. Key lives in the Keychain only, used directly with Anthropic.
Also hardened the feed parser against XXE (external entities disabled) and
added an entitlements file.

**Verified** 21 unit + 2 UI journeys green.

---

## 2026-07-13 — Semantic zoom + readability round (`24209c1`, `ab409bc`)

**Built**
- Full-map labels are collision-culled (priority: frontier, then mastery) —
  no overlapping text at any zoom.
- Tap-a-dot **glossary strip** under the map: name, mastery chip, definition,
  "Details ›" — quick keyword review without leaving the map.
- **Full-text fetch**: articles that arrived as feed snippets now pull the
  real story from the publisher page (heuristic readability: `<article>`
  paragraphs), then regenerate the on-device summary from real text.
- **Semantic zoom** (user's design insight): zooming in spreads positions
  while dots/lines/labels keep constant screen size — overview may overlap,
  zoom always resolves it. Past 1.8× every dot gets a label. Max zoom 5×.
- Settings headers → heavy near-black; streak pill on Progress header.

**Verified** 21 unit tests (4 new extraction tests) + 2 UI journeys.
Simulator screenshots confirmed a decluttered map and a complete Verge
article fetched in-app.

**Learned** Swift 6 strict concurrency flags pure helpers inside `@MainActor`
enums — mark them `nonisolated`. Fresh installs made every dot "recent"
(all pulsing); recency must exclude the initial seeding batch.

---

## 2026-07-12 — Habit system, Lego-blocks UX, Go deeper (`6714005`, `4f1d173`, `b2bb783`)

**Built**
- **Atomic Habits reading system**: 30 fresh articles/day intake cap (newest
  across all feeds win), daily goal card (tiny default: 3; ring + streak +
  goal-met celebration + haptic), goal picker in Settings.
- Full map became a **cluster archipelago** (each topic an island with a
  faint label) replacing the hairball; "Full map — one net" entry card.
- Article **concept primer** ("know these before you read") with definitions;
  word-level selection via UITextView (SwiftUI selects whole blocks only);
  original-link storage + Safari/Share toolbar buttons; snippet footer for
  publishers that ship no body text (measured: HF/OpenAI = 0 chars,
  DeepMind ~117, Verge ~724, VentureBeat ~14k).
- **"Go deeper"**: on-device AI expands any concept into 3–5 linked
  sub-concepts on its island — the "pull" direction of learning. New dots
  ripple for 24h.
- First install on the physical iPhone 14 Pro (command-line signing:
  team H6V64XZ8VA + devicectl).

**Learned** RSS body length is a publisher choice, not a bug. iPhone 14 Pro
(A16) has no Apple Intelligence → fallback paths must be first-class; BYO
API key (CareerPulse U4) will unlock generation there.

---

## 2026-07-07 — Full build day: M1→M6 + Knowledge Pack + polish (16 commits)

**Built** (from spec `TechPulse-Build-Spec.md` in one continuous run)
- **M1** skeleton: SwiftData models, 4-tab navigation, seeded feeds, design tokens.
- **M2** feed pipeline: tolerant RSS/Atom/RDF parser, offline cache,
  article view, BackgroundTasks refresh.
- **M3** on-device intelligence: Foundation Models summaries + concept
  extraction with @Generable; NaturalLanguage fallback.
- **M4** knowledge engine: mastery scoring (read +0.1 / known 1.0 / quiz +0.3 /
  decay −0.05·mo), embedding dedupe, concept sheet with "I know this".
- **M5** force-directed knowledge graph (TimelineView + Canvas) + Swift Charts.
- **M6** quiz mode (question card → result with mastery deltas), resume-seeded
  green dots, Siri App Intent, onboarding, app icon, cache pruning,
  11→17 unit tests + XCUITest journey with screenshot capture.
- **Knowledge Pack**: ~50-concept AI-engineer skill tree with prerequisite
  arrows; cluster overview with GAP badge; frontier ("ready to learn") rings;
  "YOUR NEXT DOT" gap-detector feed; staged learning path.
- Polish: professional icon (3 design iterations), concurrent feed fetch,
  vocabulary-matching fallback (killed junk concepts), quiz distractors from
  the same cluster, unread badge, haptics.
- Wrote `CareerPulse-Template.md` — career-agnostic spec (+ §10 universal
  runtime-customization mode) that later became the CareerPulse project.

**Learned** SwiftData traps on repeated per-test ModelContainer creation
alongside the live app container (share one in-memory container per suite);
batch deletes violate inverse relationships (delete row-by-row); UI tests
catch real bugs code review misses (future-dated RSS timestamps, quiz chip
spoiling its own answer, junk "LiNO" recommendations).

---

*Repo: https://github.com/Ooolaa/TechPulse (private). Built with Claude Code.*
