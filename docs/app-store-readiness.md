# Mac App Store Readiness

Last updated: 2026-10-31

This document tracks the first Mac App Store submission path for Running Overlay Studio.

## Current Release Target

- Target channel: Mac App Store first submission.
- Current release version: `0.1.6` (build `10` for the Mac App Store; the GitHub Release is build `9`).
- Submission status: `0.1.6` (build `10`) was submitted for App Review on 2026-10-31 and is awaiting a decision. It was archived from the same source as `main` commit `5616ff6`, which is the `v0.1.6` tag plus the toolbar and Media Pool fixes from #51.
- Target scope: existing core app capabilities, including FIT/GPX activity import, video import, timeline editing, overlay design, Route Map, Weather Widget, and transparent MOV export.
- Default branch: `main`; all changes land through pull requests.
- App Store name: `Running Overlay Studio`.
- Bundle identifier: `io.github.zijianwang90.runningoverlay`.
- Keychain service: `io.github.zijianwang90.runningoverlay.credentials`.

## Implemented Packaging Files

- `AppStore/Info.plist`: app bundle metadata, macOS 15 minimum, App Store video category, and ATS default-deny arbitrary loads.
- `AppStore/RunningOverlay.entitlements`: App Sandbox, user-selected file read/write access, app-scoped security bookmarks (so saved projects and Open Recent can reopen media and project files), and outbound network client access.
- `AppStore/Info.plist` also declares the exported `io.github.zijianwang90.runningoverlay.project` type (`.roproj`, conforming to `public.json`) and registers the app as its owner.
- `AppStore/PrivacyInfo.xcprivacy`: privacy manifest declaring no tracking and no collected data, plus required-reason API declarations for file timestamps and app-scoped user defaults.
- `AppStore/Assets.xcassets`: production Running Overlay Studio app icon in all ten
  macOS icon slots plus the app accent color.
- `Config/AppStore.xcconfig`: release defaults for the selected bundle id,
  marketing version, build number, deployment target, and a local signing
  include.
- `Config/LocalSigning.xcconfig.example`: template for ignored local Apple
  Developer Team and signing overrides.
- `RunningOverlay.xcodeproj`: native macOS Application target with a shared
  scheme, Debug/Release configurations, App Sandbox entitlements, privacy
  manifest, resources, legal notices, and Archive support.
- `scripts/generate-xcode-project.rb`: deterministic project generator using
  the SwiftPM source/resource directories as the source list.
- `scripts/build-appstore-app.sh`: builds the SwiftPM release executable, assembles a macOS `.app`, copies resources and the privacy manifest, and signs with entitlements.
- `scripts/archive-appstore-app.sh`: creates a local `.xcarchive`-shaped artifact from the packaged app for preflight inspection.
- `scripts/validate-appstore-config.sh`: validates plist/json syntax and reports placeholder account/product values.
- `.github/workflows/release.yml`: validates `v*-rc.*` tags, signs the app with
  Developer ID, submits it for Apple notarization, staples the result, verifies
  Gatekeeper acceptance, and creates draft GitHub pre-releases with macOS arm64
  zip assets plus SHA-256 checksums.

## Build And Signing

Local ad-hoc package validation:

```sh
scripts/generate-xcode-project.rb
scripts/validate-appstore-config.sh
xcodebuild -project RunningOverlay.xcodeproj -scheme RunningOverlay \
  -configuration Debug CODE_SIGNING_ALLOWED=NO build
xcodebuild -project RunningOverlay.xcodeproj -scheme RunningOverlay \
  -configuration Release -archivePath /tmp/RunningOverlay.xcarchive \
  CODE_SIGNING_ALLOWED=NO archive
```

Distribution signing requires real Apple Developer account values. For the
Xcode archive path, copy `Config/LocalSigning.xcconfig.example` to ignored
`Config/LocalSigning.xcconfig` and set the Apple Developer Team ID:

```xcconfig
DEVELOPMENT_TEAM = YOURTEAMID
CODE_SIGN_STYLE = Automatic
```

The legacy SwiftPM bundle scripts can also be signed with environment values:

```sh
RUNNING_OVERLAY_BUNDLE_ID="com.yourcompany.RunningOverlay" \
RUNNING_OVERLAY_MARKETING_VERSION="1.0.0" \
RUNNING_OVERLAY_BUILD_NUMBER="1" \
RUNNING_OVERLAY_SIGN_IDENTITY="3rd Party Mac Developer Application: Your Company (TEAMID)" \
scripts/build-appstore-app.sh
```

The Xcode target is the App Store release path. SwiftPM remains the normal
development and test path, and the project generator keeps both paths on the
same source and resource tree.

## Privacy Inventory

- User files: FIT/GPX files, source videos, SVG/icon assets, overlay templates, and export destinations are chosen through `NSOpenPanel` / `NSSavePanel`. The app should not scan arbitrary user directories.
- Local storage: user overlay templates are stored as JSON under Application Support; the Marketplace catalog cache and installed components live under `Application Support/RunningOverlay/Marketplace/`.
- Network: Open-Meteo and optional user-configured OpenWeather historical weather requests, MapKit snapshot requests, and Marketplace catalog downloads from the project's GitHub Pages origin are outbound only.
- Credentials: the optional OpenWeather API key is stored in the user's macOS Keychain, excluded from project snapshots/templates, and sent only to OpenWeather when that provider is selected.
- Location: weather lookup uses GPS coordinates from the imported activity file. The app does not request the Mac's current location.
- Tracking/ads: none.
- User content upload: source videos and FIT/GPX files are not uploaded by the app.

## Community Content (Guideline 1.2)

Marketplace components and templates are user-generated content. The
mitigations, for App Review notes:

- Human review before listing: every release enters the catalog through a
  reviewed pull request in the content repository
  ([REVIEWING.md](marketplace/reference-catalog/REVIEWING.md)); the app only
  shows the published, hash-verified index.
- Reporting in the app: **Report a Problem…** on every listing, including
  delisted installed items, opens the public report form.
- Removal: maintainers delist a release by removing it from the index; the
  app stops listing and installing it at the next catalog load.
- Contact: the report form and the content repository's maintainer contact.
- Content is design data rendered locally; prompts are shown as untrusted
  plain text and never executed.

Before submission, confirm the published contact and the report response
time in REVIEWING.md.

## App Store Connect Metadata Draft

- Category: Photo & Video.
- Secondary category candidate: Sports.
- Subtitle draft: `Sports data overlays for running videos`.
- Description draft: Running Overlay Studio helps runners and video creators turn FIT or GPX activity data into transparent video overlays for editors such as Final Cut Pro, DaVinci Resolve, and Premiere.
- Keywords draft: `running,FIT,overlay,video,telemetry,Garmin,route,weather`.
- Review notes should explain how to import a FIT or GPX file, import one or more videos, match clips on the timeline, add overlays, and export alpha-capable MOV files.
- Privacy policy URL, support URL, marketing URL, copyright owner, and
  production screenshots are still required.

## Remaining Release Blockers

- Register `io.github.zijianwang90.runningoverlay` in the Apple Developer
  account and keep the Apple Developer Team ID in ignored
  `Config/LocalSigning.xcconfig`.
- Run privacy report / App Store validation with the final dependency graph, Keychain behavior, and signing identity.
- Verify the GitHub Release notarization workflow with the final Developer ID
  and App Store Connect API secrets before promoting a release candidate to a
  stable tag.
- Complete manual sandbox QA for file import, video import, template import/export, weather, MapKit, and MOV export.
- Confirm clip, full-activity, test-frame, test-clip, and overlay-JSON exports
  succeed after selecting a destination folder in the sandboxed app.
- Complete focused human review and App Store Connect upload of the generated
  en-US screenshots under `AppStore/Screenshots/v0.1.4/en-US/desktop@2x/`.
- Prepare the privacy policy, support URL, review notes, and sample review assets.
