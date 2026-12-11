# Packs are found outside the app, and the app is not told where

**Renumbered (2026-12-10):** written as ADR-0012 on `main`. `architecture-rethink` had
already given 0012 to launch order, and 0014 is recorded as declined, so this is 0016.

`ROADMAP.md` Horizon 5 item 16 parks a "Pack marketplace" — Packs installable
from somewhere other than a file someone sent you — as a conversation before it
is a ticket, blocked on two trust questions: who authored a Pack, and what a
generated one may claim.

A Pack reaches a reader three ways today, and `PackOrigin` names all three:
`builtin`, `generated`, `imported`. A fourth way has to answer what the reader
is told about it, and the answer cannot come from the file — a Pack file is
authored by anyone.

**Decision:** the fourth way is a **Directory** — a page outside the app listing
Pack files — and the app is not told a Pack came from one. A Pack found in a
Directory arrives as a file, installs through the path that already exists, and
carries `PackOrigin.imported` like any other. No browse screen, no index fetched
over the network, no server, no new entry on the Egress list, and no word for
this in the app's own vocabulary.

## Considered options

- **A browse screen inside the app.** Packs listed, fetched and installed
  without leaving TechPulse. Rejected: the list has to be hosted, which is a
  first-party server — and there is none, by a standing constraint — and reading
  it is a sixth line on an Egress list whose whole point is that it is five
  entries long and checkable. It also spends the most on the least certain
  thing: whether a reader wants a Pack they did not author is not yet known, and
  a Directory answers that for the price of a web page. If the answer is yes,
  this option is still here, with evidence behind it.
- **A fourth Origin, `.directory`.** Rejected because the app would have to
  learn the fact from somewhere and there is nowhere. In the file, it is a
  string the Pack's author wrote — [ADR-0008](0008-a-pack-is-recognised-by-where-it-came-from.md)
  rejected an authored `id` because "the id is exactly as trustworthy as whoever
  wrote it", and a claim about *where a file came from* is worse than a claim
  about which file it is, because the reader would read it as a claim about
  trust. From the app's own knowledge, there is none: a file from a Directory
  and a file from a friend are the same bytes arriving through the same picker.
- **Signed Packs.** A signature would let the app distinguish a Pack somebody
  vouched for from one nobody did, which is the only honest way to have a fourth
  Origin. Rejected as out of proportion: it needs a key the app trusts, someone
  to hold it, and a revocation story — a server and a governance structure, to
  avoid a label. The risk it buys down is small: a bad Pack is a bad map, and a
  bad map is visible on the screen it draws.
- **A store, with paid Packs** (`ROADMAP.md` item 17's willingness-to-pay bet).
  Not rejected — deferred. It is a superset of the browse screen and inherits
  every question above, plus entitlements and a notion of a Pack you own rather
  than have. Nothing here forecloses it.

## Consequences

**"Imported" means *not built-in and not generated*, and nothing more.** That is
the whole of the claim, and no screen may imply otherwise — there is no wording
in which a Directory Pack is more or less vouched for than a file a friend sent,
because the app cannot tell which it is holding.

**Nothing the app checks changes.** `PackValidator` is already written against
untrusted input — "Never trust a pack, whether it was generated, imported or
shipped with the app" — and checks shape, never truth: format version, bounds,
duplicate Concepts, empty definitions, dangling Dependencies, dependency cycles,
https-only Sources. Where the file came from was never an input, so a Directory
adds no check. What the app vouches for is that a Pack will draw and navigate,
and it has never vouched for more.

**A Pack's suggested Sources keep the treatment [ADR-0011](0011-a-source-is-offered-not-delivered.md)
specifies, and cannot be given another.** Since the app cannot tell a Directory
Pack from a friend's, it cannot open the Source offer differently for one. The
only lever is `PackSourceOffer.preCheckedUpTo` — fifteen or fewer suggestions
open ticked, more open unticked — which keys on how long the list is rather than
on where it came from. That rule now carries weight it was not designed for
(#20 set it against what the built-in Packs suggest), and it is the whole of the
protection a stranger's Pack gets beyond the Probe.

**A Pack from a Directory never updates itself.** A built-in Pack is the only
kind a new version of the app can update. A Directory Pack is updated by the
reader fetching it again, which supersedes the earlier record by the
`(field, origin)` rule of ADR-0008. Nothing watches for a new version, because
nothing connects.

**Opening a Pack file from outside the app was the only app-side work this
implied, and it is done (#62).** When this was written `PackLibraryView` reached
a file only through `fileImporter`, `RootTabView.onOpenURL` guarded on
`url.scheme == "techpulse"` so a `file://` URL was dropped, and `project.yml`
declared no `CFBundleDocumentTypes`. All three have changed. The routing lives in
`AppLink`, which refuses an `http(s)` URL for a reason belonging to this
decision: the read it would reach fetches a web address synchronously, so
treating one as a Pack would have the app *download* a Pack — the connection this
ADR says it never makes.
