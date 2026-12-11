# Code is filed by what it may touch

**Status:** Accepted (2026-11-10).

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
Dependencies run `Views → Services → Pure → Models`. The check is one grep,
and it must print nothing:

```bash
grep -rnE 'ModelContext|FetchDescriptor|URLSession|UserDefaults|SecItem|LanguageModelSession|WidgetCenter|UNUserNotification|NaturalLanguage|NLEmbedding' TechPulse/Pure | grep -v '///'
```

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
