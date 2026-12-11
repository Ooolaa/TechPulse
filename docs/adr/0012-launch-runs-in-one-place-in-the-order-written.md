# Launch runs in one place, in the order it is written

**Status:** Accepted (2026-11-10).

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
