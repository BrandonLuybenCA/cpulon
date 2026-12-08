# CPULON

A custom iPhone browser — Swift + WKWebView. Built by Brandon Luyben.

## Status

Skeleton only (v0.1.0): one full-screen web view that loads DuckDuckGo.
No features yet — tabs, bookmarks, history, Lite Mode, AI, optimizers and
games all come later, one at a time.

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
xcodebuild -project CPULON.xcodeproj -target CPULON \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## Project layout

- `CPULON/` — the app: `AppDelegate.swift`, `SceneDelegate.swift`,
  `ViewController.swift` (the single WKWebView), `Info.plist`,
  `LaunchScreen.storyboard`, `Assets.xcassets`
- `.github/workflows/build.yml` — CI build + unsigned IPA artifact
