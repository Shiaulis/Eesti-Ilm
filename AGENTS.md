# AGENTS.md

## Overview

Shared rules for all telbin.dev repos (git, web stack, Eesti Ilm product docs) live in [telbin-home](https://github.com/Shiaulis/telbin-home) (`AGENTS.md`, `docs/`). This file holds only what is specific to this repo and wins for work inside it.

Eesti Ilm is an iOS weather app for Estonia showing [ilmateenistus.ee](https://www.ilmateenistus.ee) forecasts in a list and home-screen widget (v2.3 in development). Both share the `WeatherCore` dynamic framework (fetching, XML parsing), which depends on `Networking` (HTTP layer).

## Requirements

- Xcode 27.2+, Swift 6 language mode, minimum deployment target iOS 27.0.
- `project.xcproj` uses Xcode's JSON project format (Xcode 26 and earlier cannot open it).
- SwiftFormat (`brew install swiftformat`). Releases only: Ruby (`.ruby-version`) and Bundler.

## Repo layout

| Path | Contents |
| --- | --- |
| `EstonianWeather.xcodeproj` | `project.xcproj` (JSON); schemes `EstonianWeather`, `EstonianWeatherWidgetExtension` |
| `EstonianWeather/` | App target (programmatic UIKit, no storyboards, scene lifecycle) |
| `EstonianWeatherWidget/` | WidgetKit extension (SwiftUI) |
| `Networking/`, `WeatherCore/` | Dynamic frameworks (`swift-http-types`; `SWXMLHash` + `Networking`) |
| `EstonianWeatherTests/`, `NetworkingTests/`, `WeatherCoreTests/` | Unit test targets (Swift Testing) |
| `Resources/` | `Localizable.xcstrings`, `EstonianWeather.xctestplan`, `Settings.bundle` |
| `docs/localization.md` | Localization, String Catalog, and Crowdin rules |
| `docs/app-store-screenshots.md` | App Store screenshot set and header image, capture and upload |
| `ReleaseRelatedInfo/` | README images, icon sources, App Store header source (`AppStoreHeader/header.html`) |
| `fastlane/` | `Fastfile` (`metadata`, `screenshots`, `beta`), `metadata/`, `screenshots/`, `testflight_notes.txt` |
| `.github/`, `.swiftformat`, `crowdin.yml` | CI (`ci.yml`), TestFlight (`testflight.yml`), Dependabot, formatting, Crowdin |

## Build, test, format

Run from the repo root.

```sh
swiftformat --lint .
```

```sh
xcodebuild build -project EstonianWeather.xcodeproj -scheme EstonianWeather -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

```sh
xcodebuild test -project EstonianWeather.xcodeproj -scheme EstonianWeather -testPlan EstonianWeather -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=latest' CODE_SIGNING_ALLOWED=NO
```

- Locally use any installed iPhone simulator. CI (`.github/workflows/ci.yml`) runs `lint` (`actionlint`, `swiftformat --lint .`) and `build-and-test` (`xcode-27` image, Xcode 27.2, newest available iPhone simulator).
- The `EstonianWeather` test plan runs all three test bundles; `WeatherCoreTests` hits live `ilmateenistus.ee` (needs network).
- Fix formatting with `swiftformat .` and commit it separately from other changes.

## App

- **UI**: `EstonianWeather` is programmatic UIKit-only (no storyboards; `AppDelegate`/`SceneDelegate`, partial `EstonianWeather/Info.plist`), single-window only (`UIApplicationSupportsMultipleScenes` off). `EstonianWeatherWidgetExtension` uses SwiftUI (WidgetKit requirement).
- **Embedding**: App embeds `Networking.framework` and `WeatherCore.framework` once in `EstonianWeather.app/Frameworks/`; widget links `WeatherCore` (and `Networking` transitively) and loads both via `@executable_path/../../Frameworks` without embedding copies.
- **Bundle IDs**: `com.shiaulis.EstonianWeather`, `com.shiaulis.EstonianWeather.EstonianWeatherWidget`, `com.shiaulis.Networking`, `com.shiaulis.WeatherCore`.
- **Xcode project**: Edit `EstonianWeather.xcodeproj/project.xcproj` directly (JSON5-like: comments and trailing commas — do not parse with strict JSON tools like `jq`). Preserve target and product `id` values (referenced by shared schemes and `Resources/EstonianWeather.xctestplan`). Never convert back to `project.pbxproj`.
- **Signing**: Automatic (cloud-managed in CI); never add certificates, profiles, `match`, or Xcode Cloud.

## Conventions

- Swift 6 with strict concurrency. Fix concurrency warnings; never silence them.
- Write new tests with Swift Testing (`import Testing`), not XCTest.
- `.swiftformat` is the style authority. Never add SwiftLint or Periphery.
- **Localization**: translating new or changed strings into Estonian is Claude's responsibility: Claude has Crowdin access via the connector as `telbin-bot` (Translator role). After changing source strings, wait for the source upload, translate them in Crowdin, leave them for Elisa's review (never approve), then sync and merge the `l10n_master` PR. English (`en`) and Estonian (`et`) only via `Resources/Localizable.xcstrings`. Every new string needs a translator comment; never edit `et` values by hand (Crowdin syncs them). Read [docs/localization.md](docs/localization.md) before changing UI text, `Settings.bundle`, or App Store metadata.
- **Design**: Visual work follows the design book in [Shiaulis/DesignBook-eestiilm](https://github.com/Shiaulis/DesignBook-eestiilm) (local `~/Developer/DesignBook-eestiilm`, sections `#icon`, `#palette`, `#type`, `#symbols`, `#primitives`). Read it before changing UI, and don't invent colors, fonts, or symbols it doesn't define.
- **Keeping `AGENTS.md` lean**: Only add cross-cutting rules needed in every session. Put task-specific guides in `docs/`, and let code and workflows document their own implementation.

## Dependencies and releases

- `Networking` and `WeatherCore` are in-repo frameworks, not versioned or tagged separately — change them in the same commit as app code.
- SPM dependencies (`SWXMLHash`, `swift-http-types`) live in `EstonianWeather.xcodeproj` (pinned in `Package.resolved`). Dependabot (`.github/dependabot.yml`) updates `github-actions` and `bundler` only.
- Each TestFlight upload requires a commit raising `CURRENT_PROJECT_VERSION` (keeping app, widget, and frameworks in sync) and updating `fastlane/testflight_notes.txt`.
- **Never run any fastlane lane (`metadata`, `screenshots`, `header`, `beta`) or trigger `.github/workflows/testflight.yml` or `.github/workflows/app-store-metadata.yml` unless the owner asks.**

## Git workflow

- Before every push run the format check, build and tests (see Shared rules).
- `CODEOWNERS` requests `@Shiaulis` on Dependabot and Crowdin (`l10n_master`) PRs. Never edit their descriptions.

## Shared rules

Copied from [telbin-home](https://github.com/Shiaulis/telbin-home) `AGENTS.md`, where they are kept. Change them there and in every repo's copy together.

- **Linear history.** Push straight to `master`, no PRs: `git pull --rebase`, run the format check, build and tests, then push. If the push is rejected, pull --rebase again, re-run the checks and push again. Never force-push `master`, and never merge `master` into a branch. PRs that still come in (Crowdin, Dependabot) are squash-merged.
- **Agents work as `telbin-bot`.** Author each commit as `telbin-bot <361091189+telbin-bot@users.noreply.github.com>` (`git -c user.name=telbin-bot -c user.email=361091189+telbin-bot@users.noreply.github.com commit ...`), never by changing the git config. Push and comment on GitHub with the `telbin-bot` login where the session has it.
- No new third-party dependencies, CDNs, remote fonts or trackers without the owner's approval.
- Keep changes scoped to the task. No drive-by refactoring.
- Never commit secrets or personal data (SSH keys, hostnames from secrets, API keys, Apple ID, private emails, phone numbers).
- Never mention the owner's Apple Developer account, membership or its status, in any file, commit, PR or comment.
- Never create or push tags.
