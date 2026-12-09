# Easy version of an article

**Why.** Articles and papers are long and full of jargon. A beginner should be
able to get the idea first, then read the content without stalling on words.

**What the reader sees.** On an article, an *Original | Easy* switch under the
title, captioned "Retold on this phone by a model" while Easy is on.

- **Story** — where the summary card sits: a short story built on an everyday
  situation that explains the article's core idea. Written in the background
  when the article opens, so it is usually ready by the time Easy is tapped.
- **Plain retelling** — the body, retold in short sentences and everyday
  words, same facts in the same order. Terms that are unlit Concepts for this
  reader stay in bold with a short explanation the first time; tapping one
  opens its Concept sheet. Written the first time Easy is opened, streamed in
  as it is written, then kept on the Article.

**Goals.** Works on hard articles and papers of any length. Nothing leaves the
phone. One tap back to the original.

**Non-goals.** Phones without Apple Intelligence (no switch there — the user's
phone has it; an open model can serve the rest later). A side-by-side compare
against an open model (needs a new dependency and an ADR; later, debug-only).

**Anti-goals.** A retelling that adds facts, or that hides that a model wrote
it. Links in the retelling going anywhere but a Concept sheet — the feed text
reaches the prompt, so links the model writes are stripped.

## Approaches

1. **Apple Foundation Models on the device** — chosen. Already in the app,
   already writes summaries on this phone, no download, no new dependency, no
   change to `PRIVACY.md`. ~4k-token context, so the body is retold in parts.
2. **An open model via MLX (Gemma or similar)** — serves phones without Apple
   Intelligence, but a 0.8–2.5 GB download, a third-party dependency, an ADR
   and new egress. Deferred until a compare shows it is clearly better.
3. **The reader's Claude key** — best quality, but sends article text off the
   phone, which ADR-0006 rules out.

## How

- `Pure/EasyRetelling` — splitting the body into parts (paragraphs, then
  sentences, each under the limit), the prompts, the glossary of unlit
  Concepts, and turning the model's markdown into text whose bold glossary
  terms link to their Concept.
- `Services/RetellingService` — the story and the streamed retelling, a fresh
  session per part. A part the model refuses is kept as written, and a
  retelling with such a gap is shown but not kept.
- `Article.easyStory` / `Article.easyBody` — cached; cleared when the full
  text replaces a feed snippet.
- Not offered on a snippet or while the full text is still being fetched.
