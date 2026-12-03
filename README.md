# MusicProto (codename)

A **measuring tool, not a product.** A small native iOS 26 app that answers three questions:

1. How does the **official embedded YouTube player** (IFrame API via
   [YouTubePlayerKit](https://github.com/SvenTiigi/YouTubePlayerKit) 2.0.5+) behave on a real
   iPhone across foreground, app switch and lock?
2. What share of **popular music videos** actually allow embedded playback?
3. What does a **Liquid Glass** shell (iOS 26 `TabView` with a search-role tab, bottom accessory,
   `glassEffect`) look like for this kind of app?

The codename lives in one place: `APP_DISPLAY_NAME` in `Config/Base.xcconfig`. Xcode target,
module and scheme are the generic `Prototype`, so a rename never touches code or CI.

> **Policy note.** This is an experimental build for the owner's own devices, distributed only via
> TestFlight internal testing (the export options set `testFlightInternalTestingOnly`).
> Background playback of the embedded player is restricted by YouTube's API policies; the
> background behaviour here exists to measure how the player behaves, sits behind a toggle, and is
> isolated in one file, `Sources/Playback/BackgroundExperiment.swift` (plus the lines marked
> `BackgroundExperiment` and `UIBackgroundModes`), which is to be removed before any wider use.
> There is exactly one player view for the app's lifetime. It is fully visible in Now Playing's
> Video mode; in Song mode and while Now Playing is closed it stays mounted but is covered by the
> UI (YouTube's policies expect the player to be visible: another reason this build stays
> internal). Playback uses only the official IFrame player and YouTubePlayerKit's documented API;
> data comes only from the YouTube Data API v3. No stream URLs, no extraction, no private
> endpoints, no injected JavaScript, no media caching (thumbnails are loaded from the URLs the Data
> API returns).

## Layout

```
project.yml                  XcodeGen spec (the .xcodeproj is generated, never committed)
Config/Base.xcconfig         codename + BUNDLE_ID / DEVELOPMENT_TEAM placeholders, includes Secrets
Config/Secrets.example.xcconfig   copy to Config/Secrets.xcconfig (gitignored)
Config/ExportOptions.plist   TestFlight export (app-store-connect, upload, internal only)
App/                         @main entry + asset catalog (placeholder 1024 px icon)
Sources/Core/                pure logic: API client + models, ISO 8601 durations, play queue + shuffle,
                             version badges, library document + migration, log format, coverage maths
Sources/Services/            EventLog, AudioSessionManager, NowPlayingManager, SearchModel, CoverageRunner,
                             LibraryStore (JSON in Application Support, behind LibraryPersistence), AppSettings
Sources/Playback/            PlayerController (the one player), SleepTimer, BackgroundExperiment, AppModel
Sources/DesignSystem/        "Graphite & Capri" tokens, glass helpers, artwork (incl. procedural covers), components
Sources/Views/               RootView (shell + the one player view), Home/Library/Playlist, Search,
                             Now Playing (+ queue, sleep timer), Settings (Developer: Coverage, Log)
Tests/                       Swift Testing unit tests for the pure parts
NOTICE.md                    third-party notices
```

The UI follows the approved "Graphite & Capri" mockups: content on opaque graphite surfaces, Liquid
Glass only on controls (tab bar, mini-player, floating buttons, sheets), capri only for state.

## Setup

### Secrets and variables (GitHub > Settings > Secrets and variables > Actions)

| Kind | Name | What |
|---|---|---|
| Secret | `YOUTUBE_API_KEY` | YouTube Data API v3 key. Optional for CI builds (the app then shows "API key missing"). Restrict it in Google Cloud to the YouTube Data API and to your iOS bundle ID (the app sends `X-Ios-Bundle-Identifier`). It ends up inside the app's Info.plist, so treat it as semi-public. |
| Secret | `ASC_KEY_ID` | App Store Connect API key ID |
| Secret | `ASC_ISSUER_ID` | App Store Connect issuer ID |
| Secret | `ASC_KEY_P8` | the `.p8` file, base64-encoded: `base64 -i AuthKey_XXXX.p8` |
| Variable | `BUNDLE_ID` | e.g. `com.yourname.musicproto` |
| Variable | `DEVELOPMENT_TEAM` | your 10-character Team ID |

Also needed for TestFlight: an **App Store Connect app record** with the same bundle ID, and an
API key with a role allowed to create certificates/profiles for cloud signing (Admin is the safe
choice). The placeholder icon in `App/Assets.xcassets` is a real 1024x1024 opaque PNG, so uploads
won't be rejected for a missing icon; replace it with a real one whenever you like.

### Local (on a Mac)

```sh
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # then put your key in it, no quotes
xcodegen generate
open Prototype.xcodeproj
```

For a device build set `BUNDLE_ID` and `DEVELOPMENT_TEAM` in `Config/Secrets.xcconfig`.

## Workflows

- **Build & Test** (`.github/workflows/build.yml`): runs on every push/PR and manually
  (Actions > Build & Test > Run workflow). macOS 26 runner, Xcode 26.6, XcodeGen, builds and runs
  the unit tests on an iPhone 17 simulator with signing disabled. On failure, the `.xcresult` and
  the raw `xcodebuild` logs are attached as an artifact. Whenever the app builds, a Screenshots
  step launches it in the simulator with DEBUG-only launch arguments (see
  `Sources/Core/DebugLaunchOptions.swift`: `-initialTab home|library|search|coverage|log`,
  `-demoLibrary` (fictional in-memory library, never saved), `-emptyLibrary`, `-demoResults`,
  `-demoVideoID <id>`, `-openNowPlaying song|video`, `-openQueue`, `-openSleepTimer`,
  `-openPlaylist`, `-playlistEdit`, `-libraryGrid`, `-openAddToPlaylist`, `-openSettings`,
  `-reduceTransparency`, `-scrollToBottom`, `-demoQuery "<text>"`, `-demoPlayFirst`) and uploads
  PNGs of every screen (01-home ... 17-log; 11 is Now Playing with Big Buck Bunny loaded), plus
  the app's event log, as the `screenshots` artifact. Only a manual run with `real_search: true`
  (`gh workflow run build.yml -f real_search=true`) also shoots a real search for "Daft Punk Get
  Lucky" and its first embeddable result playing (18/19); that spends 2 of the ~100 daily
  search.list calls, so push and PR runs never do it. The step fails without uploading if the
  API key turns up in any uploaded file.
- **TestFlight (internal)** (`.github/workflows/testflight.yml`): manual only. Archives Release
  with automatic signing via the API key, sets the build number to `github.run_number`, exports
  with `destination=upload` and uploads. Then add yourself as an internal tester in App Store
  Connect > TestFlight.

The first CI run will probably surface a few compile errors (the code was written without a Mac);
see the report that accompanied the scaffold for the most likely spots.

## Using it / reading the output

**Search tab.** Search runs only when you press Search (each search costs 100 of the default
10,000 daily quota units; repeat queries are served from an in-memory cache). Results are enriched
with one `videos.list` call (duration, `status.embeddable`), ranked official-first (stable) and
badged Official / Video / Live / Cover / Sped-up from title and channel. Filter chips filter
locally (no extra calls). Non-embeddable results are greyed with the reason but still tappable,
so you can watch the player's error. Tapping a result plays it and queues the list;
next/previous and auto-advance skip API-non-embeddable items. Swipe or long-press a row for Play
Next, Add to Queue, Add to Playlist… and Favourite.

**Queue.** Up Next (songs you added) plays before the rest of the list and survives starting a
new list. Shuffle reorders only the songs not yet played (no repeats until the list completes).
Previous restarts the song if more than 3 s have played.

**Library.** Favourites, playlists, recently played and pins are stored in
`Application Support/library.json` (versioned, written atomically). Settings > Library > Export
shares a copy.

**Background experiment.** Play something, then switch apps / lock the phone, wait, come back,
and export the log. With "Background playback" ON (Settings > Playback, default ON), if the player
pauses within ~3 s of leaving the foreground and you didn't pause it, the app calls `play()` once
and retries at most twice, 0.5 s apart.

**Event log (Settings > Developer).** Every line is one event, `key=value`, newest first on screen and appended to
`Documents/musicproto-events.log` (Export shares the file). Format:

```
2026-12-02T10:11:12.250Z up=1234.568 cat=player ev=state state=paused prev=playing prev_dur_s=41.200 video=dQw4w9WgXcQ mode=normal intent=play scene=background
```

`up=` is seconds since boot (monotonic), `scene=` is the scene phase at the time. Useful greps:

```sh
grep 'cat=scene'                    log.txt   # foreground/background transitions
grep 'cat=player ev=state'          log.txt   # every IFrame state change
grep 'cat=player_error'             log.txt   # onError codes (100/101/150/153...), page-level failures
grep 'cat=resume'                   log.txt   # watch_start / pause_detected / attempt / check / result / followup
grep 'cat=resume ev=result'         log.txt   # one line per auto-resume episode: success=true|false attempts=N
grep 'cat=audio'                    log.txt   # session activation, interruptions, route changes
grep 'cat=remote'                   log.txt   # lock-screen / Control Center commands we received
grep 'ev=webkit_media_state'        log.txt   # WKWebView's own media state vs. the IFrame state
grep 'webcontent_process_terminated' log.txt  # WebKit killed the player page in the background
```

If lock-screen controls show metadata we never set, or our `cat=remote` lines are missing while
playback still toggles, WebKit's own Now Playing session won - that is one of the things being
measured.

**Coverage (Settings > Developer).** Starting a run opens Now Playing in Video mode above a
half-height sheet so the player stays visible. "Run coverage test" fetches the US Music most-popular chart with `videos.list`
(4 pages x 50 = 200 videos, 4 quota units; `search.list` is not used), then loads each video muted
in the visible player for up to 12 s, keeping it 3 s once playing. Running tally on screen; the
summary reports % playable, % where the API said embeddable but playback failed (of all, and of
API-embeddable), and a breakdown by IFrame error code. It is cancellable, keeps the screen awake,
and stops if the app leaves the foreground. Export CSV columns:

```
index,video_id,title,channel,api_embeddable,api_region_blocked,privacy_status,duration_s,outcome,error_code,seconds_to_play,detail
```

`outcome` is `playing`, `error_<code>`, `timeout` or `load_failed`. The same results are in the
log as `cat=coverage ev=result` lines and one `cat=coverage ev=summary` line.
