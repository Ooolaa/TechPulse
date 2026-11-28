# UX audit — TechPulse (iOS)

The whole app, audited on 2026-11-27 from 47 screenshots of the merged build in the simulator (all 14 UI tests passing) and from the source on `architecture-rethink`.

> **Status (2026-11-27, later the same day):** COPY-01, COPY-03, COPY-04, ERR-01, A11Y-01 and NAV-01 are fixed in the commit that adds this report. NAV-01 is settled by [ADR-0015](adr/0015-the-map-draws-the-active-pack-and-keeps-the-rest.md), which also limits the résumé seed to Debug builds. The screenshots in the evidence folder show the app *before* these fixes. Every other finding is still open.

## 1. Scope & evidence base

**Audited:** onboarding, Feed, Article (including the in-app reader), concept sheet, Knowledge (clusters, cluster detail, full map in light and dark), Progress, weekly quiz, Settings (Sources, Pack library, Pack import, Pack generation, source offer, source health) and the new Ask tab.
**Platform:** native iOS app (SwiftUI, iOS 26).
**Audience:** mixed. The people who use it are curious about AI engineering and are learning it rather than practising it. The product tells you this itself: it explains every concept, quizzes you, and uses a "path" from Foundations onward. Technical terms such as *RAG* and *quantization* are part of the subject and fine here. The product's own words ("dot", "lit", "frontier", "Pack") are not, unless the app explains them.
**Stakes:** low for any single user, with one exception. The product makes privacy and honesty promises ("Everything is analyzed on your device — nothing leaves it"). Any copy that claims something the app didn't do is graded harder, because that promise is what the product is selling.
**Evidence:** 47 rendered screenshots from the UI tests on an iPhone 17 Pro simulator running iOS 26.3, saved in `ux-audit-app-2026-11-27-evidence/` next to this file. That folder (17 MB) is kept on the author's machine and is gitignored, so it is not in the repository. I also read the code at `72e7f37` plus the uncommitted merge of the Ask and in-app reader branches. Contrast was computed with `contrast-check.py` from the hex values in `Theme.swift`, not measured on screen.
**Dates:** evidence gathered 2026-11-27, 15:26–15:31.

**Not audited, and why:**
- **Dynamic Type at the largest sizes.** No screenshots at accessibility sizes. The code uses `scaledFont` throughout, which is promising but proves nothing about layout.
- **VoiceOver.** No screen-reader run. The tests check that labels exist, but not that VoiceOver is usable.
- **Dark mode**, except the full map (`5c2`, `5c3`).
- **Offline and first-sync loading.** Every journey started with sources already answering.
- **A real device.** The simulator has no Apple Intelligence, so every model-written path (answers, summaries) was seen only in its no-model fallback.
- **Quiz answer feedback.** Only the question and the result screens were captured.
- **The reading reminder notification itself.**

No conformance claim is made for accessibility; this is a sampled review.

## 2. Executive summary

TechPulse is a careful, honest app with an unusually strong sense of why it exists. Its empty states, failure messages and source-health copy are among the best I've audited. Three things undercut it.

First, the Feed card says **"On-device summary"** over text that is only the article's opening lines. The last commit fixed exactly this on the Article screen but not on the card, which every reader sees dozens of times a day. On your own iPhone 14 Pro, which has no model, every card's claim is false.

Second, **the map is not the map of the active Pack.** It shows every concept ever installed. The Pack screen says 68 concepts while Knowledge and Progress say 89. A 5-concept "Marine Biology" Pack opens as "The map of Marine Biology" with 94 concepts and clusters called Agents and LLMs. A user cannot tell what switching Packs did.

Third, **"I know this" cannot be undone.** It is the largest, greenest button in the concept sheet, it sets mastery to 100% and disables itself, and nothing in the app reverses it.

Below those sit vocabulary drift (the same count is called *lit*, *mastered*, *Known* and *dots*), raw arXiv metadata in card previews, and a full map whose labels collide. Most of the backlog is small.

## 3. Quick wins

High impact, low effort. Each can ship on its own.

| ID | Finding | Dimension | Severity | Effort |
|---|---|---|---|---|
| COPY-01 | Feed card says "On-device summary" over the article's opening lines | Content & microcopy | High | S |
| ERR-01 | "I know this" disables itself and has no undo | Error recovery | High | S |
| COPY-03 | arXiv boilerplate ("Announce Type: new Abstract:") in card previews | Content & microcopy | Medium | S |
| A11Y-01 | White on `#3D7BE0` is 4.11:1 on three small action pills | Accessibility | Medium | S |
| COPY-04 | "Opening lines" box repeats, word for word, the body text directly beneath it | Content & microcopy | Medium | S |

## 4. Findings

### 4.1 Content & microcopy

#### COPY-01 · The Feed card claims a summary the model didn't write

| | |
|---|---|
| **Dimension** | Content & microcopy (D8) · Trust (D15) |
| **Severity** | High |
| **Confidence** | Observed (rendered + code) |
| **Effort** | S |
| **Location** | Feed → every Article card; `TechPulse/Views/FeedView.swift:552–556` |

**Evidence.** On the simulator, which has no model, cards read *"On-device summary — Every retrieval stack starts the same way. Tokenization splits the text…"* (`1-feed.png`). The same Article's screen labels the same text *"OPENING LINES · FROM THE ARTICLE"* (`2-article.png`). `ArticleCard.preview` prefixes "On-device summary —" whenever `article.summary` is non-empty and never reads `summaryIsModelWritten`. `ArticleView.swift:207–212` does read it.

**Why it matters.** The card is where readers decide what to open, and it is the most-seen text in the app. It tells them a model condensed the article when it just cut off the first paragraph. Someone who notices, as you did on the phone, stops trusting the app's other "on-device" claims, including the privacy promise on the onboarding screen. On any device without Apple Intelligence it is wrong on every card.

**Recommendation.** Branch on `article.summaryIsModelWritten`, as `ArticleView.swift:207` already does. Model-written text keeps "On-device summary —". Everything else drops the prefix and shows the text plain. A card preview of the opening lines needs no label, because that is what a preview normally is.

---

#### COPY-02 · One quantity, five names

| | |
|---|---|
| **Dimension** | Content & microcopy (D8) · Data display (D11) |
| **Severity** | Medium |
| **Confidence** | Observed (rendered) |
| **Effort** | M |
| **Location** | Knowledge header, Progress tiles, concept sheet, cluster detail legend, Feed banner |

**Evidence.** The same idea, a concept you've got, appears as *"26 of 89 lit"* (Knowledge, `5-cluster-overview.png`), *"26 mastered"* (Progress tile, `6-progress-charts.png`), *"Known"* (map legends, `5b-cluster-detail.png`, `5c-full-map.png`), *"100%"* (concept sheet ring, `4-marked-known.png`) and *"1 of 6 dots"* (Progress path). The Feed banner says *"YOUR NEXT DOT — Linear Algebra is ready to learn"* and the sheet offers *"Go deeper — grow related dots"*. Nothing on screen says what a dot is.

**Why it matters.** A learner tracking progress has to work out that *lit*, *mastered* and *Known* are the same number. They also have to learn that a "dot" is a concept, from context alone. That's a small cost every time, on the two screens built to show progress.

**Recommendation.** Pick one word for the state and one for the thing. "Known" already labels the legend everywhere, so use *"26 of 89 known"* and *"26 known"*. The metaphor can stay in headings (*"Light it up"*) where it is flavour, not data. Replace "dot" in body copy with "concept": *"Your next concept: Linear Algebra"*, *"Go deeper — add related concepts"*.

---

#### COPY-03 · arXiv feed metadata leaks into card previews

| | |
|---|---|
| **Dimension** | Content & microcopy (D8) |
| **Severity** | Medium |
| **Confidence** | Observed (rendered); no cleanup in code (Observed by search) |
| **Effort** | S |
| **Location** | Feed → arXiv cards (`1-feed.png`) |

**Evidence.** *"arXiv:2611.33197v1 Announce Type: new Abstract: Cognitive Load Theory (CLT) shows…"*. A search for `Announce` finds nothing in `TechPulse/`, so the arXiv RSS description prefix is shown untouched.

**Why it matters.** Three of the default sources are arXiv categories, so this text sits on a large share of cards. The first line of the preview, the part that decides whether someone opens the article, is spent on feed plumbing.

**Recommendation.** Strip a leading `arXiv:\S+ Announce Type: \S+ Abstract:` when the source is arXiv, at ingest so the extractive summary doesn't inherit it either.

---

#### COPY-04 · The "Opening lines" box duplicates the body beneath it

| | |
|---|---|
| **Dimension** | Content & microcopy (D8) · Visual hierarchy (D9) |
| **Severity** | Medium |
| **Confidence** | Observed (rendered) |
| **Effort** | S |
| **Location** | Article screen (`2-article.png`, `3c-article-from-sheet.png`) |

**Evidence.** The tinted box reads *"Every retrieval stack starts the same way. Tokenization splits the text…"*, and the body directly below it starts with the same sentences.

**Why it matters.** The box made sense when it claimed to be a summary. Now that it honestly says it is the opening lines, it shows the reader the same paragraph twice, at the top of the most-used screen.

**Recommendation.** Show the box only when `summaryIsModelWritten` is true. When it is false, start with the Key concepts card and go straight into the body.

---

#### COPY-05 · Generation failure explains itself in internal terms

| | |
|---|---|
| **Dimension** | Content & microcopy (D8) |
| **Severity** | Low |
| **Confidence** | Observed (rendered) |
| **Effort** | S |
| **Location** | Settings → Pack → Generate a Pack → failure (`13f-generation-answered.png`) |

**Evidence.** *"That didn't come back as a usable Pack: the cluster plan didn't come back"*.

**Why it matters.** "Cluster plan" is a pipeline stage, not something the user has seen. The rest of this screen is excellent: *"Your map is exactly as it was"* and **Try again**. Only this line leaves the user unsure whether to retry or rephrase.

**Recommendation.** *"The map couldn't be designed this time. Try again, or try a narrower field."*

### 4.2 Information architecture & navigation

#### NAV-01 · The map shows every concept ever installed, not the active Pack

| | |
|---|---|
| **Dimension** | Navigation & IA (D2) · Data display (D11) |
| **Severity** | High |
| **Confidence** | Observed (rendered + code) |
| **Effort** | M |
| **Location** | `KnowledgeMapView.swift:7`, `ProgressTabView.swift:8` (unfiltered `@Query private var concepts: [Concept]`) |

**Evidence.**
- AI Engineering: the Pack screen says *"68 concepts · 9 clusters"* (`10a-pack-library.png`), while Knowledge says *"26 of 89 lit"* and Progress *"89 concepts on map"*.
- After switching to Security Engineering (*"56 concepts · 7 clusters"*), Knowledge reads *"The map of Security Engineering"* and *"25 of 141 lit"*, and lists Agents, Data Science, Dev Tools and Evaluation (`10e-knowledge-after-switch.png`).
- After installing a generated *"Marine Biology — 5 concepts · 2 clusters"* (`13d-generated-pack-active.png`), Knowledge reads *"The map of Marine Biology"* and *"25 of 94 lit"*. The first clusters shown are Foundations, Agents, Data Science, Dev Tools, Evaluation, Hardware/Chips, Hot Topics, Inference & Infra, LLM Engineering and LLMs (`13e-generated-map.png`).

**Why it matters.** The Pack is presented as *"the field your map covers"*. Someone who names a field and installs it expects to see that field. Instead its 5 concepts are lost among 89 from a field they just left, under a header that says otherwise. The counts disagree from day one, before any switch, so even a user who never touches Packs sees 68 in one place and 89 in another.

**The tradeoff, named.** "What you have learned comes with you" is a deliberate promise, and a good one. The defect is that the promise is carried out by carrying over the *clusters*, not the *mastery*.

**Recommendation.** Scope both queries to the active Pack's concepts. Concepts the user already knows from another Pack keep their mastery where the names match, which is what the Pack screen promises. If showing out-of-Pack knowledge matters, put it in one closing section, *"Also known, from other Packs"*, rather than mixing it into the cluster grid. Then the Pack screen, the Knowledge header and the Progress tile all give the same number.

---

#### NAV-02 · The Ask tab is an unlabelled magnifier

| | |
|---|---|
| **Dimension** | Navigation & IA (D2) |
| **Severity** | Low |
| **Confidence** | Observed (rendered + code) |
| **Effort** | S |
| **Location** | Tab bar; `RootTabView.swift:25` (`Tab("Ask", …, role: .search)`) |

**Evidence.** On every screen the fifth tab shows only the `text.magnifyingglass` glyph (`1-feed.png`). Once opened, the field prompt reads *"Ask what you've read"* (`AskView.swift:55`).

**Why it matters.** The magnifier means "search", and most users will expect it to search everything. In fact it searches only articles read in the last 60 days, which they learn after a question finds nothing. The prompt recovers this quickly, so the cost is one confused first question.

**Recommendation.** Keep the `.search` role, which is the iOS 26 convention. Before the first question, show the scope in the empty state: *"Ask about anything you've read in the last 60 days."* That sentence already exists in `AskView.swift:48`. Make sure it shows before the first question, not only after one.

### 4.3 Error prevention & recovery

#### ERR-01 · "I know this" is one tap, permanent, and has no undo

| | |
|---|---|
| **Dimension** | Error prevention & recovery (D6) |
| **Severity** | High |
| **Confidence** | Observed (code + rendered) |
| **Effort** | S |
| **Location** | Concept sheet; `ConceptSheetView.swift:328–342` |

**Evidence.** The button calls `KnowledgeEngine.markKnown`, relabels itself *"Known ✓"* and applies `.disabled(concept.isMarkedKnown)`. No code anywhere sets `isMarkedKnown` back to `false` except the initializer (`Concept.swift:22`). The ring jumps from 0% to 100% (`3-concept-sheet.png` → `4-marked-known.png`).

**Why it matters.** It is the largest, most saturated control in the sheet, right next to **Quiz me**. A mis-tap, or an over-confident tap, permanently lights the concept. That changes the lit count, the path stage, the "next dot" suggestion and what the quiz chooses to ask, and the user has no way back. It also quietly teaches people not to use the button.

**Recommendation.** Make it a toggle. When known, show *"Known ✓ · Undo"*, still enabled, and have tapping it restore the previous mastery. Saving the previous value in `markKnown` makes this exact.

### 4.4 System status, feedback & state coverage

#### FBK-01 · The unread badge grows without limit and contradicts the "stay quiet" promise

| | |
|---|---|
| **Dimension** | System status & feedback (D5) |
| **Severity** | Low — *opportunity, partly taste* |
| **Confidence** | Observed (rendered) |
| **Effort** | S |
| **Location** | Feed tab badge (`1-feed.png`: 79 · `10a`: 75 · `10f`: 135) |

**Evidence.** The red badge reads 79 on first launch and 135 after adding a Pack's suggested sources. Onboarding promises *"We'll nudge you then — and stay quiet on days you've already read"* (`0b-reading-intention.png`).

**Why it matters.** A red three-figure count on the main tab says "you are behind", which is the opposite of the calm habit the reading-intention screen sets up. It also counts articles nobody is expected to read.

**Recommendation.** Badge only today's goal remainder (*2*), or nothing once the goal is met.

**State coverage, as observed.** Empty and failure states are a strength. Hot topics (*"Nothing rising yet"*, with the reason), Ask with no match, Ask with no model, generation failure with *Try again* and *"Your map is exactly as it was"*, and source health (*"Likely dead · nothing since November 2021"*, *"Throttled"*) all explain what happened and what to do. Offline and first-sync loading were not observed.

| View | Loading | Empty | Error | Offline |
|---|---|---|---|---|
| Feed | not seen | ✅ Hot topics (observed) | ✅ per source in Settings (observed) | not seen |
| Ask | not seen | ✅ no match (observed) | ✅ no model (observed) | n/a (local) |
| Reader | ✅ progress indicator (code: `originalLoading`) | n/a | not seen | not seen |
| Pack generation | not seen | n/a | ✅ with recovery (observed) | n/a |

### 4.5 Visual hierarchy & layout

#### VIS-01 · On the full map, the labels collide and the cluster names float away from their clusters

| | |
|---|---|
| **Dimension** | Visual hierarchy (D9) |
| **Severity** | Medium |
| **Confidence** | Observed (rendered) |
| **Effort** | M |
| **Location** | Knowledge → Full map, light and dark (`5c-full-map.png`, `5c2-full-map-dark.png`) |

**Evidence.**
- The nodes take the bottom two-thirds of the frame and the top quarter is empty, apart from four cluster labels (*AGENTS, VISION, DATA SCIENCE, DEV TOOLS*) bunched above everything.
- In the lower half, cluster labels sit under nodes and edges: *OPEN SOURCE* under *Explainable AI*, *LLM ENGINEERING* under *ON-DEVICE*, *HARDWARE/CHIPS* under edges. *Open-Weights Mo* is cut at the frame edge.
- Zoomed in (`5c3`, `5c4`), labels read cleanly.

**Why it matters.** The map is the product's central picture, and at its default zoom you can't tell which cluster a node belongs to, the one question the cluster labels exist to answer. Zoom rescues individual names, but not the overview.

**Recommendation.** Fit the initial zoom to the nodes' bounds rather than the frame. Place each cluster label at its nodes' centre, and skip any label that would overlap a node at the current zoom. The zoomed screenshots show the label rendering is already right; it's the placement at default zoom that fails.

---

#### VIS-02 · The "0 articles" pill looks like the card's action

| | |
|---|---|
| **Dimension** | Visual hierarchy (D9) |
| **Severity** | Low |
| **Confidence** | Observed (rendered + code) |
| **Effort** | S |
| **Location** | Cluster detail → "Next on the frontier" card; `ClusterDetailView.swift:171–176` |

**Evidence.** A solid blue capsule reading *"0 articles"*, styled the same as *"Start with an article"* on the Feed, while the whole card is the button (`5b-cluster-detail.png`).

**Why it matters.** A solid filled pill reads as "tap here". When it says 0, it promises articles and leads to a sheet that says *"APPEARS IN 0 ARTICLES"*.

**Recommendation.** Make the count plain secondary text (*"No articles yet"* at 0), and keep the filled style for real actions.

### 4.6 Accessibility

#### A11Y-01 · White on the learning blue fails AA at the sizes it's used

| | |
|---|---|
| **Dimension** | Accessibility (D12) |
| **Severity** | Medium |
| **Confidence** | Observed (code + computed) |
| **Effort** | S |
| **Location** | *"Read the full story"* `ArticleView.swift:298` (13.5pt bold) · *"Start with an article"* `FeedView.swift:307` (12.5pt bold) · frontier count `ClusterDetailView.swift:171` (12.5pt bold) |

**Evidence.** `#FFFFFF` on `Theme.stateLearning` `#3D7BE0` computes to **4.11:1**. Text this size needs 4.5:1, because only 14pt bold and above counts as large. The onboarding **Continue** button uses the same fill at 16pt bold and passes as large text.

**Why it matters.** "Read the full story" is how a reader reaches the in-app reader. In sunlight, or with low contrast sensitivity, it's the hardest-to-read label on the Article screen. The shortfall is small, so this is Medium, not High.

**Recommendation.** Use the app's own `Theme.stateLearningText` (`#266BDC`) as the fill for these three: **4.98:1**, checked with `contrast-check.py`. No new colour is needed.

### 4.7 Platform conventions (mobile)

#### PLAT-01 · A concept can be dropped from a draft only by swiping

| | |
|---|---|
| **Dimension** | Platform conventions (D13) · Forms (D4) |
| **Severity** | Medium |
| **Confidence** | Observed (code + rendered) |
| **Effort** | S |
| **Location** | Generate a Pack → draft review; `PackGenerateView.swift:182` |

**Evidence.** `.swipeActions { Button("Drop", role: .destructive) … }` is the only path to drop a concept. The footer tells the user *"Swipe a concept away to drop it"* (`13b-draft-review.png`). VoiceOver gets the swipe action for free; sighted users get only the hint.

**Why it matters.** The whole point of the review step is pruning what the model got wrong. A user who skims past the footer sees a list with no visible way to remove anything, and may install a map they didn't want.

**Recommendation.** Add a `.contextMenu` with **Drop** and **Rename**, or an Edit button that shows delete controls. Keep the swipe as the fast path.

### 4.8 Trust & dark patterns

#### TRUST-01 · All 13 suggested sources start ticked

| | |
|---|---|
| **Dimension** | Trust (D15) |
| **Severity** | Low |
| **Confidence** | Observed (rendered) |
| **Effort** | S |
| **Location** | Source offer sheet (`10c-source-offer.png`, `11b-offer-reopened.png`) |

**Evidence.** Every row shows a green check, and the primary button reads **Add 13**. Settings states *"Nothing is subscribed until you say so"* (`11a-settings-suggests.png`).

**Why it matters.** The default here is honest: the sheet is explicit, "Not now" sits beside the button, and the count is in the button label. But each source is a new outbound connection in an app whose identity is about what leaves the device, so pre-ticking 13 is a heavier default than the copy suggests.

**Recommendation.** Keep the pre-tick if adoption matters. Add one line under the header: *"Each source is fetched directly from its site."*

### 4.9 Data display

#### DATA-01 · The quiz result shows "+0.3" with no unit

| | |
|---|---|
| **Dimension** | Data display (D11) |
| **Severity** | Low |
| **Confidence** | Observed (rendered) |
| **Effort** | S |
| **Location** | Quiz result → Jailbreak Awareness (`8-quiz-result.png`) |

**Evidence.** *"new → learning +0.3"*.

**Why it matters.** Nowhere else does the app show mastery as a decimal. Elsewhere it's a ring percentage, so "+0.3" reads as an unexplained score.

**Recommendation.** *"+30%"*, matching the ring.

### 4.10 The new Ask feature

#### ASK-01 · Two passages from one article both carry its full title

| | |
|---|---|
| **Dimension** | Visual hierarchy (D9) |
| **Severity** | Low |
| **Confidence** | Observed (rendered) |
| **Effort** | S |
| **Location** | Ask → results (`ask-passages.png`) |

**Evidence.** Both cards are headed *"How embeddings, attention and RAG fit together"*.

**Why it matters.** The title takes two lines and repeats, so the passages, the actual answer, start lower and read as two separate sources when they are one.

**Recommendation.** Group passages under one article title, with each passage as its own tappable row.

**Dimensions with no findings:**
- **First-run & onboarding.** No findings. Topic choice, sources and the reading time take two screens, with a live preview of the reminder (*"3 articles waiting whenever you are"*) and a clear **Not now**.
- **Input & forms.** No findings beyond PLAT-01. The one free-text field (*"Field — 'Marine Biology', 'Site Reliability'"*) shows examples and keeps **Generate** disabled until text is entered.
- **Perceived performance.** Not assessed. No loading was captured.
- **Dark patterns.** No findings. No confirmshaming, no forced continuity, and "Not now" is always as visible as the primary action.

## 5. Prioritized backlog

Work top to bottom.

| # | ID | What to do | Severity | Effort | Why it's here |
|---|---|---|---|---|---|
| 1 | COPY-01 | Branch the card prefix on `summaryIsModelWritten` | High | S | False claim on the most-seen text in the app, and on your own phone |
| 2 | ERR-01 | Make "I know this" a toggle with Undo | High | S | One mis-tap permanently corrupts mastery |
| 3 | NAV-01 | Scope Knowledge and Progress to the active Pack | High | M | Counts disagree from day one; Pack switching appears to do nothing |
| 4 | COPY-03 | Strip the arXiv "Announce Type" prefix at ingest | Medium | S | A large share of cards lead with plumbing |
| 5 | COPY-04 | Hide the "Opening lines" box when it's extractive | Medium | S | Every article shows its first paragraph twice |
| 6 | A11Y-01 | Use `#266BDC` for the three white-on-blue pills | Medium | S | Primary reader action fails AA |
| 7 | COPY-02 | One word for "known", "concept" instead of "dot" | Medium | M | Progress screens use four names for one number |
| 8 | PLAT-01 | Add a context menu (Drop and Rename) on draft concepts | Medium | S | Pruning is the point of the review step |
| 9 | VIS-01 | Fit the full map to its nodes; anchor cluster labels | Medium | M | The overview can't show which cluster a node belongs to |
| 10 | FBK-01 | Badge today's remaining goal, not the unread total | Low | S | |
| 11 | NAV-02 | Show Ask's 60-day scope before the first question | Low | S | |
| 12 | VIS-02 | Make the frontier count plain text | Low | S | |
| 13 | ASK-01 | Group Ask passages under their article | Low | S | |
| 14 | COPY-05 | Rewrite the "cluster plan" failure line | Low | S | |
| 15 | DATA-01 | "+30%" for "+0.3" | Low | S | |
| 16 | TRUST-01 | One line saying each source is fetched from its own site | Low | S | |

NAV-01 is placed below two S-sized items of equal severity because it touches two queries and the carry-over rule, and needs a decision on how out-of-Pack knowledge is shown.

## 6. What's working, and what I left alone

**What's working.** The copy around failure is the best part of the app. *"Your map is exactly as it was — a Pack that does not pass the same checks an imported one gets is never partly applied"*, *"Likely dead · nothing since November 2021"* and *"Nothing rising yet… A few days of reading is what gives this something to compare against"* each say what happened, why, and what is safe. The Pack generation flow shows the draft before install and says so (*"Nothing is installed until you tap Install"*). The in-app reader keeps the user in the app with a clear **Done** and a Safari escape hatch. The quiz result is honest without being harsh (*"missed — queued for next week"*).

**What I left alone, and why.**
- The floating glass tab bar overlapping scrolling content is the iOS 26 system style.
- The green **I know this** button is white on `#2FA46B` at 3.16:1, but at 15pt bold it counts as large text and passes.
- *"answered 2 minutes ago"* for sources is unusual wording, but the Settings footer defines it, and it carries the health idea well.
- The dense Settings list is a list of sources, and density suits it.
- The "Side quest" label for the specialty cluster is a voice choice, used the same way on both screens where it appears.

## 7. Open questions

- **Is the cross-Pack map deliberate?** If the merged map is intended (NAV-01), the fix becomes labelling, not filtering. *"The map of Marine Biology"* must then change, because it describes something else.
- **How often is "I know this" mis-tapped?** A count of concepts marked known and then quizzed wrong within a week would size ERR-01.
- **Hypothesis (unverified): does the full map get any better on a Pro Max or in landscape?** If the layout is fitted to the frame's width, the empty top band may be a portrait-only artefact. One screenshot on a Pro Max would settle it.
- **Hypothesis (unverified): do the concept sheet and Article screen hold up at the largest Dynamic Type size?** The two-button row (*I know this* / *Quiz me*) and the cluster grid are the likely places to break. Settle it with one run at AX5.

## Appendix — evidence log

All screenshots are in [`ux-audit-app-2026-11-27-evidence/`](ux-audit-app-2026-11-27-evidence/). They were produced by `xcodebuild test -scheme TechPulse -only-testing:TechPulseUITests` (14 tests, 0 failures) on the iPhone 17 Pro simulator, iOS 26.3, 2026-11-27 15:26–15:31, from the merged working tree.

**SEEN:** onboarding (2 screens), Feed + Hot topics filter, Article, concept sheet (before and after marking known), related-concept jump, Knowledge clusters, cluster detail, full map (light, dark, zoomed), Progress, quiz question + result, Settings (top and footers), Pack library, import picker, source offer (dismissed, reopened, taken), Pack switching (both directions), source health, Pack generation (empty, named, draft, concept dropped, installed, failure), in-app reader, Ask (passages, nothing found).

**NOT SEEN:** largest Dynamic Type, VoiceOver, dark mode beyond the map, offline, first-sync loading, quiz answer feedback, a real device, any model-written output.
