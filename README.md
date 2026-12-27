# لقطتي Laqtati

Snaptube-like video downloader for Android, with its own identity:
paste a link or browse inside the app and tap download. Arabic +
English, no account, no ads. Built for Ahmed, 2026-12-27.
Version 1.0.0+1, proposed applicationId `dev.ahmed.laqtati`
(awaiting Ahmed's confirmation before official publishing).

## What it does

- Paste a link (or share one into the app from YouTube / Facebook /
  Instagram / TikTok / X …), see thumbnail, title, duration, uploader,
  then pick a quality (144p up to best) or audio-only MP3/M4A.
- Built-in browser with site shortcuts (YouTube, Facebook, Instagram,
  TikTok, X, Vimeo), address/search bar, back/forward/reload, and a
  download button that probes the current page. Browser cookies stay
  inside the WebView and are never extracted.
- Download queue: progress %, speed, ETA, pause/resume/cancel/retry,
  persisted across restarts, background foreground-service
  notification, Wi-Fi-only mode, concurrent-download limit.
  Pause kills the engine process and keeps the partial file; resume
  continues it (yt-dlp `--continue`, HTTP Range for direct files).
- Library: play inside the app, share, delete, open location.
  Finished files are published to **Downloads/Laqtati** via MediaStore
  (API 29+) so they appear in the gallery and file managers, or to a
  folder the user picks (SAF). On older Android without a chosen
  folder the file stays in the app folder and is labelled as such.
- History of fetched/downloaded links, clearable.
- Settings: language (Auto/Arabic/English, applied immediately),
  theme, save folder, default quality, Wi-Fi only, concurrency,
  yt-dlp engine version + in-app engine update.
- Named error states (invalid link, unsupported site, private/login,
  age-gated, region-locked, expired, offline, low storage, permission,
  engine outdated) — raw extractor output is never shown.

## Engine and licences

Downloads run entirely on-device with **yt-dlp** (Unlicense) +
**FFmpeg**, through **youtubedl-android 0.18.1** (GPL-3.0), wired
directly over a Kotlin platform channel
(`android/.../EngineBridge.kt`). The pub.dev `extractor` wrapper was
audited and rejected: old Groovy build (compileSdk 34, AGP 8.11
classpath) against this project's AGP 9.3.1 / Kotlin 2.4.20 toolchain,
a broken output-path result, bundled aria2c we do not need, and no
speed in its progress events.

**Licence consequence, plainly:** youtubedl-android and FFmpeg are
GPL-3.0, so Laqtati as distributed is GPL-3.0 and its source must be
available to anyone who receives the APK. See `NOTICE.md`. The app
also shows this in Settings → Open-source licences.

Direct media-file URLs (mp4/mp3/…) use a resumable HTTP downloader
instead of yt-dlp.

## Honest limits

- **APK size is large** — roughly 60–80 MB per architecture — because
  a Python runtime, yt-dlp, QuickJS and FFmpeg ship inside.
  youtubedl-android 0.18.1 ships arm64-v8a, armeabi-v7a and x86_64
  (verified from the AARs), so all three split APKs have a working
  engine.
- **No bypassing**: private, paid, login-walled, age-gated or
  DRM-protected content is not downloaded; the app names the state.
- **Sites break**: extractors rot when sites change. The in-app
  engine update (Settings) is the fix path; some blocks (bot checks)
  may still stop a site until yt-dlp catches up.
- **Google Play is unlikely** to accept a YouTube downloader;
  distribution is direct APK (GitHub), split one file per
  architecture.
- Download only content you have the right to save, for personal
  use, respecting each site's terms.

## Build route

Local APK builds are blocked in the build environment (Gradle cannot
tunnel through its proxy — see `~/memory/topics/apk-build-errors.md`),
so APKs build on GitHub Actions: `.github/workflows/build-apk.yml`
(format → analyze → test → `flutter build apk --release
--split-per-abi` → per-APK single-ABI + engine-lib verification →
SHA256SUMS). Debug-signed until Ahmed provides the fixed signing key.
Nothing has been pushed or published yet.

Local checks:

```sh
flutter pub get
dart format lib test
flutter analyze --no-fatal-infos
flutter test
flutter test build-evidence/screenshot_test.dart --update-goldens
```

## Pending Ahmed steps

1. Confirm applicationId `dev.ahmed.laqtati` (or choose another).
2. Choose the GitHub repo name/visibility (proposed public
   `veyrion-dev/laqtati` — public also satisfies the GPL-3.0 source
   requirement; private would still oblige source to APK recipients).
3. Provide the one fixed signing key (keystore + passwords as repo
   secrets) for official signed releases; until then builds are
   debug-signed test builds.
4. First device test on the Infinix HOT 50: install the arm64 APK,
   probe + download a public video, pause/resume, check the file in
   Downloads/Laqtati and the gallery, background notification, and
   the browser download button on a real video page.
