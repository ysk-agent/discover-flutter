# Dev-loop log: golden (VM) vs hot reload (interactive session)

Purpose (Yosuke, 2026-12-05): keep a record so the choice between
VM golden tests and the interactive-session hot-reload loop can be
reviewed later from evidence, not memory.

Record per use: date, task, method, setup time, iteration time,
what it verified, what it could not verify, friction encountered.
Append entries; do not rewrite old ones. Conclusions go in the
review section at the bottom, dated.

## Methods

- **Golden (VM)**: `flutter analyze` / `flutter test` /
  `flutter test --update-goldens` on the Muse VM
  (Flutter 3.50.1, `~/workspace/toolchains/flutter-3.50.1`).
  Runs on flutter_tester; no Gradle, no emulator.
  The VM is the golden reference environment.
- **Hot reload (session)**: `flutter-interactive-spike` workflow in
  `ysk-agent/android-ci`; runner joins the tailnet, SSH in,
  `flutter run` resident in tmux on the emulator, edit over SSH,
  send `r` to tmux. Session lifetime is time-boxed
  (`lifetime_minutes`, default 60); no idle detection.
- **CI build**: this repo's `build.yml` (analyze-test + build-apk
  in parallel). Not a dev loop, but the release gate; timings
  recorded for comparison.

## Entries

### 2026-12-05 — v0.1.0 first build (CI only, no golden, no session)

- Task: initial client (row UI, two-stage swipe, WebView reader,
  contract client), written blind on the VM.
- CI run 47503222807: failed. analyze: `material.dart` deprecated
  in Flutter 3.50.2 (use `material_ui`), underscore infos.
  build-apk: `:webview_flutter_android:lintVitalAnalyzeRelease`
  crashed inside Android lint (lint bug, not app code).
- CI run 47503681668: analyze-test success (~1m06s); release APK
  built, then the signer-print step failed (`$ANDROID_HOME` unset).
- CI run 47504112787: both jobs success. analyze-test 43s,
  build-apk 4m28s. APK 0.1.0+1, SHA-256
  `fe4f351599e5df68914c6879263bc635328864bac5ab94e1f2c2980d11cdab84`,
  signer cert SHA-256
  `2191aa5291a77c9a53b90786f315836b306b57bb88dd3ce6142fdd758e9daac1`
  (matches the pinned key; first build of this applicationId, so
  this establishes the signer).
- Verified: compiles, analyzes, unit tests pass, signed APK.
- Not verified: anything visual or interactive. The whole UI was
  written without seeing it once.

### 2026-12-05 — VM Flutter install + first golden

- VM Flutter 3.50.1 installed (main chat, same day). Note the
  session workflow installs `channel: stable` unpinned, so the
  runner had 3.50.2 — version skew between golden reference (VM)
  and session/CI. Pin before relying on cross-environment goldens.
- Added `test/article_row_golden_test.dart` (normal / explore /
  finance rows, no thumbnail, fixed 3h-old timestamps).
- First run `--update-goldens`: 1m58s wall, including first
  `pub get` and a network approval wait.
- Warm verify run: 11.5s wall for the single golden test.
- Finding: golden text renders as Ahem blocks (flutter_test
  default font). Layout, spacing, wrapping and overflow are
  verifiable; typography, Japanese glyph rendering and
  readability are not, unless a real font is loaded in the test.
  The golden PNG is 3.4 KB and diffs will be layout-only.

### 2026-12-05 — first interactive session from mio

- Dispatched `flutter-interactive-spike` (android-ci run
  47504315705, lifetime 60m) at 18:27 JST. Steps through
  "Publish session info" completed quickly; emulator-ready flag
  was already present at first SSH (~4 min after dispatch).
- SSH: first attempt timed out during banner exchange (first
  tailnet-tunnel request needed approval; 15s ConnectTimeout was
  consumed by it). Retry with 30s: OK. mio's key works.
- `flutter`/`adb` are not on the SSH PATH; use
  `/opt/hostedtoolcache/flutter/stable-3.50.2-x64/flutter/bin`
  and `$ANDROID_HOME/platform-tools`.
- Clone + `pub get`: ~10s.
- `flutter run` attempts 1–3: Gradle failed in ~7s resolving
  Kotlin artifacts — Maven Central (`repo.maven.apache.org`)
  returned 429 to the runner IP. CI's build-apk had succeeded
  minutes earlier on another runner, so this is per-IP rate
  limiting, not the project. Verified from the runner with curl:
  central 429, Google maven 200, Google's central mirror
  (`maven-central.storage-download.googleapis.com/maven2`) 200,
  plugin portal 200 (but its `/m2` redirects to central → 429).
- Workaround that finally worked (session-local, not committed):
  a Gradle init script (`~/.gradle/init.gradle.kts`) that clears
  and re-adds repositories in `beforeSettings` pluginManagement
  (google, central mirror, plugin portal last — portal is needed
  for the `org.gradle.kotlin.kotlin-dsl` marker, which is not on
  the mirror) and in `settingsEvaluated`
  dependencyResolutionManagement (google, mirror), plus
  `allprojects { buildscript { repositories { ... } } }` for
  plugin subprojects' own buildscript repos, plus editing the
  session clone's `android/build.gradle.kts` to replace
  `mavenCentral()` with the mirror (project repositories cannot
  be overridden from an init script under
  FAIL_ON_PROJECT_REPOS). Dead ends worth not repeating:
  init-script `allprojects { repositories }` (rejected),
  mirror-only pluginManagement (kotlin-dsl marker missing),
  leaving `mavenCentral()` anywhere (one 429 poisons the whole
  resolution; Gradle 9.5 then masks the cause behind an NPE in
  its failure printer: `path is null`).
- Also downloaded NDK r28c on first successful resolution.
  `assembleDebug` then succeeded in 1m50s (108 tasks executed).
- App launched on the emulator; screenshot verified Feed with
  real OGP thumbnails (NIKKEI, Datasette), Japanese titles,
  meta lines. Finding only visible here, not in golden: the
  finance meta line truncates the price context
  (`51200 …`) at phone width.
- Hot reload verified by mio: edited the app-bar title in the
  session clone, sent `r` to tmux —
  `Reloaded 1 of 1281 libraries in 423ms`.
- WebView verified: tapped a row, the real Simon Willison
  article loaded in-app.
- Dispatch (18:27 JST) to first screenshot (18:48 JST) was
  ~21 minutes, almost all of it the Maven 429 fight; emulator
  itself was ready in ~4 minutes. With the init-script
  workaround known, a repeat session should be dispatch →
  SSH → clone → run in roughly the emulator-ready time plus
  one Gradle build (~2 min). Baking the mirror init script
  into the spike workflow would remove the fight entirely;
  not yet done.
- Golden test is tagged `golden` and excluded in CI
  (`flutter test --exclude-tags golden`), per the
  reference-environment rule above.

### 2026-12-05 — meta-line truncation fix (golden missed it, session caught it)

- The emulator screenshot showed the finance price truncated
  (`51200 …`). The golden did not catch this: its finance row
  has no topic and a short source name, and the golden surface
  is wider than the phone row. Lesson: golden cases must use
  realistic worst-case meta content (long source + topic +
  instrument + price) at phone width, or truncation bugs pass.
- Fix: finance context before topic in `metaLine`, topic
  dropped when it repeats an instrument, so ellipsis truncates
  the topic first.
- VM verify: `flutter test` all 8 passed in 11.7s wall;
  golden unchanged.
- Hot-reload re-verify on the live session (run 47504315705):
  reload 438ms, screenshot shows `51200 → 51840` fully visible
  with the ellipsis after it. The full loop for this fix was:
  session screenshot caught it → VM edit + test (~12s) →
  session hot reload + screenshot (~15s including SSH/scp).

## Review

Not yet. Review after both loops have been used for real UI
iteration, not just setup verification.

### 2026-12-06 — OGP thumbnails mostly missing (Yosuke report)

- Yosuke: "OGPの表示できてないね". Verified per page with
  httpx: most fake-feed pages have no og:image at all (Simon
  Willison articles have neither og:image nor any <img>);
  only Nikkei and Datasette Lite had one, matching exactly
  which rows showed images on the emulator.
- Fix (commit cccc081): resolver fallback chain
  og:image -> twitter:image -> apple-touch-icon -> first
  content <img> (logo/icon/sprite/avatar/favicon, .svg/.gif
  and width<100 skipped).
- Emulator verify (session run 47561312648): Publickey row
  now shows its article thumbnail (first content img),
  Nikkei rows show the NIKKEI touch icon, Datasette Lite
  unchanged (real og:image). Simon quoting rows and Hacker
  News remain placeholders - those pages genuinely have no
  usable raster image; the real fix for coverage is the
  backend supplying thumbnail_url, as the contract intends.
- Friction: the first SSH to a fresh runner IP needs a
  tailnet approval card; it expired once (04:47 JST) and the
  retry needed Yosuke's tap. Budget for that in session work.
