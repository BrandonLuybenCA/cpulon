# CPULON

A custom iPhone browser — Swift + WKWebView. Built by Brandon Luyben.

## Status

Wave 1 done (v0.2.0): real browser UI — address bar (URLs or DuckDuckGo
search), tabs (open / close / switch), back / forward / reload / home,
bookmarks, history, and a start page with quick links. Later waves add
Lite Mode, tab groups, themes, AI, optimizers and games, one at a time.

## Releases

Each wave ships as a GitHub release with the unsigned `.ipa` attached —
grab it from the repo front page, import it into LiveContainer, launch it.
LiveContainer wants the IPA unsigned — the CI build never signs it.

## Build (CI)

Every push to `main` builds the app on a GitHub Actions macOS runner
and uploads an **unsigned** `.ipa` as the `CPULON-unsigned-ipa` artifact.

## Install (LiveContainer)

1. Open the latest successful run of the **Build CPULON** workflow.
2. Download the `CPULON-unsigned-ipa` artifact (it arrives as a zip —
   unzip it to get `CPULON-unsigned.ipa`).
3. Import the `.ipa` into LiveContainer and launch it.

LiveContainer wants the IPA unsigned — the CI build never signs it.

## Build locally (needs a Mac with Xcode)

```sh
xcodebuild -project CPULON.xcodeproj -scheme CPULON \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## Project layout

- `CPULON/` — the app: `AppDelegate.swift`, `SceneDelegate.swift`,
  `ViewController.swift` (the single WKWebView), `Info.plist`,
  `LaunchScreen.storyboard`, `Assets.xcassets`
- `.github/workflows/build.yml` — CI build + unsigned IPA artifact
