# Test baseline

What a clean run looks like, so an agent can tell a regression from the
environment it is standing in.

## Commands

| Scheme | Covers | Where |
| --- | --- | --- |
| `TechPulseUnitTests` | `TechPulseTests` only | simulator **or** physical device |
| `TechPulse` | `TechPulseTests` + `TechPulseUITests` | simulator only — the XCUITest runner can't be provisioned from the command line |

```bash
xcodebuild test -scheme TechPulseUnitTests \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

Xcode 27.2 ships no iPhone 17 Pro simulator; ask `xcodebuild -showdestinations`
if the 18 Pro has moved on too.

## Reading the result — three traps

1. **Never pipe `xcodebuild` through `head` or `tail`.** The per-test lines are
   the only place failures are named; truncating the log leaves a summary that
   says a run failed and nothing about what did.
2. **The shell exit code through a pipe is the pipe's.** `xcodebuild test | tail`
   exits 0 on a failed run. Use `set -o pipefail`, or grep for `** TEST FAILED **`.
3. **Read the `.xcresult`, not stdout.** The bundle path is printed at the end
   of every run:

```bash
xcrun xcresulttool get test-results tests --path <run>.xcresult
```

Walk `testNodes` recursively. A `Test Case` node carries `result: "Failed"`, and
its reason lives in a child of `nodeType: "Failure Message"`. Note that a failing
`Test Case` has children (`Arguments`, `Failure Message`), so a walk that only
counts childless nodes reports zero failures on a red run.

## On iOS 27 the simulator cannot run the embedding cluster at all

Measured 2026-12-09/10 with Xcode 27.2, the iPhone 18 Pro simulator on iOS
27.2 and an iPhone 18 Pro on iOS 27.2.1.

**The simulator never gets the sentence embedding.**
`NLEmbedding.sentenceEmbedding(for: .english)` stays nil however many runs
you give it. The word embedding loads, and the contextual embedding's assets
download and then fail with *"Embedding model requires compilation"*. So **13
cases** across the six suites below fail on every simulator run. A re-run
does not clear them; the next section's "wait for the download" does not
apply here. Run those suites on a device.

**On a device, the first request of a launch comes back nil.** The next
request, milliseconds later, works. `VectorStore` used to remember that first
nil for the whole launch, which failed the same 13 on the phone and left the
real app with no Semantic Links. Since `1d10eb0` it retries an empty load at
once, and asks again a minute later if it is still empty. If the cluster
fails on a device, that retry has stopped working. Treat it as a regression.

The last device run on iOS 27: **619 tests, 1 failed, 2 skipped**. The failure was
the timing flake below, which passed when run on its own. Things that only
show up on a device with Apple Intelligence:

- **Anything that assumes no model.** The phone writes summaries with the
  real model. A test of the fallback path has to say so, as
  `AnalysisEligibilityTests` does with `analyzePending(…, useModel: false)`.
  Otherwise it tests the model.
- **Main-actor timing tests are flaky under a full run.** "offering
  candidates against a large map does not freeze the Feed" once measured a
  0.49 s stall against its 0.25 s bar, then passed three times out of three
  on its own. Re-run it alone before reporting it.

## On iOS 26 the embedding failures were transient

`SemanticLinker.embed` returns `nil` wherever `NLEmbedding` has no model. On a
simulator whose embedding asset has not been downloaded yet, that takes out
roughly **14 cases across 6 suites** — Concept de-duplication, Concept
neighbours, Hot candidates, Pack installer, Pack migration, Semantic linker —
and one UI journey, `testCoreJourney`. They fail three ways:

- `SemanticLinker.embed(…) → nil` directly.
- Empty results downstream — no Semantic Links after a Pack install, nothing on
  the frontier to jump to, spelling variants like *Threat Modelling* / *Threat
  Modeling* left as two dots because the merge had no vectors to judge with.
- **Performance assertions inverted.** With nothing embedded the work finishes
  too fast and trips its own floor: *"analysis cost 0.327s — 600 Concepts were
  not really embedded"*.

**This is a transient environment state, not a permanent property of the
simulator, and it resolves on its own.** Measured on 2026-09-21 against the same
`iPhone 17 Pro` / iOS 26.3.1, the same code, the same scheme:

| Time | Where | Result |
| --- | --- | --- |
| 09:53 | simulator | 14 cases failing across those 6 suites |
| 10:53 | simulator | **0 failing** — every one of those suites green |
| 11:08 | **iPhone 14 Pro**, iOS 26.6.2 | **501 tests, 0 failing** — all six suites ran |

Nothing in the repo changed between them to explain it: the failing test names
exist unaltered on `origin/main`, and no commit touched those files. The
embedding model became available to the simulator in between, most likely
downloaded on demand during the intervening runs.

**So: do not treat these as expected.** An earlier version of this file called
them "the simulator's floor" and told agents to ignore them, which was wrong in
the more dangerous direction — it would have had an agent wave through 14
genuine failures. If you see this cluster, the response is to **re-run**, and
to check whether the whole cluster moves together. A failure that persists
across runs once the embedding is warm is a real failure.

The honest summary for iOS 26: an all-embedding failure cluster meant the
environment was cold; anything else meant the code was broken. On iOS 27, see
the section above.

The device run is the one that settles it. An A16 has no Apple Intelligence, so
if the embedding worked there it was never about the hardware being capable —
and it did: 117 tests across those six suites, all green. ROADMAP's claim that
the suite passes on an iPhone 14 Pro with the fallback paths first-class holds
as written.

## Running on the device

The scheme is provisionable from the command line after all, which the project's
own note doubted. Two things it needs that the simulator does not:

```bash
xcodebuild test -scheme TechPulseUnitTests \
  -destination 'platform=iOS,id=<device udid>' \
  DEVELOPMENT_TEAM=<team id>
```

Passed on the command line rather than written into `project.yml`, so a team id
stays out of the repo. Get the udid from `xcrun devicectl list devices` and the
team from a profile in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`.

The first run after a new certificate fails with *"the Developer App Certificate
is not trusted"*, which no flag fixes: it is a prompt on the phone, under
Settings → General → VPN & Device Management. It arrives as a `System Failures`
suite with one failing "test", so read it as a launch failure rather than as the
suite having an opinion.

`TechPulseUITests` still cannot be provisioned this way, so the journeys remain
simulator-only.

This line used to promise a `testVoiceOverCanWalkTheMap` alongside them. No such
test has ever existed anywhere in `Tests/` — it was a name written down for a
test that was never written, and it read as coverage for two months. The
accessibility coverage that does exist is `Tests/UnitTests/AccessibilityTests.swift`,
which runs in the unit bundle and so is *not* simulator-only.

An accessibility change is worth walking by hand on the device regardless: those
tests assert that the tree is populated and that the strings are right, which is
a weaker claim than VoiceOver being usable. Nothing automated here swipes
through the map with the screen curtain on.

## The journeys share the same cause

The UI journeys run against the same `NLEmbedding`, so a cold environment takes
them out too. Measured while it was cold, `xcodebuild test -scheme
TechPulse -only-testing:TechPulseUITests`, `iPhone 17 Pro` / iOS 26.3.1:
**12 cases, 2 failing.**

- **`testCoreJourney` — the embedding cluster.** Three assertions, all downstream of the
  same nil: *"Semantic Links are computed for the whole Pack at install, so a
  frontier Concept no reading has met still has neighbours that mean something
  similar (#33)"*, the sheet offering chips but none under *Related in meaning*,
  and then the related-concept chip never appearing to tap. Re-run before
  believing it: this journey asserts a real product claim, and it passes once
  the embedding is warm.
- **`testStandingSourceOfferJourney` — not classified.** *"the row outlived the
  suggestions it was holding (waited 10s)"*. This one has no established link to
  the embedding, and it is a 10-second wait, which is the shape of a flake.
  Retry it once. If it reproduces, it is worth a look rather than an assumption
  — do not fold it into the embedding cluster on the strength of sitting next to
  one.

`set -o pipefail` reports exit 65 on this run, which is what a caller should
check. Note that the run's stdout names four distinct tests in its `error:`
lines and *started* lines; only two of them actually failed. Counting test names
out of the log over-reports. Read the `.xcresult`.
