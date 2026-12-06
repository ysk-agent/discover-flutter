# Discover Flutter

Flutter client for the Discover-like article recommender: a feed ranked
by predicted satisfaction after reading, not by click probability.
Design: `moka/discover-recommender/design.md` and
`finance-variant-design.md` in the muse-workspaces mirror; the wire
contract is that directory's `CONTRACT.md`.

Application ID: `dev.moriya.discoverflutter` (new ID, installs beside
the old Android client `dev.moriya.discover`).

## Status

- v0.1.1: OGP thumbnail fallback (apple-touch-icon, first content image), meta-line finance price fix
- v0.1.0: Feed / Inbox / Sources / History / Settings tabs, row UI,
  two-stage swipe both directions (left: dislike → already known;
  right: inbox → inbox + high rating) with stage labels, colours,
  haptics and undo; long-press source sheet (Follow / Block / Unblock);
  history correction screen; exploration-rate setting (0–50%, sent to
  the backend as a fraction); persistent event queue with
  `client_event_id` idempotency; offline cache of feed and inbox.
- Articles open in an in-app WebView. Dwell and scroll completion are
  logged with the open event and are not model signals (design §5).
- Thumbnails come from `thumbnail_url` when the backend supplies it.
  Until then the client resolves the article page's real `og:image`
  itself as an interim fallback (the contract makes og:image a backend
  concern; remove the client resolver once the backend sends it).
- Without a backend URL (Settings), the app runs against an in-process
  fake backend with real article links; finance rows there are labelled
  samples and only exercise the card fields (instrument, price since
  publication, outcome state, expiry).
- Finance fields (`article_type`, `expires_at`, `instruments`,
  `price_at_publication`, `price_now`, `outcome_state`, `author_tier`)
  are nullable contract extensions; the base backend does not send
  them yet.

## Development

Flutter development uses the interactive GitHub Actions session in
`ysk-agent/android-ci` (`flutter-interactive-spike`): the runner joins
the tailnet, serves SSH, and keeps `flutter run` resident in tmux
against an emulator for hot reload. Formal CI in this repo
(`.github/workflows/build.yml`) runs analyze + tests and builds the
APK in parallel jobs.

Signing: CI writes `android/key.properties` from repo secrets
(`SIGNING_KEYSTORE_B64`, `SIGNING_STORE_PASS`, `SIGNING_KEY_ALIAS`,
`SIGNING_KEY_PASS`) and signs both debug and release builds with the
pinned key. Without `key.properties`, local builds fall back to debug
keys.

Signing certificate SHA-256:
`2191aa5291a77c9a53b90786f315836b306b57bb88dd3ce6142fdd758e9daac1`
