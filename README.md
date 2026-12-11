<p align="center">
  <img src="TechPulse/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="112" alt="TechPulse app icon">
</p>

<h1 align="center">TechPulse</h1>

<p align="center">
  <b>A news reader that turns what you read into a map of what you know.</b><br>
  Offline-first. On-device AI. No account, no server, no tracking.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-black?logo=apple" alt="iOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-SwiftData-0A84FF" alt="SwiftUI and SwiftData">
  <img src="https://img.shields.io/badge/dependencies-none-brightgreen" alt="No third-party dependencies">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-lightgrey" alt="MIT license"></a>
</p>

<p align="center">
  <img src="docs/images/feed.png" width="200" alt="Feed">
  <img src="docs/images/article.png" width="200" alt="Article">
  <img src="docs/images/map.png" width="200" alt="Knowledge map">
  <img src="docs/images/progress.png" width="200" alt="Progress">
</p>

You follow a field, say AI engineering or security. TechPulse pulls the news
from the sources you pick, tags every article with the Concepts it touches, and
lights them up on a map as you read and pass quick quizzes. Over time the map
shows what you know, what you are ready to learn next, and where your gaps are.

## Features

### Feed
- RSS, Atom and RDF from any source, cached for offline reading, refreshed in
  the background.
- A small daily goal with a streak, and a card saying which Concept to learn next.
- **Hot topics**, and a filter for each Cluster of your field.

### Article
- An on-device summary on iPhones with Apple Intelligence. Elsewhere the card
  plainly shows the article's opening and never claims a summary nobody wrote.
- **Easy version**: a short story of the core idea, then the article retold in
  plain words, with jargon explained inline.
- **Explain**: select any word and it joins your map as a Concept.
- A "know these before you read" primer, an in-app reader for the original
  page, and **Ask**, which searches everything you have read.

### Knowledge map
- Every Concept of your field as a dot, grouped into islands, with dependency
  arrows. Lit dots are the ones you know.
- Tap a dot for **How it connects** and three suggestions for what to read next,
  each marked as a foundation you need or a step further.
- Works with VoiceOver and Reduce Motion.

### Progress
- **Sasa, the reading cat.** Each Concept you pass a quiz on earns a coin a day,
  and coins feed Sasa, who grows from a kitten into a big cat.
- Quizzes, mastery that fades without review, your learning path, and charts.
- A home-screen widget, and Siri: "What did I learn this week?"

### Packs
A Pack is a field's worth of Concepts, Clusters, dependencies and suggested
sources, and it is data, not code. Two come with the app (AI Engineering and
Security Engineering). You can also generate one from any field you name,
import a file someone gave you, or open one you found online.

## Privacy

Your reading stays on your phone. There is no account and no server of ours, and
the App Store label is "Data Not Collected". Every connection the app makes, and
exactly what it carries, is listed in [PRIVACY.md](PRIVACY.md). On iPhones
without Apple Intelligence you can add your own Claude API key for a few
features; even then, the most that leaves the phone from an article is a word
you chose to look up.

## Build and run

You need **Xcode 27.2** and [XcodeGen](https://github.com/yonaskolb/XcodeGen). A
free Apple ID is enough to run it on your own iPhone.

```bash
git clone https://github.com/Ooolaa/TechPulse.git
cd TechPulse
brew install xcodegen
xcodegen generate
open TechPulse.xcodeproj
```

Run the unit tests with the `TechPulseUnitTests` scheme. Apple's on-device model
and sentence embedding are not available in the simulator, so a few features and
13 tests need a real iPhone; [docs/agents/test-baseline.md](docs/agents/test-baseline.md)
explains what a green run looks like.

## Project map

```
TechPulse/
├── Pure/        logic that touches only its arguments (easy to test)
├── Services/    feeds, on-device intelligence, Packs, storage
├── Models/      SwiftData models
├── Views/       SwiftUI screens
└── Intents/     Siri and Shortcuts
TechPulseWidget/ home-screen widget
Tests/           Swift Testing unit tests and XCUITest journeys
docs/adr/        why things are the way they are
```

[CONTEXT.md](CONTEXT.md) defines the words the code uses. [ROADMAP.md](ROADMAP.md)
says what is next, and [DEVLOG.md](DEVLOG.md) records how it got here.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/Ooolaa/TechPulse/issues).
Please open an issue before starting a pull request; [CONTRIBUTING.md](CONTRIBUTING.md)
explains why, and lists the house rules.

## License

[MIT](LICENSE)
