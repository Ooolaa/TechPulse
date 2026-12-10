# Sasa, the reading cat

**Renamed (2026-12-10):** first drawn as Miso, an orange cat. Now Sasa, drawn
from photos of the reader's own cat: white, with a grey tabby cap and a white
blaze, grey patches on the shoulder and hip, a striped tail and green eyes.

**Why.** Keep the reader coming back to learn, the way focus apps grow
something while you stay off your phone. Here what grows is a cat, and what
feeds it is understanding, not screen time.

**Rules (agreed).**
- A quiz passed earns coins: one per Concept per day, from the weekly quiz or
  a Concept's own quiz. Retaking a quiz the same day pays nothing more.
- A meal costs 3 coins. Meals grow the cat: kitten (0–9), young cat (10–29),
  cat (30–59, collar), big cat (60+, fluffy).
- Fed today: happy. One or two days: hungry. Three or more: asleep; a meal
  wakes it. It never gets sick or dies. Never fed: hungry for a first meal.

**Approaches.** Coins counted from time reading (a focus timer) or from
articles finished were considered; the user chose quizzes passed, which pays
for understanding and is hardest to game.

**How.** `Pure/ReadingPet` holds the rules. Coins are derived from the
`quizPassed` Learning Events the app already keeps, less meals × 3, so no
balance is stored. Meals and the last meal's date are kept in user defaults on
the phone. The art is original: seven vector drawings (four bodies, three
faces on one 240-pt grid), designed on the "Sasa the reading cat" Claude
Design canvas and shipped in the asset catalog. Not Forest's name, tree or
art.
