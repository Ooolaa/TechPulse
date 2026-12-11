# Contributing to TechPulse

Thanks for wanting to help. TechPulse is a small, opinionated app, so please
**open an issue before starting a pull request**. That way nobody spends a
weekend on something that clashes with a decision already made.

## Build it

You need a Mac with **Xcode 27.2** and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
A free Apple ID is enough to run it on your own iPhone; no paid developer
account needed.

```bash
brew install xcodegen
xcodegen generate          # makes TechPulse.xcodeproj from project.yml
open TechPulse.xcodeproj
```

Edit `project.yml`, never the generated project file. The app runs on iOS 26
and later.

## Test it

```bash
xcodebuild -scheme TechPulseUnitTests \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

On an iOS 27 simulator, 13 tests that need Apple's sentence embedding always
fail, because the simulator never downloads it. They must pass on a real
device. [docs/agents/test-baseline.md](docs/agents/test-baseline.md) says what a
green run looks like.

Apple's on-device model does not run in the simulator at all, so anything that
uses it (summaries, Easy version, map explanations) has to be checked on an
iPhone with Apple Intelligence.

## House rules

- **Privacy first.** Nothing the reader is reading leaves the phone. Every
  outbound connection is listed in [PRIVACY.md](PRIVACY.md); a change that adds
  one updates that file in the same pull request.
- **No third-party dependencies.** Apple frameworks only.
- **`TechPulse/Pure/` is pure.** Code there touches only its arguments: no
  SwiftData, network, defaults or model calls.
- **Big decisions get an ADR** in [docs/adr/](docs/adr/). Read the ones near
  your change first; [CONTEXT.md](CONTEXT.md) explains the words the code uses
  (Pack, Concept, Cluster, Source).
- Swift 6 strict concurrency, SwiftUI, SwiftData, Swift Testing.

## Reporting a bug

Use the [bug report form](https://github.com/Ooolaa/TechPulse/issues/new?template=bug_report.yml).
Say whether your device has Apple Intelligence; many features take a different
path without it.
