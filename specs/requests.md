# Request log

Requests that shaped the specification, oldest first. Each entry summarizes
what was asked and what changed. See [README.md](README.md) for the current
spec.

## 2026-09-25

1. **Run the app in web mode.** The app now runs as a Flutter web app. Chrome
   debug mode lost its debug connection, so it runs on the `web-server` device
   at http://localhost:8080.
2. **Add Flutter support to devbox and the dev container.** Added `flutter` to
   devbox, plus a `devbox run web` script. The dev container got the Dart and
   Flutter extensions and forwards port 8080.
3. **Redesign the app UI as a surveillance app.** Removed the demo UI entirely.
   The screen now has two panels: a large Cameras panel on the left and an
   Events panel on the right. The Events panel has Settings (gear) and Login
   (person) buttons at its top right.
4. **Keep a software specification in `specs/`.** Created this folder. A rule
   in [CLAUDE.md](../CLAUDE.md) keeps it up to date with every request.
5. **Make `devbox services up` start the Flutter app in web mode.** Added a
   `2-flutter-web` process to process-compose. It runs
   `scripts/flutter-web.sh`, which `devbox run web` also uses, and has an HTTP
   readiness probe. The health monitor now checks the web app too.
6. **Open all device cameras in the Cameras panel.** Added the `camera` plugin.
   The panel opens every available camera and shows them as a grid of live
   tiles, with loading, empty and error states.
7. **Add a Clip button (camera icon) to the top of the Events panel.** It sits
   before Settings and Login, and is a placeholder for now.
8. **Update the spec on every prompt.** Saved as a standing rule for the
   assistant. The CLAUDE.md rule now covers every request.

Also fixed along the way: relaxed the Dart SDK constraint from `^3.13.4` to
`^3.13.0`, because the dev container's Nix Flutter 3.47.0 ships Dart 3.13.0.
9. **Run the app on an iPhone.** Blocked: this Mac has only the Command Line
   Tools (no Xcode), and no iPhone was connected. Added the iOS camera
   permission string (`NSCameraUsageDescription`) so the app can open cameras
   once it's installed on an iPhone.
10. **Separate the Events header buttons more, add a startup event, and make
    events scroll like a timeline.** The buttons are now tonal filled, 8 px
    apart. An "Application started" card is pushed on launch. Events show in a
    scrolling timeline, newest first, and scroll to the newest event when it
    arrives.
11. **Keep the Events panel a fixed size, with the Cameras panel taking the
    rest.** Removed the narrow-screen stacked layout. Events is always 360 px
    wide.
12. **Move the Clip button to the top of the Cameras panel.** It's now in the
    Cameras header. The Events header keeps Settings and Login.
13. **Restart the server.** Restarted the local Flutter web server on
    http://localhost:8080.
14. **Use the Gruvbox soft dark colors.** Added a Gruvbox palette and a
    matching Material theme, with the page on bg0_s `#32302f`. Camera tiles
    and labels use palette colors instead of black and white, and the web
    manifest colors match.
15. **Remove the marker beside each event and show just the card.** Removed
    the timeline dot and rail. Events are now a plain scrolling list of cards,
    newest first.
16. **Make the Cameras panel title the app title.** It now reads "Presence"
    and links to https://presence.nu01.com in a new tab. Added
    `url_launcher`.
17. **Review the code, commit and push.** The review found one bug: disposing
    a camera tile whose camera had failed to open raised an uncaught async
    error, because `CameraController.dispose()` rethrows the initialize
    error. Fixed. Verified in a freshly built dev container image: 13/13
    tests pass, the web build succeeds, and `devbox services up` brings the
    database and the web app up healthy.
18. **Where is the spec, and open it.** It lives in `specs/`. Opened
    `specs/README.md` in the editor.
19. **Is there a popular event bus for Flutter?** Answered: `event_bus` on
    pub.dev, or the more common alternatives (a broadcast `Stream`, Bloc,
    Riverpod). No change; the existing `EventLog` store stays for now.
20. **Always use a separate PR.** Added the rule to CLAUDE.md and saved it to
    the assistant's memory. Opened PR #1 for the app work; this rule ships in
    its own PR.
21. **Sync git.** Fetched from `origin`. Local and remote branches were
    already in sync.
22. **Use a plain broadcast stream as the event bus.** Added `AppEventBus`, a
    broadcast `StreamController`, exposed through `AppEventBusScope`.
    `EventLog` now subscribes to it instead of being pushed to directly. A
    test caught the startup event being dropped when the log subscribed
    lazily; fixed by subscribing before publishing.
23. **Merge everything to main, and start on clip videos.** Merging was
    blocked by the permission system, since it merges without review, so PRs
    #1–#3 are left for the user to merge. Planned clip videos: all cameras,
    including the moments before the press, shown as an event card with
    playback.
24. **Always record; on Clip, publish `ClipRequested` with the current frame
    as thumbnail; keep the previous 15 s and the next 15 s; make the previous
    part playable immediately and the next part as soon as it exists.** Added
    a web camera layer built on browser APIs, with a rolling `RecorderPool`
    per camera, `ClipRequested` events with clip cards, and a player that
    continues from the before part into the full clip.
25. **Clips must play 30 s: the previous 15 s and the next 15 s.** The player
    plays one continuous before + after window, and stops exactly at its end.
26. **Make that time configurable in a Settings pane, opened by the Settings
    button and hidden at first.** Added an end-drawer Settings pane with
    before/after sliders (5–60 s, default 15 s).
27. **Rebuild and restart the server.** Restarted the dev server with the clip
    feature.
28. **Capture audio as well.** Cameras record the default microphone (one
    permission prompt for camera and microphone), in WebM with Opus. Recording
    falls back to video-only if the microphone is denied.
29. **Playback must have audio as well.** The clip player is unmuted, and
    never falls back to muted playback; if autoplay with sound is blocked, it
    waits for a tap on play.
30. **Save all video clips and events to local storage so app data survives a
    refresh, with events referencing their clips and cameras correctly; think
    about the best storage first.** Discussed Flutter storage options:
    `shared_preferences`, files, and embedded databases (drift, sqflite,
    sembast, Hive/Isar, ObjectBox, Realm).
31. **Drift or IndexedDB?** Recommended IndexedDB directly for now: clips are
    web-only, it stores binary recordings directly with atomic transactions,
    and it needs no WASM or code-generation setup. drift stays the upgrade
    path.
32. **Go ahead with IndexedDB.** Added the `presence` IndexedDB database
    (via `idb_shim`) with cameras, events, clips, media and settings stores,
    and stable IDs linking events, clips and cameras. Clips are saved in two
    steps (before part, then full clip, which deletes the before-only file).
    Events, clips and settings are restored on launch, and interrupted clips
    keep their before part. Defaults chosen: delete the before-only file once
    the full clip is saved; keep everything (no retention limit yet).
33. **Getting an error (a RangeError): check, rebuild, fix, and check the
    logs.** The browser console showed the app failing at startup:
    `AppEvent.newId()` used `nextInt(1 << 32)`, and on web, shifts are
    32-bit, so `1 << 32` is 0 and `nextInt(0)` throws. The VM tests couldn't
    catch it, because there the shift is 64-bit. Fixed with a literal
    `0xFFFFFFFF`, rebuilt the server, and confirmed the browser console is
    clean and the app renders.
34. **Make the clip playable the moment its event appears, and update the
    event with the full clip once the next segment is captured.** Clip now
    publishes each camera's `ClipRequested` once its before part is ready
    (capped at 2 s, per camera), so the event starts out playable. When the
    full clip arrives, the same event is updated in place and in storage
    (`clipState: complete`).
35. **Port the app to Android and run it on the connected USB Android
    device.** Found a DOOGEE S40 on USB. The user chose to install the
    Android SDK via Homebrew (plus JDK 21) and to port clips fully. Added a
    native Kotlin camera layer: Camera2 + H.264/AAC encoders into an
    in-memory ring buffer, clips muxed to MP4. Also video_player playback,
    and file-based clip storage with a persistent sembast database. Removed
    the `camera` plugin.
    On the phone:
    - The fixed 360 px Events panel overflowed its 320 dp screen, so phones
      now stack the panels.
    - Cameras opened while the screen was off are blocked by Android, so
      they're now retried when the app returns to the foreground.
    - Unavailable cameras are listed compactly instead of taking tiles.
    - Full clips failed on out-of-order audio timestamps, so audio is now
      stamped from the sample count.
    - Thumbnails failed on the last-frame decode, so the retriever now falls
      back, and thumbnails run on their own thread.
    Verified on the device: recording, the 15.7 s before part and 30.1 s
    full clip with real audio, the thumbnail, persistence across relaunches,
    and playback.
36. **Change the UI completely.** The start screen is the camera, full
    screen, with a "Presence" title overlaid. The top right has Camera
    (selected), Events, Settings and Login. Each flips to its own screen, as
    traditional Android tabs following Material guidelines. For now: the
    camera with the clip trigger, the events stream, the settings, and login
    disabled. On Android and web.
    Implemented as app-bar tabs with `TabBarView` (tap or swipe), with a
    Clip FAB on the Camera tab, a snackbar with "View", readable-width Events
    and Settings screens, and Login as a disabled icon button. Verified on web
    (headless Chrome) and on the DOOGEE S40. The title link was removed;
    phones group unavailable cameras into one line.
37. **Restart the app on Android.** Restarted it through `adb`.
38. **Remove the "Back camera 0" message from the camera, use the default
    camera, and add a flip button beside Clip.** The camera screen now shows
    one camera (the default: the first back camera), with no overlays. A
    **Flip camera** button next to Clip switches back ↔ front, closing the
    old camera fully before opening the next. The camera layer became a
    `CameraBackend` that lists devices and opens one at a time, on both
    platforms. Verified on the S40: flip went from camera 0 to camera 1 in
    ~330 ms, and front-camera clips have thumbnails.
39. **Set up Xcode and the required CLIs for Flutter development.** On this
    Mac, Flutter, Homebrew and the Android SDK were already in place, but only
    the Command Line Tools were installed, so `xcodebuild` and the iOS SDK were
    missing, and CocoaPods wasn't installed at all. Installed CocoaPods 1.17.0
    from Homebrew and full **Xcode 27.0** from the Mac App Store, then
    `xcode-select --switch`, `xcodebuild -license accept`,
    `xcodebuild -runFirstLaunch` and `xcodebuild -downloadPlatform iOS` for the
    iOS 27.0 simulator runtime (the base Xcode no longer ships it).
    `flutter doctor` now reports no issues at all, and the app was verified
    building and running on an iPhone 18 Pro simulator.
    Along the way: the first `flutter doctor` run wrongly reported the Android
    SDK missing, so Android Studio was nearly installed before a re-run showed
    the existing SDK was fine; and `-runFirstLaunch` must come after
    `-license accept`, not before.
39. **Run on the USB-connected iPhone.** Not possible yet: Xcode isn't
    installed (only the Command Line Tools), there's no iOS camera layer yet
    (Swift/AVFoundation, like the Kotlin one), and signing needs an Apple
    team and a real bundle ID.
40. **Sync git.** Fetched: all branches matched `origin`. PRs #1–#9 are
    open and stacked.
41. **Rebuild and run the app again on Android.** Rebuilt and reinstalled.
    The camera, the tabs, and the Flip and Clip buttons all worked.
42. **The camera is extremely dark; make it brighter if there's a flag.** The
    cause was a fixed 30 fps capture range, which caps exposure at 1/30 s.
    The capture now uses a variable range (5–30 fps on the S40) and +1 EV
    exposure compensation by default, plus a Brightness slider in Settings
    (−2 to +2 EV, live, saved). Measured on the S40: average luma went from
    17 to 68.
43. **Camera orientation is wrong; make it match.** The preview was
    rotated twice: once by Camera2's SurfaceTexture transform and once by
    the app. Removed the app's rotation, keeping the portrait aspect, and
    locked the Android activity to portrait. Verified on the S40, back and
    front, by comparing the preview with a recorded frame of the same scene
    (recordings were already upright).
44. **Show how events are stored in the database.** Walked through live
    records pulled from the phone's database (events, clips, cameras, and
    how their IDs link).
45. **Show me the code.** Walked through `toRecord`, `Persistence._onEvent`,
    `EventStore._put` and the schema, `_ClipWriter.run`, and `allEvents`.
46. **What icon format should a Flutter app use? Generate non-default
    icons.** Explained the per-platform formats (Android densities and
    adaptive icons, iOS opaque sizes, web and maskable icons). Designed a
    lens icon as SVG, rendered it to PNG with headless Chrome, and generated
    icons for all platforms with `flutter_launcher_icons`. Verified on the
    S40.
47. **Measure motion in the video; if there's enough (configurable
    threshold), take a clip as if Clip was pressed; allow at most one
    automatic clip every 5 minutes (configurable).** Added a shared
    `MotionDetector` (frame differencing on 64×48 luma, with median
    brightness compensation), motion frames on web (canvas) and Android (a
    third YUV camera stream, with fallback), and triggering that needs 3
    consecutive frames and respects a cooldown. Automatic clips use the
    manual flow, titled "Motion detected". Settings: a switch, threshold,
    cooldown and live meter.
48. **Make the configurable settings persistent.** Everything in Settings is
    saved and restored (clip lengths, brightness, motion switch, threshold,
    cooldown), with tests that change each through the UI and check it
    after a refresh.
49. **Note those changes in the spec, and make the same work on Android,
    iPhone and web.** The spec already covered the motion clips; added a
    feature-parity table. Web and Android already had every feature. iOS had
    none (no camera code), so added a Swift camera layer with the same
    channel API as Android: AVFoundation capture, a VideoToolbox H.264 ring,
    `AVAssetWriter` clips with AAC audio, a Core Image thumbnail, motion
    frames, brightness, flip, and a mirrored front preview. Builds and runs
    on the simulator (the plugin answers, and the permission prompt shows);
    not yet tested on a physical iPhone, which needs pairing and a signing
    team.
50. **The same features on all devices; update the web if needed; restart
    the server.** Web already had every feature. Closed the one gap: a
    low-light frame-rate hint (10–30 fps) like Android and iOS. Restarted
    the dev server and verified motion clips end to end in headless Chrome:
    the live meter read ~10% for the fake camera, and at a 1% threshold a
    "Motion detected" clip appeared, playable.
51. **Add a readiness indicator beside the Clip button; after a clip
    triggers, pop a message and show the countdown / ready state.** Added a
    readiness pill (buffering with countdown / ready / saving countdown),
    computed by the rig, and a brief snackbar for every clip start, manual
    or motion. The snackbar was persisting (Flutter's default with an
    action), so it's now set to 4 s. Verified on the S40: 14 → 10 → 6 → 3 →
    0 s → Ready. Also saw a real motion clip trigger on the phone.
52. **No "saving" in the label, only the countdown; make it the last button
    on the right.** The saving state shows only "12 s" with the red dot, and
    the row is Flip, Clip, then readiness. The new 320 dp phone test caught
    "Buffering 15 s" overflowing the row by 128 px, so buffering also shows
    only the countdown (with its progress ring). The tooltip and
    screen-reader label keep the full wording.
53. **What are the 67 tests; are they UI tests?** Explained: 41 Flutter
    widget tests (the real UI rendered headless, with fake cameras and
    storage) and 26 unit tests; native camera code is verified by hand on
    devices. Offered `integration_test` for on-device end-to-end tests.
54. **The counter should start when motion grabs a clip, and motion should
    retrigger only once it's down to zero from the countdown time (5
    minutes by default).** After a motion clip, the readiness pill counts
    down the cooldown ("4:59"; red while saving, then amber). The trigger
    and the countdown share `motionCooldownEnds`, so motion fires again
    exactly at zero.
55. **Wrap the entire configuration in a configuration object.** Replaced the
    mutable `ClipSettings` with an immutable `PresenceConfig` (clip, camera
    and motion groups, each owning its defaults, limits and clamping), held
    by a `ConfigController`. It's persisted as one versioned JSON record,
    with migration from the old flat record. While porting, a test caught
    settings controls writing back stale values, which undid a previous
    change made before a rebuild. They now apply changes to the current
    config.
56. **Merge it all.** Merged PRs #1–#19 into `main` in order, as merge
    commits (retargeting each to `main` first). `main` matches the top
    branch, and 78/78 tests pass on it.
57. **The countdown doesn't match the cooldown timer; when an auto clip is
    grabbed, trigger the cooldown and show its exact countdown on the camera
    screen.** The phone was running a build from before the countdown
    (installed 18:39; the countdown landed at 18:54), so it showed only the
    15 s save. Installed the current build. Also found the cooldown was
    reset by restarts; it's now restored from the last stored motion clip.
58. **On a web page reload it starts with a 15 s timer; start Ready (unless
    already counting down) and start the countdown only on clipping.**
    Removed the buffering state: the pill starts at Ready, and counts down
    only after a clip, or the restored motion cooldown after a reload.
    Verified in Chrome (Ready, then 4:48 → 4:28 → 4:22 across a reload,
    matching the 19:11:33 event) and on the S40 (Ready on launch).
59. **Merge it (PR #20).** Merged into `main`; 78/78 tests pass.
60. **For every new feature or bug, start a new branch/PR, and note the rule
    in memory.** Sharpened the CLAUDE.md rule and the assistant's memory:
    each feature or bug fix gets a new branch from an up-to-date `main` and
    its own PR (stacking only when truly dependent), and merges happen only
    on the user's say-so.
61. **Enable sign in with Google.** Chosen: plain `google_sign_in` (no
    Firebase), app ID `com.nu01.presence`, with the assistant walking the
    user through the credentials. Renamed the app ID on Android and iOS, and
    added an `AuthService` with a Google implementation (GIS button on web,
    Credential Manager on Android, the SDK on iOS), an account button and
    sheet, silent session restore, and sign-in/out events.
62. **First install the Google Cloud CLI and help me authenticate.**
    Installed `gcloud-cli` (586.0.0) via Homebrew and ran the browser login
    (the project owner's account). Using the existing Presence project.
    Gave console steps for the consent screen and the web, Android (debug
    SHA-1) and iOS OAuth clients.
63. **Can't you do all that? Don't add Firebase to the project; just create
    the OAuth IDs.** Checked the CLI routes: Google Sign-In OAuth clients
    can't be created from `gcloud` without Firebase (`gcloud iam
    oauth-clients` is Workforce Identity, the IAP brand API is deprecated),
    so they're made in the Cloud console. The consent screen already exists.
    Firebase was not added.
64. **When the app loads, check if the user is signed in: if so, show the
    tabs as usual, with the user icon and an identity tooltip; if not, show
    only the Google sign-in prompt. Use the latest Google sign-in best
    practices (FedCM etc.).** Added an auth gate: a quiet session check with
    a splash, a full-screen sign-in prompt (GIS button with FedCM on web,
    Credential Manager on Android), the camera only while signed in, and the
    tooltip "Signed in as <name> · <email>". Sign-out closes the account
    sheet.
65. **Why don't you go ahead and create the Android and iOS keys?**
    (2026-09-25) Not possible from the CLI without Firebase: Google has no
    public API or `gcloud` command for Android or iOS OAuth clients (the
    IAP API makes only IAP web clients). Opened the console's Create OAuth
    client page for the Presence project, with the values to enter.
66. **Go ahead and do the clicks.** (2026-09-25) Not possible from this
    session: it has no tool that controls the user's signed-in browser, and a
    browser it starts itself isn't signed in to Google (and Google blocks
    sign-in from automated browsers). The OAuth clients stay a manual
    console step.
67. **Here is the web OAuth client ID, and the secret. Don't store them in
    source: store them in .env and load them on server start.**
    (2026-09-25) Added a gitignored `.env` (with a committed
    `.env.example`). `scripts/flutter-web.sh` and a new
    `scripts/flutter-run.sh` pass the client IDs to Flutter via an
    allowlist in `scripts/dart-defines.sh`. The client secret stays in
    `.env` only: the app doesn't need it, and passing it to Flutter would
    publish it in the web bundle.
68. **Here is the Android OAuth client ID; add it to .env under its own
    name.** (2026-09-25) Added `GOOGLE_ANDROID_CLIENT_ID` to `.env` and
    `.env.example`. It's for reference only and isn't passed to the app:
    Google matches Android's client by package name and signing-key SHA-1.
    Tested sign-in on the S40.
69. **Don't create a separate login screen: let the camera show and only
    hide the navigation. When the user is signed in, show all buttons.**
    (2026-09-25) Removed the sign-in screen and the gate. The camera opens
    and records at launch whether or not anyone is signed in. Signed out,
    the app bar has only the title and Sign in with Google (Google's button
    on web), the tabs are hidden, swiping is off, and sign-in errors pop a
    message. Signed in, the tabs and the account button (identity tooltip)
    show. Verified on the S40 (320 dp): the signed-out app bar fits, and
    the button opens Google's sign-in sheet.
70. **Pressing Clip starts a 15 s countdown. That's not right: only
    automatic triggers (detections) should start the countdown.**
    (2026-09-25) Removed the readiness pill's "saving" state. A Clip press
    now leaves the pill as it is (Ready, or the running motion cooldown);
    only motion clips start a countdown. The snackbar still says the clip
    is saving.
71. **Merge it all.** (2026-09-25) Merged #21 (branch rule), #23 (only
    motion clips count down) and #22 (sign in with Google) into `main`,
    resolving request-log conflicts. 80/80 tests pass on the merged code.
    iOS sign-in still needs its client ID in `.env`.

## 2026-09-26

72. **Split the spec into separate specs per feature, one file per
    feature.** Split `specs/README.md` into feature files (navigation,
    theme, camera, events, clips, motion clips, sign-in, configuration,
    settings, storage, app icon, platforms, Android, iOS, development
    environment). The README now holds the product summary, an index of the
    feature files and the workflow. The old "Known limitations" list moved
    into the feature each item belongs to. The spec rule in
    [CLAUDE.md](../CLAUDE.md) now says to revise the affected feature files.
73. **Fix the devbox GraalVM package with a multi-platform one.**
    (2026-09-26) Replaced `graalvmPackages.graalvm-ce-musl` (Linux-only,
    which made `devbox install` fail on macOS) with
    `graalvmPackages.graalvm-ce` 25.2.4 (JDK 25.0.4, with `native-image`),
    locked for aarch64-darwin, aarch64-linux and x86_64-linux. Verified
    `devbox install` and the toolchain on an Apple Silicon Mac, and that
    the dev container image builds.
74. **Remove the Postgres stuff from the services and the health check.**
    (2026-09-26) Removed the `1-postgresql` process, the root
    `compose.yaml` (which only defined the `devbox-db` Postgres container)
    and the health monitor's `🐘 database` check. Updated the README,
    AGENTS.md and the spec. The `postgresql` devbox package is kept.
75. **Create a Makefile that delegates to a make script and builds the app
    binaries (web, android, ios and linux).** Added a `Makefile` whose
    targets (`web`, `android`, `ios`, `linux`, `all`, `clean`) call
    `scripts/make.sh`, which runs `flutter build` with the `.env` settings.
    `MODE` picks the build mode, and iOS is unsigned unless `IOS_CODESIGN=1`.
    `make` builds every platform the host can build; on the Mac it built
    web, the Android APK and the iOS app, and skipped Linux.
76. **Run make and fix any errors; make sure the binaries are correctly
    built.** (2026-09-26) `make` built web, Android and iOS with no errors,
    so the scripts needed no fixes. Checked the outputs: the web bundle has
    the web client ID and no secret; the APK is `com.nu01.presence` for
    arm64, armv7 and x86_64, signed with the debug key (no release key yet);
    `Runner.app` is an arm64 device build. Its missing client ID is because
    `GOOGLE_IOS_CLIENT_ID` is empty in `.env`. `make linux` also built in a
    Linux arm64 container with Flutter 3.47.5.
77. **What should I use as bundle ID, App Store ID and Team ID for the
    Google iOS client? Here is the iOS client ID.** (2026-09-26) Bundle ID
    `com.nu01.presence`; App Store ID and Team ID left blank, since neither
    exists yet. Put the client ID in `.env` (`GOOGLE_IOS_CLIENT_ID`) and
    registered its reversed ID as a URL scheme in the iOS `Info.plist`.
    Verified on the iPhone 18 Pro simulator: the ID is compiled into the
    build, and iOS offers to open the reversed-ID URL in Presence. Also
    dropped the spec's stale note that the bundle ID is still a placeholder.
78. **Create a new SAM module called presence_api_events, in Java, on the
    latest runtime.** (2026-09-25) Added
    [presence_api_events/](../presence_api_events): a SAM template with one
    `java25` (arm64) Lambda, `EventsFunction`, serving `GET /events` (an
    empty list for now), a Maven project with a unit test, a sample event,
    `samconfig.toml` and a README. `.aws-sam/` is git-ignored.
79. **In a separate folder, create a presence_infra_tenant CDK project,
    also in Java, on the latest version.** (2026-09-25) Added
    [presence_infra_tenant/](../presence_infra_tenant): a CDK v2 Java app
    (JDK 25, `aws-cdk-lib` 2.270.0) with an empty
    `PresenceInfraTenantStack`, a synth test, the recommended feature flags
    in `cdk.json`, and a README. `cdk.out/` is git-ignored.
80. **Change process-compose to start both the app and the SAM API
    modules.** (2026-09-25) Added a `3-sam-api` process
    ([scripts/sam-api.sh](../scripts/sam-api.sh): `sam build` +
    `sam local start-api` on port 3000, with a readiness probe on
    `/events`, stopped with SIGINT). Also added an API check to the health
    monitor and forwarded port 3000 in the dev container. Verified
    standalone: `/events` returns 200 in the `java25` container, and SIGINT
    stops SAM and its containers. `devbox add maven aws-sam-cli` fails on
    macOS (Linux-only GraalVM), so they aren't in devbox yet.
81. **Can Floci emulate CloudFront, dispatching requests to the static app
    and the API as CloudFront would?** (2026-09-25) Yes: since 1.7.0 it
    serves distributions from S3 and custom origins, with path-based cache
    behaviors. No code change.
82. **Create a presence_floci dir for any config needed, set it up, and add
    it to process-compose.** (2026-09-25) Added
    [presence_floci/](../presence_floci): a compose file for Floci 2.1.0
    and a ready hook that creates a CloudFront distribution
    (`presence.localhost`) routing `/events*` to the SAM API and the rest to
    the Flutter web server. Added `4-floci` to process-compose, a `☁️ cdn`
    health check, and a port 4566 forward in the dev container. Verified
    under process-compose on macOS.
83. **(Fix found while moving the app to /app/.)** (2026-09-25) Through
    Floci, the real Flutter web server returned 502, because Dart bound
    `localhost` to `[::1]` only. It now binds `127.0.0.1`.
84. **Serve presence_app at /app/ instead of the root.** (2026-09-25) The
    Flutter web server now runs with `--base-href /app/` and serves only
    under `/app/`, because CloudFront forwards paths as is and can't strip
    a prefix. The Floci distribution has an explicit `/app*` behavior for
    the app. The web readiness probe and the web and CDN health checks use
    `/app/`, and the READMEs and spec point at `/app/`. `/` isn't
    redirected, since Floci doesn't run CloudFront Functions.
85. **Run the Flutter app in Flutter dev mode on /app, the events API on
    sam local at /api/events, and use Floci only to route between them as
    CloudFront would.** (2026-09-26)
    - The SAM route moved to `/api/events`. The distribution routes `/app*`
      to the Flutter dev server and `/api/*` to SAM, and `/events` is gone.
    - Found while testing: the app never started through Floci. The
      Flutter dev server's debug channel (a WebSocket, or SSE) can't pass
      through Floci, and the dev server built its URL from the Host
      header it saw (`host.docker.internal`), which the browser can't
      resolve.
    - The fix: both origins are named `dev.presence.localhost`, mapped to
      the Docker host inside the container and to loopback in the browser,
      so the debug WebSocket goes straight to the dev server.
    - Floci is pinned to `nightly-09242026-compat`, because 2.1.0 forwards
      no viewer headers.
    - Verified: the app renders through
      http://presence.localhost:4566/app/, hot-reload WebSocket 101, and
      `/api/events` 200.
86. **Merge all open PRs, sync git, and commit the `.gitignore` change.**
    (2026-09-26) All open PRs (#24–#33) were merged and local `main` was
    synced. `.gitignore` now also ignores `*.local*` files (machine-local
    overrides), next to the new SAM and CDK entries.
87. **Create a GitHub action to build a release with the binaries, on
    manual dispatch and on pushes of tags named `*QA` or `*RC*`.**
    (2026-09-26) Added `.github/workflows/release.yml`: `make` builds web,
    Android and Linux on Ubuntu and iOS on macOS (Flutter 3.47.5), and a
    release job attaches the four packages to a GitHub (pre)release. PRs
    that change the build run the builds without releasing. Set the
    repository variables `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID`
    for the builds. The PR's run built all four; the artifacts had the
    client IDs compiled in, no secret, and the expected package and
    architectures. Added [release.md](release.md).
88. **On process-compose, 3-sam-api says sam is not on PATH; add it to
    devbox.** (2026-09-26) Added `aws-sam-cli` (1.165.0) and `maven`
    (3.9.16, which runs on devbox's GraalVM JDK 25) to devbox, locked for
    aarch64-darwin, aarch64-linux and x86_64-linux. Verified
    `devbox services up` on a Mac with no host `sam` or `mvn`: `3-sam-api`
    built and served, and the health line showed `🌐 web ✅ ⚡ api ✅
    ☁️ cdn ✅`.
89. **Add all requirements to devbox, and make sure `devbox services up`
    starts OK and the health check passes after a couple of seconds.**
    (2026-09-26)
    - Added the AWS CDK CLI (2.1138.0), the AWS CLI (2.35.11), GNU Make
      and curl to devbox. Docker stays a host requirement (daemon and
      `compose` plugin).
    - The health monitor now waits for every service's readiness probe,
      and the probes start after 1–2 s and poll every 2 s (was a 10–15 s
      initial delay).
    - Measured: the first health line came 9 s after `devbox services up`
      (10 s with build caches cleared), all green.
90. **Merge the PR, trigger the action, verify build and release
    artifacts.** (2026-09-26) Merged #35 and pushed the tag `1.0.0-RC1` on
    `main`, which ran the workflow: all four builds and the release job
    passed, publishing the prerelease with the web zip, APK, unsigned iOS
    app and Linux x64 bundle. Downloaded the release assets and checked
    each (client IDs compiled in, no secret, package `com.nu01.presence`,
    valid APK signature, arm64 iOS with its URL scheme, x86-64 Linux).
91. **Make the release full named (`presence-X.Y.Z-KK`); push another RC
    to check that it triggers correctly.** (2026-09-26) Release titles are
    now `presence-<tag>` (also applied when a run updates an existing
    release); tags stay `X.Y.Z-KK`. Pushed `1.0.0-RC2` on this change to
    check the trigger and the new name, and renamed the `1.0.0-RC1`
    release to `presence-1.0.0-RC1` to match.
92. **Store files for the version numbers, `version.X.txt` and
    `version.Y.txt`, and auto-generate Z with the current timestamp on the
    build; change the make script and the action as appropriate.**
    (2026-09-26) Added `version.X.txt` (`1`) and `version.Y.txt` (`0`) and
    `scripts/version.sh`, which makes `X.Y.Z` with Z the build time as
    `YYYYMMDDHHMM` (UTC) and the build number the same instant in Unix
    seconds. `make` passes them to Flutter; the Makefile shares one build
    time across a run's targets. The release workflow resolves one version
    for all jobs, keeping the Z of a tag that carries `X.Y.Z` and failing
    if its X.Y doesn't match the files. Verified the version in web's
    `version.json`, the APK's `versionName`/`versionCode` and the iOS
    bundle.
93. **Create a script that tags a release with the current version numbers
    and an RC tag, and one that releases with the current version and a GA
    tag.** (2026-09-26) Added `scripts/release-rc.sh` (tag `X.Y.Z-RC`) and
    `scripts/release-ga.sh` (tag `X.Y.Z-GA`, commit must be on `main`),
    both through `scripts/tag-release.sh`, which checks for uncommitted
    changes, an unpushed commit and an existing tag, and supports
    `DRY_RUN=1`. The workflow now also runs on `*GA` tags and publishes
    them as full (latest) releases.
94. **Create a presence_index dir for an index module that just
    redirects to /app/; serve it from a process-compose process (Python
    http is fine) and map it on the Floci distribution.** (2026-09-26)
    Added [presence_index/](../presence_index) (`site/index.html`: script
    redirect, `meta refresh` and link) and a `5-index` process
    (`python3 -m http.server` on 127.0.0.1:8081). It's the distribution's
    default origin, so http://presence.localhost:4566/ redirects to
    `/app/`. The health monitor gained `🏠 index` and waits for it, and
    the dev container forwards 8081. Verified in headless Chrome.
95. **Make the version X 0 and Y 1 in the files; trigger the release-ga
    script; merge it all.** (2026-09-26) Merged #40 (version files), #41
    (RC/GA scripts, retargeted to `main`) and #42 (`presence_index`,
    after resolving its request-log conflict). Set `version.X.txt` to `0`
    and `version.Y.txt` to `1`, merged that, and ran
    `scripts/release-ga.sh` on `main` for the first GA release, `0.1.Z-GA`.
96. **Can Floci use 8443 for SSL?** (2026-09-26) Yes:
    `FLOCI_TLS_AWS_HTTPS_PORT=8443` moves its extra HTTPS listener off
    the privileged 443. No code change.
97. **Generate the required certs, if necessary, with mkcert and serve
    local HTTPS; start the services to check, and make sure the local
    HTTPS checks pass.** (2026-09-26)
    - Added mkcert and OpenSSL to devbox, and
      [scripts/local-certs.sh](../scripts/local-certs.sh). It writes a
      certificate for `presence.localhost` and friends into the git-ignored
      `presence_floci/certs/`, only when needed, and runs before Floci
      starts.
    - Floci now loads it and serves HTTPS on 8443 (and 4566).
    - Added a `🔒 https` health check that validates against mkcert's CA,
      and a port 8443 forward in the dev container.
    - Verified under `devbox services up`: `🔒 https ✅`, the mkcert
      certificate served and verified, the app loaded over HTTPS with the
      hot-reload WebSocket connected.
    - `mkcert -install` (browser trust) needs the user's password, so it's
      a one-time manual step.
98. **What callback URI should I use as the authorized redirect URI (on
    web)?** (2026-09-26) None: the web button signs in with Google's popup,
    so only the JavaScript origins matter. No code change.
99. **Google says "Invalid Origin: must end with a public top-level
    domain"; use local.presence.nu01.com, resolving to 127.0.0.1, with the
    AWS CLI and the existing Route 53 zone.** (2026-09-26)
    - Created an A record `local.presence.nu01.com` → `127.0.0.1` (TTL 300)
      in the `nu01.com` zone with `aws route53 change-resource-record-sets`
      (`CREATE`, so nothing was overwritten).
    - Added the name as a second distribution alias and to the mkcert
      certificate (an existing certificate regenerates automatically, since
      it no longer covers every name). The `🔒 https` health check now
      tests it.
    - The web client's local origin is `https://local.presence.nu01.com:8443`.
100. **Clone prodbytes/setec-astronomy in a sibling directory, move all the
     private files (`.env`, `env.local`) there and commit, link them so
     everything keeps working, and give this tenant (`presence.nu01`) its
     own directory in the private repo.** (2026-09-26) Cloned the private
     repo to `../setec-astronomy` and moved `.env` and `env.local/` into
     its `presence.nu01/`, with READMEs, committed and pushed there. This
     clone now has relative symlinks to them; added
     `scripts/link-private.sh` to recreate them. Verified the run scripts
     and `make web` read the client IDs through the link. The mkcert
     certificates stay local: they're generated per machine.
101. **Create another GitHub action that puts it all in prod on a `*GA`
    tag push, with CloudFormation templates for every module (SAM where it
    already exists), so that a pushed `*GA` version goes to
    https://presence.nu01.com; test and fix until right.** (2026-09-26)
    - Added [presence_infra_web/](../presence_infra_web): `site.yaml`
      (certificate, S3 with OAC, CloudFront for `/`, `/app*` and `/api/*`,
      Route 53) and `github-deploy.yaml` (the OIDC provider and a deploy
      role trusting only `*GA` tags).
    - Added [scripts/deploy.sh](../scripts/deploy.sh) (build, SAM deploy,
      site deploy, upload, invalidate, smoke test), a `WEB_BASE_HREF`
      option in `make.sh`, an `ApiDomain` output in the SAM template, and
      `.github/workflows/deploy.yml`.
    - Deployed by hand and verified: the live site serves the app, index
      and API.
    - Creating the IAM deploy role was declined in this session, so the
      GitHub path waits for an administrator to deploy
      `github-deploy.yaml`.
102. **Update the Y version, run the GA script and make sure prod is
    updated.** (2026-09-26) `version.Y.txt` goes from 1 to 2, so builds are
    0.2.Z. Tagged with `scripts/release-ga.sh`. The deploy role doesn't
    exist yet (it needs an administrator), so the tag was also deployed to
    https://presence.nu01.com with `scripts/deploy.sh`.
103. **Create a presence_infra folder for the components prod needs, with
    a bucket for users' videos, so a clip is uploaded to S3 automatically.
    Signed out, show no buttons at all. Signed in, use Cognito identity pools
    to exchange the web identity for a temporary role and sync videos and
    events to S3 directly.** (2026-09-26)
    - Moved `presence_infra_web` to [presence_infra/](../presence_infra), and
      added `user-data.yaml` (the bucket) and `identity.yaml` (the Google
      identity pool and a per-user-prefix role), both deployed.
    - The app: `lib/cloud/` (a SigV4 signer, a Cognito client, S3 uploads,
      and `CloudSync`), `AuthService.idToken`, and a `synced` store (DB v2).
      Signed out, the camera shows no buttons, and the account sheet shows
      the sync status.
    - `deploy.sh` deploys both stacks and builds the app with their IDs.
    - 92 tests pass, and uploads, CORS and pool checks were verified
      against AWS.
104. **Merge it all, and make sure all private info goes to the private
    repo.** (2026-09-26) Merged #49. This repo is public, so it no longer
    names:
    - the AWS account, hosted zone, bucket, identity pool or role;
    - the OAuth client IDs, the Google Cloud project or the owner's email;
    - the Android signing SHA-1.

    They're listed in the private `setec-astronomy/presence.nu01/README.md`,
    and the settings are in its `.env`. Changes here:
    - the templates take `HostedZoneId` without a default (`deploy.sh` reads
      `HOSTED_ZONE_ID` from `.env`, CI from the repository variable);
    - iOS reads its sign-in URL scheme from a git-ignored
      `Private.xcconfig` that `dart-defines.sh` writes from `.env`;
    - tests use `ana@example.com`.

    Earlier commits and PR descriptions still contain these values.
105. **Create the Cognito identity pool that lets identified users write
    to S3. Sync with S3 every minute or when a shot is taken, whichever comes
    first. Fetch the bucket on initialization after login. Make sure all the
    AWS pieces are in place: a shot should land on S3.** (2026-09-26)
    - The pool and bucket from the previous request were already live.
    - `CloudSync` now runs a pass every minute as well as when a shot is
      saved, and on sign-in first fetches the user's folder
      (`ListObjectsV2`, then `GET`), importing missing clips (with their
      recordings) and events into the local store and the timeline.
    - `S3Bucket` gained `get` and `list`, and `MediaStore` `saveBytes`.
    - Checked against AWS: every stack is complete (except the GitHub deploy
      role), CORS allows `GET`, and put, list and get round-tripped a
      recording.
    - 96 tests pass.
106. **In the infra templates, add a Cognito identity pool whose
    authenticated users assume a role that can read and write the user-data
    bucket, only under their own prefix. Write events to the bucket under the
    user's subject prefix, partitioned by day of year.** (2026-09-27)
    - The pool and role already existed in `presence_infra/identity.yaml`
      (deployed in #49): only authenticated identities of the pool may
      assume the role (`aud` and `amr` conditions), and it may only read,
      write and list under `${cognito-identity.amazonaws.com:sub}/`. No
      template change was needed.
    - Events now go to
      `<identityId>/events/year=YYYY/day=DDD/<eventId>.json` (the UTC day of
      the year of the event's time). The fetch still reads the old flat
      keys.
    - `user-data.yaml` describes the layout. 98 tests pass.
107. **Create an action that deploys every pushed `*RC*` tag (or a manual
    run) to rc.presence.nu01.com.** (2026-09-27)
    - Added `.github/workflows/deploy-rc.yml` and a `STAGE=rc` mode in
      `scripts/deploy.sh`. The RC gets its own `presence-rc-*` stacks
      (bucket, identity pool, API, site with its own certificate and DNS).
    - The templates are now per-stage (bucket exports by stack name, and the
      identity pool imports by `UserDataStackName`), with no change to prod,
      which a change set confirmed.
    - `github-deploy.yaml` gains a `presence-github-deploy-rc` role, trusting
      `*RC*` tags and manual runs from `main`, limited to `presence-rc-*`
      resources and the `rc.presence.nu01.com` records.
108. **Use a CloudFront distribution in front of the app.** (2026-09-27)
    Already the case: prod and RC each serve through their own
    distribution (`presence_infra/site.yaml`), with `/` the index, `/app*`
    the Flutter build from a private S3 bucket (OAC), and `/api/*` API
    Gateway. No change.
109. **Merge everything, tag an RC, check that the workflow runs through
    and the service is up at that address.** (2026-09-27)
    - Merged #52 and #53, and tagged `0.2.202609270714-RC`.
    - The Deploy RC workflow ran every step up to AWS login, which failed:
      the GitHub deploy roles (`presence-github-deploy` stack) aren't
      deployed yet, since creating IAM roles needs an administrator.
    - The same tag was then deployed with `STAGE=rc scripts/deploy.sh`.
      https://rc.presence.nu01.com serves `0.2.202609270714`: `/` and
      `/app/` return 200, `/app` redirects, `/api/events` returns 200, and
      headless Chrome renders the app. Google's button returns 403 until
      `https://rc.presence.nu01.com` is an authorized origin.
110. **Create the tag, monitor the workflow, check the deployment.**
    (2026-09-27)
    - The `presence-github-deploy` stack had been deployed by the owner.
      Tagged `0.2.202609270725-RC`.
    - First failure: `AWS_DEPLOY_RC_ROLE_ARN` was malformed. zsh had read
      `$ACCT:r` as a modifier when it was set; it's now set from the
      stack's `RcDeployRoleArn` output.
    - Second failure: "Not authorized to perform AssumeRoleWithWebIdentity".
      The repository uses immutable OIDC subject claims
      (`repo:prodbytes@<id>/presence@<id>:…`), which the roles' trust didn't
      match. Both roles now trust both subject forms; the stack was updated.
    - Third run: success. The workflow deployed the RC and its smoke test
      passed. Checked independently: version, routes, and the app in
      headless Chrome.
111. **Remove the SAM API module and all references to it.** (2026-09-27)
    - Deleted `presence_api_events/`, `scripts/sam-api.sh`,
      `specs/events-api.md`, the `3-sam-api` process and the `⚡ api` health
      check.
    - Removed the `/api/*` route from `site.yaml` (prod and RC) and from
      the Floci distribution, and the SAM steps and the `/api/events` check
      from `deploy.sh`.
    - Removed the SAM, Lambda and API Gateway grants from both GitHub deploy
      roles, the SAM and Java setup from the workflows, `aws-sam-cli` from
      devbox (Maven stays, for the CDK module), port 3000 from the dev
      container, and `.aws-sam/` from `.gitignore`.
    - The deployed `presence-api-events` and `presence-rc-api-events` stacks
      are deleted after the sites stop pointing at them.
112. **If the SAM events module is no longer used or referenced, delete
    it.** (2026-09-27)
    - Nothing used it any more, so #56 was merged, removing the module and
      every reference.
    - In AWS: both site stacks were updated, and their distributions now
      have only the S3 origin and `/app*`. Then `presence-api-events`,
      `presence-rc-api-events` and SAM's `aws-sam-cli-managed-default`
      artifact stack (emptied first) were deleted.
    - Prod and RC still serve `/` and `/app/`, and `/api/events` now returns
      404.
    - The leftover local `presence_api_events/` (untracked build output
      only) was removed.
113. **Create a new SAM module, auth_api, mapped to /api/auth, in Java,
    and add it to the build and deployment. The function takes the user's
    information and returns their roles: none for everyone, except the
    @nu01.com domain, or users present in a DynamoDB table that declares
    roles by email.** (2026-09-27)
    - Added `auth_api/` (now [presence_api_auth/](../presence_api_auth)): a Java 25 Lambda behind an HTTP API
      with a Google JWT authorizer, and a `UserRolesTable`.
    - Roles: `admin` for verified `@nu01.com`, plus the roles the table
      declares for the email.
    - `deploy.sh` deploys it (`presence-auth-api` / `presence-rc-auth-api`)
      before the site, and `site.yaml` routes `/api/*` to it again. The smoke
      test expects 401 without a token.
    - Both deploy roles gained Lambda, API Gateway v2, DynamoDB and SAM
      permissions, the workflows set up Java 25 and SAM, and `aws-sam-cli`
      is back in devbox.
    - 7 JUnit tests pass.
114. **Rename the module to presence_api_auth.** (2026-09-27) Renamed
    `auth_api/` to [presence_api_auth/](../presence_api_auth), with every
    reference (templates, `deploy.sh`, workflows, deploy roles, docs). The
    AWS stacks keep their names (`presence-auth-api`,
    `presence-rc-auth-api`).
115. **When the user is signed in, show events and features only if they
    have a role; otherwise show only their account and a sign-up icon.**
    (2026-09-27)
    - Added `RolesService` (`GET /api/auth` with the ID token; access means
      at least one role; deny by default) and `ApiConfig.baseUrl`.
    - Without a role, the app bar has only a sign-up icon ("Request access",
      "Check again") and the account button: no tabs, no camera buttons,
      and cloud sync stays off.
    - Locally, Floci routes `/api/*` to the deployed auth API
      (`AUTH_API_HOST` in the private `.env`); checked through Floci, no
      token and a forged token get 401.
    - 104 tests pass.
116. **Remove `presence_infra_tenant` if it is unused.** (2026-09-27)
    - Nothing referenced it, and it had no resources. Neither its stack nor
      the CDK bootstrap stack was ever deployed.
    - Deleted `presence_infra_tenant/` and `specs/tenant-infra.md`, and
      removed the AWS CDK CLI from devbox (only the module used it), the
      CDK entries from `.gitignore`, and the CDK row from the README's tool
      table. Maven and the SAM CLI stay, for the auth API.
117. **Where is the auth API I asked for? On sign-in, the auth API should
    say whether the user may use the system or should sign up; by default
    only the `@nu01.com` allowlist domain is accepted. Merge everything
    into main.** (2026-09-27)
    - The auth API (#113–#115) was built but still open in #60 and #61.
      #61 was merged into #60's branch, and #60 into `main`.
    - Then every open PR was merged into `main`, conflicts fixed and tests
      run on each: #63 (with Maven and the SAM CLI kept for the auth API),
      #62, #58 and #57, which became #118–#122. Their request-log entries
      were renumbered after `main`'s, and `cloud_sync_test.dart` keeps both
      the frame-upload and the no-role tests. No open PRs or unmerged
      branches remain; 121 app tests pass on `main`.
118. **Bug: reloading the app forgets the sign-in. Keep an authenticated
    user signed in across reloads.** (2026-09-27)
    - Cause: on web, Google Identity Services keeps no session, and the
      silent FedCM check at launch often finds nothing.
    - The app now remembers the user and ID token in `localStorage`,
      restores them at launch while the token is valid, still refreshes
      silently, and forgets them on sign-out.
    - Verified in headless Chrome: a remembered session survives a reload
      (the tabs show) and stays stored.
    - Unit tests cover encoding, expiry, malformed data, restore and
      sign-out. 103 tests pass.
119. **When the user opens a video event, let them annotate below the
    player a name for the person or pet in the video, stored with the
    event. There can be several people or pets: let users add as many names
    as needed, each at the position they click on the video.** (2026-09-27)
    - Added `ClipAnnotations` (`lib/annotations.dart`): the clip event's
      list of `{id, name, x, y}`, saved in its record and re-saved (and
      synced) on every change.
    - The player dialog gained a People and pets list: add a name by tapping
      its spot on the video, rename, remove, with markers drawn over the
      video (`pointer_interceptor` makes the tap reach Flutter over the
      web's `<video>`).
    - Fixed along the way: the name prompt's controller was disposed while
      its dialog was still closing.
    - 102 tests pass.
120. **Tagging people and pets doesn't work: let users click on a frame and
    add a name, then save the clicked frame, the position clicked and the
    name with the event.** (2026-09-27)
    - Clicks over the web's `<video>` were unreliable. Tagging now works on a
      still frame instead: **Tag this frame** pauses the player and grabs
      the frame (a canvas on the web, `MediaMetadataRetriever` on Android,
      `AVAssetImageGenerator` on iOS, via a new `frameAt` channel method).
      Users click people and pets on that image and name them.
    - Each tag stores its frame's ID and time, its position on the frame
      and its name. The frame JPEGs are stored with the event and synced as
      `clips/<clipId>/frames/<frameId>.jpg`. `pointer_interceptor` was
      dropped.
    - Checked in headless Chrome: a clip taken, a frame tagged, and the tag
      still there after a reload. The Android and iOS debug builds compile.
      104 tests pass.
121. **Tag the person on top of the video instead of below it: ideally just
    by clicking on the video, or with the frame placed over the player.**
    (2026-09-27)
    - A click on the playing video (a long press on phones) now grabs that
      frame, shows it in the player's place and asks the name for the spot
      clicked. More clicks tag more people; Done brings the video back.
      "Tag this frame" does the same without a first click.
    - On the web, a `click` listener on the `<video>` maps the point onto
      the video frame, skipping the controls bar and the letterbox bars.
    - Checked in headless Chrome: a click on the video tagged "Bob" at the
      spot clicked, over the player. 109 tests pass.
122. **Set up the user-data bucket with Intelligent-Tiering.**
    (2026-09-27)
    - `user-data.yaml` gains a lifecycle rule that moves current and old
      versions to `INTELLIGENT_TIERING` on day 0, and the app's `S3Bucket`
      uploads with `x-amz-storage-class: INTELLIGENT_TIERING` (a unit test
      checks it's sent and signed).
    - The opt-in Archive and Deep Archive tiers stay off, since they'd need
      a restore before reads.
    - Applied to both `presence-user-data` and `presence-rc-user-data`; each
      kept its CORS origins.
    - A live upload landed as `INTELLIGENT_TIERING` and was cleaned up.
123. **Fix authentication and authorization: after sign-in, check the auth
    API for a user role. Without it, give no service: just a sign-up button
    that lets the user request membership by sending a message. With it,
    the usual buttons. Only the listed domains have the role for now,
    `nu01.com` alone. Then: make the roles `presence_user` and
    `presence_admin`, give allowed-domain users both, and give admins an
    Admin icon and screen to grant the role to those who asked.**
    (2026-09-27)
    - The auth API's `PrivilegedDomain` became `AllowedDomains` (a list,
      `nu01.com`), and its `DomainRoles` became
      `presence_user,presence_admin` (was `admin`).
    - New `POST /api/auth/membership` (`MembershipHandler`): stores a
      request per email in the new `MembershipTable` (one an hour, else
      409) and publishes it to the new `MembershipTopic` (SNS). The route
      is throttled.
    - New admin routes (`AdminHandler`, users with both roles): list,
      grant (merges `presence_user` into `UserRolesTable`) and dismiss
      (keeps the row, so the cooldown holds).
    - A code review then fixed: grants on list-typed roles, the cooldown's
      time comparison (now epoch ms), SNS failures locking users out,
      dismissals resetting the cooldown, the 409/429 messages, and the
      server's admin rule matching the app's.
    - The app now needs `presence_user` (any role used to do). The sign-up
      sheet sends a message. Admins get an Admin icon that opens the
      "Membership requests" screen.
    - Added [Membership](membership.md). 18 JUnit and 124 Flutter tests
      pass.
124. **Make sure @nu01.com users get in with both roles and every feature;
    other domains must request access and be allowed; the admin panel,
    for admins only, authorizes requests.** (2026-09-27)
    - Confirms #123's rules. Added a JUnit test of the whole flow:
      `boss@nu01.com` gets both roles; `ana@example.com` gets none, asks,
      can't approve herself, is granted by the admin, and ends up
      `presence_user` only (no admin routes). 19 JUnit tests pass.
125. **No need to deploy to RC: make local work with Floci, and test with
    that. Also, the local auth logic is still wrong: review it, so that at
    start the app shows the right navigation for non-users, users and
    admins.** (2026-09-27)
    - Cause: local `/api/*` went to RC's older auth API, which gives
      `@nu01.com` the role `admin` (not `presence_user`), so the app
      offered sign-up.
    - Floci now deploys the auth API into itself at every start
      (`scripts/build-auth-api.sh`, `05-auth-api.sh`): the template's
      Lambdas, tables and topic, plus an HTTP API with the fixed ID
      `presence` and the Google JWT authorizer. CloudFront routes `/api/*`
      to it. `AUTH_API_HOST` is gone.
    - The app's roles check also retries when a check that failed gets a
      new ID token from a silent sign-in.
    - Checked: `/api/auth` answers 401 through the CDN without a token or
      with a forged one; the whole membership flow ran against the Lambdas
      in Floci. 19 JUnit and 126 Flutter tests pass.
126. **Replace "Could not open the camera / TypeError: null: type 'Null' is
    not a subtype of type 'JSObject'" with a human message; if possible,
    check the camera can be opened before trying; fix the null error if
    it's something else.** (2026-09-27)
    - Cause: on a page that isn't secure (plain HTTP on a name other than
      localhost), browsers leave `navigator.mediaDevices` undefined, and
      reading it threw the TypeError.
    - The web backend now checks for a secure page and `mediaDevices`, and
      for an already-denied camera permission, before asking. It turns
      browser errors into sentences (`CameraUnavailable`). The view shows
      only those; anything unexpected reads "Something went wrong while
      starting the camera." and is logged.
    - Checked in headless Chrome: `http://local.presence.nu01.com` shows
      "The camera only works on a secure page. Open Presence over HTTPS.",
      and `http://localhost` opens the camera path as before. 123 tests
      pass.
127. **Sync git, increment the Y version, push an RC tag and a GA tag, and
    verify the workflows and deployments.** (2026-09-27)
    - `version.Y.txt` 2 → 3, so releases are `0.3.<time>-RC` / `-GA`.
128. **Merge it all and pull main.** (2026-09-27)
    - Merged #65 (roles, membership, Admin screen), #66 (the local auth API
      in Floci, retargeted to `main`), #67 (camera errors) and #68 (version
      0.3), resolving request-log conflicts.
129. **On the Settings screen, at the bottom, add the version tag. Push the
    tags, monitor the workflows, test the deployment, and say when it's
    updated.** (2026-09-27)
    - Settings ends with "Presence <tag>" (`AppVersion.label`): the release
      tag in tagged builds, `X.Y.Z` in other builds, "development build" on
      the dev server. `scripts/make.sh` passes `PRESENCE_VERSION`, and
      `PRESENCE_TAG` when `TAG` matches the build's version.
    - Checked: a web build with a test tag had it compiled in. 128 tests
      pass.
    - Pushed `0.3.202609271127-RC` and `0.3.202609271127-GA`. Both Release
      workflows succeeded; both deploys failed creating the auth API's
      `MembershipTopic`, because the GitHub deploy roles had no SNS
      permissions. RC rolled back to its previous auth API; prod's first
      auth API stack ended in `ROLLBACK_COMPLETE`.
    - `github-deploy.yaml` now lets each role manage its own SNS topics
      (`presence-*` / `presence-rc-*`).
130. **Why SNS? Remove it, push the tags and update everything. Then review
    the code and sync git.** (2026-09-27)
    - SNS was only for emailing admins about new requests, which nobody
      had subscribed to. Removed the topic, its publish policy and output,
      the handler's notifier, and the SDK dependency. Admins see requests
      on the Admin screen.
    - Reverted the deploy roles' SNS permissions (#70), deleted the
      unapplied change set, and deleted the empty prod `presence-auth-api`
      stack left in `ROLLBACK_COMPLETE`, so the next deploy creates it.
    - Pushed `0.3.202609271216-RC` and `-GA`. RC deployed (Settings shows
      the tag), but its stack kept the old `DomainRoles=admin` value, so
      `@nu01.com` users would get only `admin`. `DOMAIN_ROLES` is now fixed
      in the template (both roles), with no parameter.
    - The GA deploy failed creating prod's first HTTP API stage: the deploy
      role lacked `apigateway:TagResource`. Both roles now have it (and
      `UntagResource`).
131. **Apply the deploy-role change, merge, push a GA tag, and show it in
    prod.** (2026-09-27)
    - Applied `add-apigateway-tagging` to `presence-github-deploy`. Pushed
      `0.3.202609271247-GA`, and the deploy succeeded. presence.nu01.com
      serves `0.3.202609271247` with the tag compiled in. `/api/auth`
      answers 401 without a token or with a forged one. Test identities:
      `@nu01.com` gets both roles, `@example.com` gets none.
132. **"I asked you to add the version tag on the Settings screen, do it."**
    (2026-09-27)
    - The label existed (#69), but the dev server, where it was being
      looked at, had no version and showed "development build". The dev
      scripts now pass `PRESENCE_VERSION=X.Y-dev` ("Presence 0.3-dev").
    - Found while checking it: a dev server started at 11:58 had survived
      every `devbox services stop`, because process-compose stopped the
      script but not Flutter's `dart` child. It kept serving that build on
      8080, so later restarts never updated the local app. `2-flutter-web`
      now has a shutdown command that kills the port's listener. Checked:
      after start and stop, 8080 is free.
133. **On that version tag, use only the build's X.Y.Z: no -dev.**
    (2026-09-27)
    - The label is now "Presence X.Y.Z" everywhere: no `-RC`/`-GA`
      (`PRESENCE_TAG` is gone) and no `-dev` (the dev scripts pass the full
      `$VERSION`). A build without a version shows no label.
134. **Tag an RC and a GA release, push them, verify the workflows and
    deploys, and wake me when done.** (2026-09-27)
    - Pushed `0.3.202609271306-RC` and `0.3.202609271307-GA`. All four
      workflows succeeded. Both sites serve their version, the label is the
      plain X.Y.Z (no `-RC`/`-GA`), and `/api/auth` answers 401 without a
      token.
135. **When the app loads, load all events from the same user on S3.**
    (2026-09-27)
    - Already the behaviour: at every app start with a signed-in member
      (restored sessions included), `CloudSync` lists the user's S3 folder
      and loads every event and clip the device lacks. The spec said "on
      sign-in"; `cloud-sync.md` now says when it runs, and that it needs
      `presence_user`.
    - Why it looked missing: sync waits for the roles check, and until
      today's deploys prod had no auth API (the check always failed), and
      the local dev server was a stale build.
136. **Sync git, make main and local the same, merge any branches and PRs,
    review the specs, and run every test and check.** (2026-09-27)
    - No open PRs and no unmerged branches; local `main` matches `origin`.
      Deleted the merged local branches.
    - Checks: `flutter analyze` (clean) and `flutter test` (128),
      `mvn test` (18), `sam validate --lint`, `validate-template` on the
      four `presence_infra` templates, `bash -n`/`sh -n` on every script,
      release dry runs, and the workflow and compose YAML all passed.
    - Specs: every file is indexed. Fixed a stale Android source link and
      the cloud-sync timing.
137. **On the user-data bucket, add a policy that deletes data older than 3
    months.** (2026-09-27)
    - `user-data.yaml`: a lifecycle rule expires every object 90 days after
      it was written. Old versions are still removed 30 days later (the
      undo window), so data is gone after about 120 days. Another rule
      removes the leftover delete markers.
    - It applies to `presence-user-data` and `presence-rc-user-data` on the
      next deploy of each (`scripts/deploy.sh` step 1).
138. **Estimate six months of S3 storage costs for one 30 s clip every 10
    minutes, with three viewed a day.** (2026-09-27)
    - About $11 per user over six months, and about $2.30 a month once the
      bucket holds ~120 days (~173 GB). Flagged: a new device downloaded
      everything.
139. **When restoring to a new device, load only one week of data.**
    (2026-09-27)
    - `CloudSync` fetches only events from the last 7 days
      (`restoreWindow`), skipping older day partitions without downloading
      them, and only the clips those events use. 129 tests pass.
140. **Merge all pending PRs.** (2026-09-28)
    - Merged #77 (3-month expiry) and #78 (one-week restore), resolving
      the request-log conflict.

## 2026-10-01

141. **Rewrite the README.** It still described the `blank-devbox`
    template. Now it covers: what Presence is (tracking what happens in a
    private place); a notice to check that local law allows recording
    there; the technology and main libraries; running locally with devbox;
    running on Codespaces; deploying to AWS (`*RC*` tags to
    https://rc.presence.nu01.com, `*GA` tags to production at
    https://presence.nu01.com); and contributing (welcome, deployed
    automatically). The request named `hu01.com`; the README uses the
    deployed `nu01.com` domains. The badges now point to `prodbytes/presence`.
    [dev-environment.md](dev-environment.md) describes what the README
    covers.
142. **Remove the README's private-settings paragraph.** (2026-10-01)
    - Dropped the note that maintainers keep `.env` and `env.local/` in the
      private `setec-astronomy` repo, with its clone and
      `link-private.sh` commands. The setup is unchanged and still
      described in [dev-environment.md](dev-environment.md).
143. **Add brief instructions for getting a Google account and OAuth
    clients, setting up the AWS CLI for the other variables, and what each
    variable is for.** (2026-10-01)
    - The README has a new **Settings** section: a table of every `.env`
      variable (purpose, source); Google OAuth steps (consent screen, web,
      iOS and Android clients); and AWS steps (account, `aws configure`,
      deploying `presence-user-data` and `presence-identity`, reading their
      outputs, finding the hosted zone ID). Step 2 of the local run links
      to it.
144. **Add a deploy-to-Floci section to the README.** (2026-10-01)
    - New **Deploy to Floci** section, before Deploy to AWS: what
      `devbox services up` deploys (the auth API stack and the CloudFront
      distribution), the steps, redeploying with
      `devbox services restart 4-floci`, and AWS CLI commands to inspect
      it. Checked locally: the stack reported `CREATE_COMPLETE` before
      and after a restart, the distribution listed both aliases, `/app/`
      answered 200 and `/api/auth` 401 over HTTPS.
145. **Make the guide cover creating the OAuth keys and getting AWS access
    before deploying or starting the dev environment.** (2026-10-01)
    - The README's setup is now **Before you start**, placed before
      running and deploying: 1. code and tools, 2. Google OAuth clients,
      3. AWS access and the cloud-sync stacks, 4. the variable table.
      "Run it locally" is just `mkcert -install` and
      `devbox services up`. Codespaces, Deploy to Floci and Deploy to AWS
      link back to it.
146. **Start the app by asking the auth API for the execution mode: DEV
    without OIDC settings (every role for the anonymous user, every feature
    but the account ones, a discreet "dev" label), RBAC with them
    (anonymous may only sign in, then roles as before).** Later in the same
    request: **use S3 and Cognito only when their variables are set, and show
    the API, AWS and OIDC health under the version in Settings.**
    (2026-10-01)
    - Auth API: `ExecutionMode` (DEV when `GOOGLE_WEB_CLIENT_ID` is empty),
      role `presence_anonymous`, and the public, throttled
      `GET /api/auth/anonymous`. `GoogleWebClientId` may be empty (DEV
      authorizer audience `no-oidc-client`). The Floci hook deploys the API
      without a client in DEV, with only that route. `deploy.sh`'s smoke
      test requires RBAC.
    - App: a spinner until the mode is known; falls back to DEV only
      without a client ID of its own. DEV shows all tabs and camera
      buttons, hides sign-in, account, sign-up and Admin, labels the title
      "dev", and never syncs. New [execution-mode.md](execution-mode.md).
    - S3 and Cognito were already used only with both IDs set; now
      specified, and shown in the new Settings health line
      (`🔌 API · ☁️ AWS · 🔑 OIDC`).
    - 22 Java and 133 Flutter tests pass; checked live in DEV through
      Floci and Chrome.
147. **Define devices, users and places (device groups). Give each device
    a funny, collision-resistant ID (`adjective_adjective_thing`, such as
    `automatic_paranoid_gadget`) on first load; add the device ID and the
    user ID to every event; when a user signs in, let them own the events
    recorded anonymously on the device, so none are lost (3 grabs signed
    out + 2 after = 5 events). Show the device ID discreetly under the
    version in Settings, and a discreet emoji health check for API, OIDC
    and AWS that asks the auth module whether the expected settings are
    set.** (2026-10-01)
    - New [devices-users-places.md](devices-users-places.md). `DeviceId`:
      1053 adjectives × 1052 × 1091 things, about 1.2 billion IDs, made
      with `Random.secure()` and kept in the `settings` store (`device`).
    - Events carry `deviceId` and `userId` (the Google ID, or
      `anonymous`). A sign-in, or a session restored at launch, takes over
      the anonymous events (`Persistence.claimAnonymous`). Cloud sync now
      uploads only the signed-in user's events and their clips.
    - Places are defined but not built (no place ID yet).
    - Auth API: `GET /api/auth/anonymous` adds
      `"settings": {"oidc": …, "aws": …}` (`Settings`; new template
      parameters `IdentityPoolId` and `UserDataBucket`, passed by
      `deploy.sh` and, from `.env`, by the Floci hook). The deploy smoke
      test requires both set.
    - Settings: the device ID under the version; the health line compares
      the API's settings with the build's own (⚠️ when they disagree).
    - 23 Java and 142 Flutter tests pass; the local API answered with its
      settings live through Floci.
148. **Commit the `.gitignore` change.** (2026-10-01)
    - `.env.*` is ignored, so copies like `.env.ga` stay out of git;
      `!.env.example` keeps the committed template tracked.
149. **Make the Codespaces link in the README default to 4 cores.**
    (2026-10-01)
    - The badge URL adds `?machine=standardLinux32gb` (4 cores, 16 GB), and
      Codespaces step 1 says so and how to pick 4-core by hand.
150. **Review the dev container so the system works on a new GitHub
    Codespace, and fix what's needed.** (2026-10-01)
    - `devbox install` failed: Nix got HTTP 403 from api.github.com
      (unauthenticated rate limit). New `.devcontainer/post-create.sh`
      passes the codespace's `GITHUB_TOKEN` to Nix (`NIX_CONFIG`), in
      post-create and every shell, without writing the token to disk.
    - Floci couldn't reach the dev servers in docker-in-docker: they bound
      127.0.0.1. `PRESENCE_BIND_HOST` (0.0.0.0 in the dev container).
    - The auth API's arm64 Lambdas wouldn't run on x86_64 Codespaces: a
      template `Architecture` parameter, set from the host by the Floci
      hook (AWS stays arm64).
    - `local-certs.sh` also regenerates a certificate from another
      machine's mkcert CA.
    - Pinned devbox 0.18.1 and Nix 2.35.0 (checksummed installer), locked
      the docker-in-docker feature, added `lsof` (used to stop the web
      server), `hostRequirements` (4 cores, 16 GB), and fixed the stale
      `/workspaces/blank-devbox` workdir.
    - Verified with the Dev Containers CLI on an arm64 Mac; not run on an
      x86_64 Codespace.
151. **Merge all pending PRs to main.** (2026-10-01)
    - Merged #88 (4-core Codespaces link), then merged `main` into #87
      (`codespaces-fixes`) and merged it. Conflicts resolved: the README's
      Codespaces steps keep the 4-core link and mention `post-create.sh`;
      the auth API template keeps `IdentityPoolId`, `UserDataBucket` and the
      optional `GoogleWebClientId`, plus `Architecture`; the Floci hook
      passes all four parameters. Request 148 (dev container) is renumbered
      150, after main's entries.
152. **Merge all pending PRs, and say in the README that without OIDC
    authentication is disabled and the anonymous user gets all access, and
    that without the AWS settings no events are shipped to S3.**
    (2026-10-01)
    - Merged #84 and #86, then #80–#83 and #85, resolving their
      request-log numbering (142–148). #87 and #88 were merged separately
      (entry 151).
    - README "Before you start": a warning with both consequences, and a
      pointer to the Settings health line that shows them.
153. **Check the health logs and fix the issues (the web app's CDN and
    HTTPS checks failing).** (2026-10-01)
    - Cause: the Floci container was stopped by a `devbox services stop` in
      another checkout (its `docker compose down` shares the project), and
      `4-floci` ended with exit code 0, so `restart: on_failure` never
      brought it back. The web app itself stayed up.
    - Restarted `4-floci` in the running instance; every check went ✅.
    - `4-floci` now has `restart: always`.
154. **Review the health check script: print one line per check, every
    15 s, checking the API, AWS and the rest.** (2026-10-01)
    - `scripts/health-check.sh` now prints one timestamped line per check
      with a reason, and adds `🔌 api` (the local auth API's mode),
      `🔑 oidc` and `🪣 aws` (whether the API reports their settings set).
    - README example and [dev-environment.md](dev-environment.md) updated.
155. **Add a "Device" navigation target that opens a map with the device's
    location, as close as possible; let the user override the location by
    repositioning the map; send the device's position on events too.**
    (2026-10-01)
    - New Device tab between Events and Settings: an OpenStreetMap map
      (`flutter_map`) with a fixed center pin, a card with the device ID,
      coordinates and source, and a My location button. Swiping between
      tabs is off there, so drags move the map.
    - The device's position comes from `geolocator` at best accuracy, read
      at launch (Android and iOS location permissions added). Moving the
      map sets the location by hand; it's kept across restarts until My
      location.
    - Every event gets `location` (`lat`, `lng`, `accuracy`, `source`,
      `time`) when it's published, in storage and the cloud JSON. New
      [device-location.md](device-location.md).
    - 151 Flutter tests pass; web release builds. Not tried on a device or
      in a browser with real positioning.
156. **On the map, label the device ID as a device ID and the position as
    a position, and add zoom in and out controls.** (2026-10-01)
    - The Device tab's card labels "Device ID" and "Position (latitude,
      longitude)".
    - Zoom in / Zoom out buttons above My location step the zoom around the
      center (2–19), turning off at their limits.
157. **When a device ID is generated, before the UI is shown, check for a
    consent verification hash for the device. Without one, ask for consent:
    that the user has the right to record, and that face data is biometric
    data under the GDPR, explained in plain terms. Once collected, don't
    ask again.** (2026-10-01)
    - New [consent.md](consent.md): `DeviceConsent` (a `consent` settings
      record with the device ID, text version, time and a SHA-256
      verification hash) and `ConsentScreen` (two ticks, then **Agree and
      start**).
    - At launch the app checks the consent before anything shows. The
      cameras open only once it's given or found. Agreeing saves it and
      publishes a "Recording consent given" event.
158. **Add a "Subjects" navigation screen listing the identified subjects,
    each with a frame captured on the last event with that subject; a
    line opens a "Subject" screen with a map and a dot per event with the
    subject, the most recent fully opaque and older ones more transparent;
    by default the last 20 events, configurable in Settings.** (2026-10-01)
    - New Subjects tab between Events and Device: one card per tagged name
      (matched ignoring case), most recently seen first, with the frame
      from their latest event and a dot where they were clicked, when
      they were last seen and how many events they're on.
    - Tapping a card opens the subject's screen: an OpenStreetMap map with
      a red dot at each event's location, fading from 100 % (newest) to
      15 % (oldest shown), fitted on the dots; under it, the events, which
      play their clip when tapped.
    - New Settings section, **Subjects**: "Latest events on a subject's
      map", 5–100, default 20 (`SubjectsConfig.mapEvents`, stored with the
      config).
    - With five tabs, an admin's app bar overflowed a 320 dp phone; the
      tabs now narrow (down to 40 dp) only where they don't fit.
    - New [subjects.md](subjects.md). The OpenStreetMap tiles and credit
      are shared with the Device map (`lib/location/map_parts.dart`).
159. **On a subject's map, show one color per device and opacity per age
    on the tracking dots per event.** (2026-10-01)
    - Built (a color per device, with a device legend), then replaced by
      request 161 before it merged.
160. **When a user clicks an event on the map, open it in the Events tab.**
    (2026-10-01)
    - Tapping a dot closes the subject's screen, switches to Events, scrolls
      to the event and outlines it for 4 s. Done in the same PR as 159,
      since both change the subject map's dots.
161. **Change it: make the color always match the subject, and the opacity
    the age; never mind the device ID here.** (2026-10-01)
    - Each subject has one color (`Subject.color`), picked from its name
      among Gruvbox's seven accents, so it's the same everywhere: every
      dot on its map, and the dot on its frames in the Subjects list and
      under the map. Opacity still runs from 100 % (newest) to 15 %
      (oldest).
    - The device colors, the device legend and the device ID in the event
      list are gone. A dot's tooltip gives its time and camera.
    - 169 Flutter tests pass; the web release builds.
162. **On top of the Subjects page, put a map merging all events, each
    subject identified by a color, with a square of that color on the
    subject's line for reference.** (2026-10-01)
    - The Subjects tab now opens with a map of every subject's latest
      located events, each dot in its subject's color and faded by age; a
      clip with several subjects gets a dot for each, and tapping one
      opens its event. Each subject's row has a matching color square
      before the name.
    - The subject screen's map and the new one share one map widget.
163. **Make the consent shorter: one click to agree, with the two
    conditions highlighted.** (2026-10-01)
    - The consent screen drops its checkboxes and long sections: the two
      conditions (the right to record; faces as biometric data under the
      GDPR, and the user's responsibility) are highlighted boxes with a
      bold statement and one plain line each, and **I agree** accepts.
    - [consent.md](consent.md) updated. The consent version stays 1: what's
      agreed to is the same, so devices that agreed aren't asked again.
164. **Codespace creation still fails; the pasted creation logs were cut
    off before the error.** (2026-10-01)
    - Every log stopped inside the image build's Nix step, which listed and
      copied ~800 store paths (3.5 GiB download, 9.8 GiB unpacked). The
      error itself was never visible.
    - The image no longer fills the Nix store. `post-create.sh` does it,
      quietly, then `devbox install`; a failure names the step and prints
      the free disk space. A failure there still opens the codespace with
      a terminal.
165. **At start and every 15 s, re-sync events with S3: upload the ones only
    on the device, download the ones only in the user's folder, at most two
    weeks or 1000 of them, then update the Events and Subjects tabs, so
    every device shows the same user data as S3.** (2026-10-01)
    - `CloudSync` now fetches on every pass, not once per sign-in, and
      passes run every 15 s (was a minute). The window is 14 days (was 7),
      with at most 1000 events per pass, the newest first.
    - Listings stay small: all of `events/` on a user's first pass, the
      whole window once an hour, and otherwise only today's and yesterday's
      partitions. A new remote event's clip is found by listing only its
      own keys. `CloudSession.list` takes a prefix.
    - Downloaded events join the event log, so both tabs update at once.
166. **On the Events tab, show only this device's events by default, with a
    checkbox at the top to see all devices.** (2026-10-01)
    - `EventTimeline` takes the device ID and an "Only this device"
      checkbox (a `ValueNotifier` kept by `HomeScreen`, so it survives tab
      switches), on at launch. Events without a device ID yet count as
      this device's. Opening another device's event from a subject's map
      clears it.
    - New `events_filter_test.dart`: filtered at launch, all after
      clearing, kept across a tab switch, and a new event shows before
      it's saved. 173 Flutter tests pass. Opening another device's event
      isn't covered by a test.
167. **Add a battery charge indicator to the Device screen, if possible,
    using open web APIs or a Flutter alternative.** (2026-10-01)
    - The Device tab's card has a **Battery** line: the charge, whether
      it's charging, full or on battery, a matching icon, and a warning
      below 15 %. "Not available in this browser" where there's no
      reading.
    - Read through `battery_plus` (Android, iOS, and the web's Battery
      Status API, which Firefox and Safari lack), when the tab opens, when
      charging changes and every minute. Not stored or sent.
    - 173 Flutter tests pass; web release, Android debug and iOS debug
      builds compile. Numbered after #99's 165.
168. **Make sure settings are persistent per device; store them on S3 as
    well, if S3 is available, or else use the local database. When the app
    starts and the device ID is determined, fetch its settings or
    initialize them with the defaults.** (2026-10-01)
    - The settings record now carries `updatedAt`, when the user last
      changed it, and stays in the local database as before.
    - With S3 available, it also goes to
      `<identityId>/devices/<deviceId>/settings.json`. The first sync pass
      after start fetches it, and the newer of the two wins. Every change
      is uploaded. A device with no record starts with the defaults and
      uploads them.
    - Without S3, only the local database is used.
    - 181 Flutter tests pass; the web release builds.
169. **Make the device info panel align to the top left.** (2026-10-01)
    - The Device tab's info panel (device ID, position, battery, source)
      now sits in the map's top-left corner, as wide as its content (at
      most 560 px), instead of centered across the top.
    - 181 Flutter tests pass.
170. **On a grab, regardless of source, capture the preview with the past
    seconds and show it at once; after the configured seconds, capture the
    final clip with the total duration, so it's always full and correct and
    no videos are joined. Always show the full clip, or the preview until
    it exists.** Later: **trimming every 5 seconds is fine.** (2026-10-01)
    - Recording already made the preview and the full clip as separate
      recordings on every platform. The players joined them, playing the
      preview and then continuing into the full file. Now the preview plays
      alone, labelled "Preview", and the full clip replaces it as soon as
      it's recorded, at the same moment.
    - Web files weren't the clip's length: the full clip came from the
      oldest recorder, with up to 2 × *before* of history. Chosen fix (of
      trimming at keyframes, re-encoding, or player only): recorders ask for
      a keyframe every 5 s, and `cutWebm` cuts each file to its window
      without re-encoding, stating its duration.
    - Tests: `webm_trim_test.dart` (a Chrome-like file: cut from the
      keyframe before the window, frames once each, duration stated,
      across a non-keyframe cluster break, cut twice, garbage left alone);
      pool tests for the trimmer (preview and full, one call for shared
      holds, a failed cut keeps the file). 188 Flutter tests pass.
    - Checked with a real 20 s recording from headless Chrome's fake camera:
      keyframes came at 0, 5, 10.05 and 15.05 s; a 7–17 s cut started at
      the 5 s keyframe, ffmpeg decoded its VP8 and Opus cleanly, and Chrome
      reported 12 s, seeked to 2 s and played. Not tried by pressing Clip in
      the running app.
171. **Automatically trigger a grab every 240 minutes (configurable from
    half an hour to daily in Settings), like the others, through the same
    pipeline.** Then, in the same request: **also take one when the app
    starts.** (2026-10-01)
    - New [scheduled-clips.md](scheduled-clips.md): `ScheduleConfig`
      (`enabled`, `every`: 240 min, 30 min–24 h) and a **Scheduled clips**
      Settings section. `CameraRig` takes a **startup clip** once the
      camera has a full "before" part, then a **scheduled clip** every
      interval from the last one, both through `requestClips` (triggers
      `startup` and `scheduled`).
172. **Push all changes, sync git, update Y and push an RC tag.**
    (2026-10-01)
    - Merged #103, #104, #105 and #102 (renumbering their request-log
      entries 168–171), with the analyze and tests run on each merge.
    - Y is now 4 (`version.Y.txt`): versions are `0.4.Z`.
    - Tagged `main` as an RC with `scripts/release-rc.sh` (`0.4.<Z>-RC`),
      which publishes the prerelease and deploys to
      https://rc.presence.nu01.com.
173. **Add the temperature in Celsius to the Device screen, if Flutter can
    get it.** (2026-10-01)
    - Flutter has no temperature API, and neither do browsers or iOS (only
      a thermal state there). Android reports the battery's temperature, so
      the Device panel shows "Battery temperature: 31.5 °C" on Android,
      hot (error color) from 45 °C, and nothing elsewhere.
    - Read through a new `presence/device` channel in `MainActivity`, with
      each battery reading (at open, on charging changes, every minute).
    - 202 Flutter tests pass; Android debug and web release builds compile.
      Not yet read on a phone.
174. **Merge the Events and Subjects screens into "Monitoring": on top, to
    the left, the map with all subjects and clickable events; on top, to the
    right, the subjects, one card each, opening the subject's map and
    history; below the map, all events, by default only this device's, with
    a checkbox for all.** (2026-10-01)
    - New Monitoring tab (`MonitoringView`) in place of Events and Subjects,
      between Camera and Device. Wide screens (720 dp+): the map top left
      with the events under it, the subjects down the right (340 dp).
      Phones: the map, a sideways strip of compact subject cards, then the
      events. Swiping between tabs is off on it, as on Device.
    - `SubjectsView` split into `SubjectsMap` and `SubjectList`. A tapped dot
      scrolls this tab's events to its event, as before.
    - New [monitoring.md](monitoring.md); the other specs updated. 202
      Flutter tests pass; web release builds.
175. **Disband the Device screen as well: make the position label and map a
    section of Settings, make Settings full width (it already shows the
    device ID), and move the battery indicator over the camera screen, to
    the left, in the same style as the readiness indicator, which moves to
    the left as well.** (2026-10-01)
    - Settings is full width and has a **Location** section: the labeled
      position and its source, then the map (40 % of the screen's height,
      200–320 px) with the pin, zoom and My location buttons. A drag on
      the map moves it, not the list or the tabs. The device ID isn't
      repeated there.
    - Over the camera, bottom left: battery, temperature (Android) and
      readiness pills, one style. In a row level with Flip and Clip on
      wide screens; stacked above the buttons' row on phones, so they never
      touch them.
    - With Monitoring (174) merged first: three tabs, Camera, Monitoring
      and Settings. App-level tests now run with a blank map layer and a
      locator that fails at once, so Settings' map settles. 204 Flutter
      tests pass; web release and Android debug builds compile.
176. **The Monitoring screen is broken: make the first row the map (left)
    and the subjects (right), and the second row the full width for the
    event cards.** (2026-10-01)
    - Wide screens: the map and the subjects (340 dp) share the top row
      (two fifths of the height), and the events fill the full width
      below. Phones stay stacked.
    - The clip card was stretching its thumbnail across the whole width
      (the video filled the screen): from 600 dp on, the 16:9 thumbnail
      (320 dp) now sits beside the details.
177. **If the dev tag is shown, show the version in it.** (2026-10-01)
    - The "dev" label next to the title reads "dev 0.4.<Z>" when the build
      has a version (just "dev" without one), and is cut short with an
      ellipsis where there's no room.
178. **Change the Monitoring screen: only two columns, the map and then the
    events; each event shows its subjects and their colors.** Then, in the
    same request: **on the map, label each subject's newest (full opacity)
    dot with their name; move the checkbox to the top of the page; add some
    padding and width control, make it look nice.** (2026-10-01)
    - Monitoring: the map (rounded, outlined) on the left, the events on
      the right (two fifths of the width, 360–520 dp); on phones the map
      (35% of the height) above the events. 16 dp padding and gap (12 on
      phones), the page centered past 1600 dp. The subjects list is gone.
    - Clip cards list their subjects, each after a square in their color
      (`EventSubjects`).
    - The map labels each subject's newest located dot with their name, in
      a pill edged in their color; tapping it opens the subject's screen.
    - "Only this device" is a filter chip at the top of the tab
      (`ThisDeviceOnly`), out of the timeline.
    - 212 Flutter tests pass; web release builds.
179. **Make the map and position the first setting in Settings.**
    (2026-10-01)
    - The Location section (position and map) is now the first in
      Settings, above Camera; the version, device ID and health lines stay
      at the bottom.
    - Tests that used sliders further down now scroll to them. 212 Flutter
      tests pass.
180. **Every time a clip is grabbed, detect whether it contains any
    subject, with the best technology for each platform (TensorFlow, with
    TensorFlow.js and Dart): recognize all subjects on the event, on the
    first frame each appears.** Answers: above a configurable threshold,
    tag automatically; with low confidence, emit an event asking the user
    to tag; people by face with appearance as the fallback; web first,
    then mobile. (2026-10-01)
    - New [recognition.md](recognition.md): new clips are sampled every
      0.5 s once recorded; EfficientDet-Lite0 finds people, cats and dogs,
      BlazeFace and MobileFaceNet embed faces, MobileNetV3 embeds looks;
      each is compared with the subjects' references (their latest vouched
      tags' frames). From 80 % (Settings) a recognized tag, from 50 % a
      suggestion and a "Is this Rex?" event with Yes / No.
    - The same `.tflite` models on every platform, decoded and matched in
      shared Dart; on web through TensorFlow.js (`tfjs-tflite`), served
      with the app. Android and iOS come in the next PR.
    - Tags have a source (manual, detected, suggested, confirmed) and a
      confidence; suggestions aren't tags until confirmed. A Recognition
      section in Settings.
    - 233 Flutter tests pass, plus 3 in Chrome with the real models and a
      real `MediaRecorder` WebM; web release builds.
181. **Increase the font size of the dev tag.** (2026-10-01)
    - The "dev" label's text is 14 sp (`labelLarge`, was 11 sp
      `labelSmall`), with a little more padding (8 × 2 dp). It still cuts
      short with an ellipsis where there's no room.
182. **Add a "show system events" flag in the monitoring view: default true
    in dev mode and false in other modes; marked, show all events,
    including application started and system events; unmarked, only grab
    events.** (2026-10-01)
    - A **Show system events** filter chip sits next to Only this device at
      the top of Monitoring. Off, the timeline shows only grabs
      (`ClipRequested`: by hand, on motion, scheduled, at start) and the
      recognition suggestions about them ("Is this Rex?"); on, every
      event. It starts on in DEV and off in RBAC, and keeps its state
      across tabs.
    - Off with only system events, the timeline says "No grabs yet: system
      events are hidden". Opening a hidden event from elsewhere turns it on.
    - Tests that look for system events in RBAC turn the chip on first
      (`revealSystemEvents`). 215 Flutter tests pass.
183. **Make the status message a pill beside the readiness pill instead of a
    separate line.** (2026-10-01)
    - The "Clip started · saving the next 15 s" message (and its motion,
      scheduled and startup forms) is no longer a snackbar along the
      bottom: it's a pill with the clip's icon beside the readiness pill,
      for 4 s, on the Camera tab. Tapping it opens Monitoring (it was the
      snackbar's View).
    - On phones the readiness and the message share the stack's lowest
      line; on wide screens the row keeps clear of Flip and Clip. Pills cut
      long labels short with an ellipsis.
    - 214 Flutter tests pass (2 new: the pill's place at 320 and 1280 dp).
184. **In the camera view, make messages show as a pill beside the
    readiness pill, to the right, at the bottom, so they don't move or
    cover other components.** (2026-10-02)
    - Every message on the Camera tab is now that pill (`CameraMessage`):
      the clip messages (from #183) and "Sign-in failed: …", which was
      still a snackbar (it pushed Flip and Clip up). A newer message
      replaces the shown one; each stays 4 s. On other tabs the sign-in
      error is still a snackbar.
    - Added to the same PR as #183, with `main` merged in.
    - 237 Flutter tests pass (new: the sign-in error as a pill; a message
      leaves the readiness pill and Clip where they were).
185. **A QR code sharing function: last in Settings, an icon with a Share
    button and a QR code, to open the app (or the site, without the app) on
    another device as a new device, with a new device ID, of the same user;
    unauthenticated, sign in, checked to be the same user.** (2026-10-01)
    - Settings ends with **Add a device**: a dialog with a QR code of
      `<app>/?from=<device ID>&user=<user code>`, Share (the system's share
      sheet, or a copy) and Copy link. The user code is a short SHA-256 of
      the Google account ID, so the link has no account ID or token.
    - A device opened with the link keeps its own device ID and shows a
      banner: sign in with the account that shared it; another account
      (with Sign out); or this is the sharing device. The same user joins,
      with a message; the web address drops the link's query.
    - Android: an App Link intent filter for the site's `/app` hands links
      to the app (`app_links`); it needs an `assetlinks.json` (the release
      key's SHA-256) to open them without asking. iOS opens the site.
    - Added `qr_flutter`, `share_plus` and `app_links`. 220 Flutter tests
      pass; the web release and an Android debug APK build.
    - Spec: new [Add a device](add-device.md).
186. **Merge (recognition on web, #119) and start Android.** (2026-10-02)
    - Merged #119.
    - Recognition on Android: LiteRT through `tflite_flutter` (the same
      models, a background isolate each), and a new `framesAt` channel
      method reading many frames of an MP4 with one
      `MediaMetadataRetriever`. The Settings switch works there now.
    - The root Gradle build pins `tflite_flutter`'s Kotlin to JVM 11 (its
      Java target).
    - New on-device integration test, run on an Android 15 emulator: the
      same face scores as on web, `framesAt` on an MP4, and a clip where
      Grace Hopper appears at 1 s tagged on the 1.0 s frame. 233 Flutter
      tests pass; web, Android debug and release, and iOS (unsigned) build.
    - iOS now builds through CocoaPods (`tflite_flutter` ships its
      `TensorFlowLiteC` that way): `Podfile`, `Podfile.lock` and the Xcode
      project's Pods.
187. **Besides the "Tag" button, in the event player screen, add an "Auto"
    button that tries to tag automatically based on known subjects (people
    and pets), client side only.** (2026-10-02)
    - The player has **Auto** (✨) beside **Tag this frame**: it runs
      [recognition](recognition.md) on the clip shown, on the device, even
      on restored clips and with recognition off in Settings, and says who
      it tagged, who it asked about, or why it found no one. Disabled
      where recognition can't run (Android, iOS).
    - `SubjectRecognizer.recognizeNow` queues a run after any in progress
      and returns a `RecognitionResult`; `SubjectRecognizerScope` gives the
      player the app's recognizer. The title and buttons wrap on narrow
      dialogs.
    - 238 Flutter tests pass; web release builds.
188. **Merge (#120, recognition on Android), clean, update Y, rebuild.**
    (2026-10-02)
    - #120 was already merged. Removed the recognition worktree and the
      merged branches.
    - Y is now 5 (`version.Y.txt`): versions are `0.5.Z`.
    - Rebuilt from `main` after `flutter clean`: `make` (web, Android
      release APK, iOS unsigned), and the dev services restarted.
189. **Sync git: merge all pending PRs and check out main; wait for all
    agents to be done and sync again.** (2026-10-02)
    - Merged #116, #117, #118 and #115, then, once the other sessions were
      idle, #120 and #121, each after merging `main` into it, resolving
      conflicts (request-log numbers, now #181–#187; `pubspec`; the app
      root, with both the recognizer scope and the join link), and passing
      the tests (253 at the end) and builds.
    - Recognition suggestions ("Is this Rex?") count as grabs, so they
      show with Show system events off.
    - #112 (an earlier Monitoring layout, replaced by #113) stays open,
      not merged.
190. **Make the QR code appear at the end of Settings, no need for a popup:
    show the QR code, link and Share button at the end of Settings.**
    (2026-10-02)
    - The Add a device button and its dialog are gone: the end of Settings
      shows an **Add a device** title, the QR code, the explanation, the
      link, and **Copy link** and **Share** in place
      (`AddDeviceSection`).
    - 253 Flutter tests pass; web release builds.
191. **On the Settings panel, put the location beside the map, to the
    right, so that scrolling doesn't hit the map.** (2026-10-02)
    - The Location section is a row: the map on the left, and to its right
      the position (label, coordinates, where it came from) in a column 36 %
      of the width (120–320 px). A drag on that column scrolls Settings; the
      map still takes drags on itself.
    - The "Settings is full width" test became a check of the new layout at
      360 and 1280 px, with a drag beside the map that scrolls the list.
      254 Flutter tests pass.
192. **After a clip is fully recorded (before + after), run the recognition
    pipeline to identify subjects: same rule, first frame matching only, no
    duplicates.** (2026-10-02)
    - New clips were already searched, but each was queued the moment it
      was published and then waited in the queue for its "after" part, so
      a clip still recording held up the others and the player's Auto. Now
      a new clip is queued only once its full recording is saved.
    - Same rules as Auto: a subject is tagged (or asked about) once, on the
      first frame they're found on; subjects already on the clip are
      skipped. A new clip already searched with Auto while recording isn't
      searched again.
    - Two new recognizer tests drive it through the event bus with a clip
      still recording. 256 Flutter tests pass.
193. **The recognition pipeline must have two segments, one to identify
    subjects (people and pets) and another to identify tags (human, cat,
    dog, bicycle, bottle). Subjects have identity (person Julio, dog Fido);
    tags are just for future search (videos of cats and bicycles).**
    (2026-10-02)
    - Recognition now runs two segments on the same frames and the same
      EfficientDet pass: **subjects** as before, and **object tags**: every
      one of the detector's 80 COCO labels (`person` named `human`) scoring
      0.5 or more, each kept once per clip from the first frame it's seen
      on, over the whole clip. They need no references.
    - Stored with the clip as `objectTags: [{label, ms, score}]` (absent
      until searched), synced with its event, shown as chips on the clip's
      card. A clip already searched for objects isn't searched again.
    - Settings: **Tag objects in new clips** (default on,
      `recognition.objects`). Auto also tags objects on clips without them
      and says "Also saw: cat, bicycle."
    - `Vision.analyse` returns a `FrameAnalysis` (subjects seen, objects);
      once every subject is found, frames only go through the detector.
    - 262 Flutter tests pass (6 new), the real-model Chrome tests pass (the
      Hopper frame gets `human`), and the web release builds. The Android
      integration test is updated but not rerun.
194. **Add a search bar on top of the events page, top left, beside the
    checkboxes.** (2026-10-02)
    - A **Search events** field (`EventSearch`, 220 dp, with a search icon
      and an x to clear) leads the Monitoring tab's filter row, before Only
      this device and Show system events; the row wraps on narrow phones.
    - Typing filters the timeline live, case-insensitive, on each event's
      title, detail, camera label and, for clips, the names tagged on them
      (not unconfirmed suggestions). It combines with the chips, says
      `No events match "<text>"` when nothing matches, keeps its text
      across tabs, and clears itself when an event it hides is opened from
      a map. The fields searched live in one function,
      `eventSearchFields` / `eventMatches` in `lib/events.dart`.
    - New `events_search_test.dart` (5 tests). The subjects test that opens
      a far-down event now runs at 400 x 900, since the field adds a row to
      the phone header. 267 Flutter tests pass (after merging #126 and #130); web release builds.
195. **Create a script to `curl | sh` that downloads, extracts and runs the
    right Presence app; fall back to web if no native one works.**
    (2026-10-02)
    - Added [scripts/install.sh](../scripts/install.sh) (POSIX `sh`): the
      latest GA's Linux bundle for x64 or arm64, sha256-checked when the
      release API answers, kept in `~/.local/share/presence/<tag>/` and run;
      otherwise, or when the download, the libraries, the display or the
      app fail, it opens https://presence.nu01.com. See
      [Install script](install-script.md); the README shows the command.
    - Tested in Ubuntu 24.04 amd64 and arm64 containers (native run under
      Xvfb, cache reuse, missing libraries, no display, no arm64 asset).
196. **Fix conflicts and merge** (#126, #130 and #128). (2026-10-02)
    - Merged in request order: #126, then #130 after merging `main` into
      it (in the recognizer, a new clip already searched with Auto skips
      only the subjects' segment; object tags still run if it has none),
      then #128 (its request-log entry renumbered #194). 267 Flutter tests
      pass on the result; web release builds.
197. **Make the search work with object tags, then sync everything.**
    (2026-10-02)
    - The Events search also matches a clip's object tags ("bicycle" finds
      the clips with a bicycle).
    - While searching, the list matches again when a clip's tags or object
      tags change, so a clip recognition tags after the search was typed
      shows up then (this was a known limitation).
    - 268 Flutter tests pass; web release builds.
198. **Make the GitHub Actions build both arm and x86 Linux, and the release
    have them both.** (2026-10-02)
    - The release workflow's `linux` build runs twice: x64 on
      `ubuntu-latest` and arm64 on `ubuntu-24.04-arm`, since Flutter
      doesn't cross-compile Linux desktop. Matrix entries got a `name`
      (`linux-x64`, `linux-arm64`) for the job and artifact names.
    - Releases carry `presence-<tag>-linux-x64.tar.gz` and
      `presence-<tag>-linux-arm64.tar.gz`.
199. **Make a browser refresh keep the same view (camera / events /
    settings).** (2026-10-02)
    - The open tab is remembered in the browser tab's `sessionStorage`
      (`TabMemory`), and restored on load once there's access; a new
      browser tab still starts on the Camera, and the apps are unchanged.
    - Tests: restored after a reload for each tab, an unknown value or no
      access opens on the camera, and signing in later goes back to it;
      the `sessionStorage` itself in Chrome. 256 Flutter tests pass; web
      release builds.
200. **Create a presence-sh component with the template for a bucket,
    distribution, records and ACM certificate to serve the curl bang URL;
    test it until it works on a Raspberry Pi. Every GA release updates it.**
    (2026-10-02)
    - Added [presence_sh/](../presence_sh) (stack `presence-sh`): an ACM
      certificate for `sh.presence.nu01.com`, a private bucket, a
      CloudFront distribution that serves `install.sh` at every path
      (HTTPS only) and A/AAAA records. See [Install URL](install-url.md).
    - [scripts/deploy-sh.sh](../scripts/deploy-sh.sh) deploys it, uploads
      the script, invalidates and smoke-tests it; the Deploy workflow runs
      it on every `*GA` tag after the site.
    - Deployed by hand: `/` and `/install.sh` serve the script, http
      gets 403. The README and the script now show
      `curl -fsSL https://sh.presence.nu01.com | sh`.
    - Merged #129 and released `0.5.202610021047-GA`, the first GA with a
      `linux-arm64` bundle, for the Pi.
201. **(Fix found testing `curl -fsSL https://sh.presence.nu01.com | sh` for
    the Raspberry Pi.)** (2026-10-02)
    - The `0.5.202610021047-GA` arm64 bundle failed on Debian 12 (the base
      of Raspberry Pi OS Bookworm): `undefined symbol:
      g_once_init_enter_pointer`, because the Ubuntu 24.04 build needs
      GLib 2.80 and Debian 12 has 2.74.
    - The Linux release jobs now run on `ubuntu-22.04` and
      `ubuntu-22.04-arm`. Their PR bundles run (still up after 30 s under
      Xvfb) on Debian 12 arm64 and x64, and on Ubuntu 24.04 x64.
202. **(The sync of #197, finished)** (2026-10-02)
    - After #132, merged #127 (a browser refresh keeps the open tab) after
      merging `main` into it twice, as `main` moved meanwhile (request-log
      numbers only; 270 Flutter tests passed); #129 and #131 were merged by
      their own sessions. The main folder was fast-forwarded to `main`.
203. **What is the current average size of a clip on our bucket? And how big
    is the metadata JSON for a clip?** (2026-10-02)
    - Answered, nothing changed: on the production bucket 92 clips (all
      WebM), 12.7 MB on average (6.8–14.9 MB); a clip record about 394 B,
      a clip event about 301 B (500 B with tags), a thumbnail about 20 KB.
      Now in [Recording and data formats](data-formats.md).
204. **Empty all buckets.** (2026-10-02)
    - Asked first which ones: emptied only the two user-data buckets (prod
      and RC), every version and delete marker included (716 in all, about
      1.3 GB); the web, install-script and SAM buckets were left alone.
      Devices still hold their own copies.
205. **Add a section to the spec explaining how videos and metadata are
    recorded (file formats and encoding) and how they're represented on
    S3; make sure the metadata can be queried on S3 in the future, with
    friendly formats.** (2026-10-02)
    - New [Recording and data formats](data-formats.md): the containers,
      codecs, sizes, frame and bit rates per platform; the JSON rules (one
      compact UTF-8 object per file, no binary, epoch-ms UTC times, `…Ms`
      durations); each record's fields; the S3 layout; and an Athena table
      (partition projection) with an example query.
    - The S3 layout changed so the JSON can be queried without meeting
      media: clip records moved from `clips/<clipId>.json` to
      `clips/year=YYYY/day=DDD/<clipId>.json` (their event's day), and the
      recordings, thumbnails and tagged frames from `clips/` to `media/`.
      What a device uploaded under the old keys isn't uploaded again.
    - [Cloud sync](cloud-sync.md) and the bucket template's description
      updated. 271 Flutter tests pass (one new); web release builds.
206. **Add the Raspberry Pi dependencies and instructions to the README.**
    (2026-10-02)
    - New README section "Run it on a Raspberry Pi": 64-bit Raspberry Pi
      OS (Bookworm or newer) with the desktop, `sudo apt install -y curl
      libgtk-3-0 libegl1 libgles2`, then
      `curl -fsSL https://sh.presence.nu01.com | sh`; where it installs,
      how to update, and the web fallback. Also in
      [Install script](install-script.md#raspberry-pi).
    - Also asked: drop the download's checksum check ("just run it"). Not
      done in this change; the script still verifies when the release API
      answers.
207. **Make the events map centered on the latest event and zoomed out to
    catch all events; add zoom controls as well.** (2026-10-02)
    - The Monitoring tab's subjects map, and each subject's map, open
      centered on the newest event, as close as they can be with every
      dot in view (48 px padding, zoom 17 at most): each dot and its
      mirror through the newest, in Web Mercator, are fitted
      (`framedAround`). The whole world without located events, as before.
    - Zoom in and out buttons in the bottom-right corner, one step around
      the center, off at zoom 2 and 19. The Settings location map's zoom
      buttons moved to `MapZoomButtons` in `lib/location/map_parts.dart`,
      shared by both.
    - Spec: new "The map's view" section in [Subjects](subjects.md).
    - 274 Flutter tests pass (3 new in `subjects_test.dart`); the web
      release builds.
208. **Change the default clip times to 5 s before the trigger and 10 s
    after.** (2026-10-02)
    - `ClipConfig` defaults are now `before` 5 s and `after` 10 s
      (`defaultBefore`, `defaultAfter`, replacing the single
      `defaultLength` of 15 s), so a default clip is 15 s. The 5–60 s range
      and 5 s steps are unchanged, and settings already saved on a device or
      in the cloud keep their values.
    - The startup clip comes 5 s after a camera opens (once its "before"
      part is full).
    - Tests and the specs' example texts follow the new defaults. 270
      Flutter tests pass.
209. **Show the event counts (matching / all) beside the search at the top
    of the Events (Monitoring) tab.** (2026-10-02)
    - New `EventCount` right after the search field: "shown / all", where
      *shown* is what the timeline lists after the search and the chips,
      and *all* is every event in the log. It has a tooltip ("2 of 12 events
      shown").
    - The timeline's filter steps are now static helpers
      (`EventTimeline.ofDevices`, `ofKinds`, `matching`) used by both, so
      the count and the list always agree.
    - The field and the count share one row; on a 320 dp phone the field
      gets narrower so the count stays beside it.
    - Tests: the count follows the search, Show system events, new events,
      late object tags and Only this device; where it sits at 1280 and
      320 dp. 271 Flutter tests pass.
210. **Event counts: *all* is every event of this user on this device,
    updated as more load from S3; *matching* is after the search and the
    chips.** (2026-10-02)
    - `EventCount` now counts only the signed-in user's events
      (`EventTimeline.ofUser`). Events recorded signed out still count, since
      the next sign-in takes them over, and so do new ones not saved yet.
      Other users' events left on the device don't. *Matching* applies the
      search and both chips to those events.
    - `MonitoringView` takes the signed-in `userId` and passes it to the
      count. Events fetched by cloud sync join the log, so *all* grows as
      they arrive.
    - Test: another user's event is left out, a signed-out one counts, and
      cloud events raise *all* (one from another device isn't *matching*
      while Only this device is on). 272 Flutter tests pass.
211. **When the app loads, and every 3 hours, delete all events older than
    2 weeks (configurable in Settings from 1 day to three months).**
    (2026-10-02)
    - New `HistoryConfig` (`history: {keepMs}`): 14 days by default, 1–90
      days in 1-day steps. Settings has a new **History** section with a
      **Keep events for** slider.
    - `EventRetention` runs `Persistence.deleteEventsBefore` once the
      history is restored at load, then every 3 h. It deletes the events,
      their clip records and recordings, and suggestions about deleted
      clips, from storage and from the event log. A new setting applies on
      the next run, so dragging the slider deletes nothing.
    - Cloud sync's fetch window shrinks to the setting when it's shorter
      than two weeks, so deleted events don't come back from S3. Nothing
      is deleted from S3.
    - New spec: [event-retention.md](event-retention.md).
    - Tests that store fixed-date events now give the app a matching clock,
      so they won't break once those dates are more than two weeks old.
      278 Flutter tests pass; the web release builds.

212. **Create the concept of a profile, mostly in the auth module: when a
    user logs in, find the profile associated with that subject and load
    it; if there is none, create one and associate them, so it's current
    and found at the next login. This is so users can add collaborators,
    change emails or authentication providers without losing their data,
    which should be scoped to their profiles. Make it prominent in the
    spec. Make the profile ID like the device ID, `adjective-adjective-animal`,
    with word lists long enough to have no collisions.** (2026-10-02)
    - New [Profiles](profiles.md) spec, stated at the top of the spec index:
      data belongs to profiles, not logins.
    - Auth API: `ProfilesTable` (`id`, `createdAt`, `lastSignInAt`) and
      `ProfileSubjectsTable` (`<iss>#<sub>` → `profileId`, `email`,
      `linkedAt`). `GET /api/auth` finds the subject's profile, or creates
      one and links it (`Profiles`), and answers `"profile"` beside the
      roles, for every signed-in user. Two racing first sign-ins share the
      first link. The route is now throttled (20/s, burst 50).
    - Profile IDs (`ProfileId`): two different adjectives and an animal,
      hyphenated (`huge-wavy-darter`), from the device ID's 1053 adjectives
      and 1031 new animals: about 1.14 billion. A conditional put means no
      two profiles ever share an ID; a taken one is redrawn (10 tries).
    - App: `RolesClient.fetch` returns `UserAccess` (roles and profile);
      `RolesService.profile` holds it.
    - Not done yet, and listed in the spec: events' `userId`, the cloud
      sync folder and roles still use the Google account or email, and
      there's no way to link another subject to a profile.
    - 32 JUnit tests pass (9 new in `ProfilesTest`), 269 Flutter tests
      (2 new); `sam validate --lint` passes. In local Floci, the deployed
      `AuthFunction` created a profile and link, and returned the same
      profile on the second call.
213. **Always show the device ID and the profile ID on the Settings view.**
    (2026-10-02)
    - Under the version, two labelled lines, always there: **Device**
      `automatic_paranoid_gadget` (*loading…* until known) and **Profile**
      `huge_wavy_darter` (or why there's none: *none in DEV*,
      *checking…*, *not signed in*, *unavailable*). The IDs stay
      selectable (`device-id`, `profile-id` keys).
    - `SettingsView` takes `profileId` and `noProfile`; the home screen
      passes `RolesService.profile` and the reason.
    - Stacked on #133 (profiles). 272 Flutter tests pass (3 new in
      `add_device_test.dart`); the web release builds.
214. **Make both the device ID and the profile ID separated by `_`.**
    (2026-10-02)
    - Profile IDs are now `adjective_adjective_animal`
      (`huge_wavy_darter`), like device IDs; `ProfileId.PATTERN` and the
      examples across the auth API, the app and the specs follow. Device
      IDs already used underscores and are unchanged.
    - The two can now be the same string (191 animals are also device
      "things"); they're separate namespaces, and the spec says so.
    - Made on #133 before it merged, so no hyphenated profile was ever
      deployed. 32 JUnit tests and 269 Flutter tests pass.

## 2026-10-04

215. **One person, several Google accounts: let a user reach the same
    profile, objects and events from any of their identities, even two from
    the same provider (e.g. `jfaerman@gmail.com` and `julio@nu01.com`).**
    (2026-10-04)
    - Asked which IAM policy variables could replace
      `${cognito-identity.amazonaws.com:sub}`: none identifies a person
      across logins, and a Cognito identity holds only one login per
      provider. Chose developer-authenticated identities through the auth
      API.
    - New [Profiles](profiles.md):
      - an accounts table maps each Google account (`sub`) to a profile and
        its Cognito identity;
      - `POST /api/auth/credentials` issues developer-identity tokens
        (`presence_user` only), on the identity the account already had,
        so no data moves;
      - one-time link codes (10 minutes, hashed, throttled), unlinking,
        and the **Linked accounts** sheet;
      - a linked account shares the owner's roles.
    - The identity pool got `DeveloperProviderName: login.presence.profiles`
      and keeps Google. The bucket policy is unchanged.
    - The app now gets credentials from the auth API
      (`CognitoCredentials`), and `CloudSync.reconnect()` starts over after
      a link.
    - [Auth API](auth-api.md), [Cloud sync](cloud-sync.md) and
      [Sign-in](sign-in.md) updated.
    - Tests: 37 JUnit (14 new) and 277 Flutter (6 new) pass; both templates
      lint clean; Floci deploys the new tables, function and routes. Not
      deployed to AWS.
    - Before release, reconciled with #133 (request 212): the profile is
      #133's (`ProfilesTable`, `ProfileSubjectsTable` by `<iss>#<sub>`,
      `huge_wavy_darter` IDs, made at the first sign-in). This change's
      `AccountsTable` was dropped. The profile now also keeps
      `ownerSubject`, `ownerEmail` and `identityId` (set once), and the
      subjects table got a `profile` index.
216. **Increment Y for the data scoping change; tag a new RC and GA; rebuild
    and deploy it all; sync git (merge all pending PRs, reconciling #133
    with #144).** (2026-10-04)
    - Y is now 6 (`version.Y.txt`): versions are `0.6.Z`.
    - Merged #141, #142, #137, #138 and #140, each after merging `main`
      into it and passing the tests (request-log numbers now 206–211).
    - Reconciled #133 (profiles) into #144 (profile folders and linking):
      one design, in [Profiles](profiles.md). 47 JUnit and 295 Flutter
      tests pass, and the template lints clean.
    - The GitHub deploy roles (`github-deploy.yaml`) may now describe and
      update DynamoDB TTL, which the link-codes table needs.
217. **Create a voucher code system in the auth module and views: users
    submit a voucher code on the Request access sheet and get the
    voucher's role if it's valid; admins create codes (after the
    membership requests on the Admin screen) that grant a given role, with
    an expiration date and a usage count.** (2026-10-04)
    - Auth API: new `VoucherTable` (keyed by code), `POST /api/auth/voucher`
      (`VoucherHandler`, throttled like requests) to redeem, and
      `GET`/`POST /api/auth/vouchers` and `POST /api/auth/vouchers/delete`
      on `AdminHandler`. Codes are random `XXXX-XXXX-XXXX` (60 bits); a
      redemption is one conditional write (exists, not expired, uses left,
      not already used by this email), and any failure answers the same
      404. An Admin voucher also grants `presence_user`.
    - App: a **Voucher code** field and **Redeem** on the Request access
      sheet (a valid code re-checks the roles, so the user gets in at
      once); the Admin screen (now titled "Admin") gets a **Voucher codes**
      section: a form (role, valid-through date, uses) and the codes with
      their uses, expiry, redeemers, Copy and Delete.
    - Floci's local routes added. [Membership](membership.md) and
      [Auth API](auth-api.md) updated. 34 JUnit tests (11 new) and 273
      Flutter tests (2 new) pass.
218. **Add a button "All" to the camera view that shows this device's
    camera in the top left and a grid with the latest available image of
    every device in the profile.** (2026-10-04)
    - An **All** button (grid icon) left of Flip and Clip toggles the grid:
      this device's live camera in the top-left cell, then each other
      device of the signed-in user (the profile, whose events come from
      its cloud folder) with its newest clip thumbnail, its ID and age;
      tapping a cell plays that clip. Devices without an image show an
      icon. The camera isn't reopened when switching.
    - The pills keep room for the wider button row. [Navigation](navigation.md)
      and [Camera screen](camera.md) updated (the camera screen's leftover
      multi-camera grid statements replaced). 279 Flutter tests pass (8
      new, `camera_all_test.dart`); web release builds.
219. **Let there be three roles: `presence_root` for the members of the
     admin allowlist (the `nu01.com` domain), and also explicit emails, both
     as environment variables prefixed with `PRESENCE_`; then
     `presence_admin`, then `presence_user`. Roots can create
     `presence_admin` vouchers, admins can't, and nobody can create
     `presence_root` vouchers, so only roots make admins and admins only
     make users. Allowlist members (domain or email) have all three
     roles.** (2026-10-04)
     - Also asked first: merge all pending PRs. #146 (vouchers) and #145
       (camera All) were brought up to date with `main` and merged.
     - Auth API: `ALLOWED_DOMAINS`/`DOMAIN_ROLES` became
       `PRESENCE_ROOT_DOMAINS` and `PRESENCE_ROOT_EMAILS` (template
       parameters `RootDomains`, default `nu01.com`, and `RootEmails`,
       default none). Their verified users get `presence_root`,
       `presence_admin` and `presence_user`; the roles table can't give
       `presence_root`. DEV's anonymous user gets it too.
     - `POST /api/auth/vouchers` answers 403 for an Admin voucher unless the
       caller is a root; a root voucher stays a 400.
     - `scripts/deploy.sh` passes both on every deploy (environment or
       `.env`; the workflows take repository variables), logging only the
       number of emails; local Floci reads them from `.env`.
     - App: `rootRole` and `RolesService.isRoot`; the Admin screen offers
       Admin codes to roots only.
     - Specs: [Membership](membership.md), [Auth API](auth-api.md),
       [Execution mode](execution-mode.md), [Profiles](profiles.md),
       [Sign-in](sign-in.md), [Local CDN](local-cdn.md),
       [Production deploy](deploy.md). 62 JUnit tests (6 new) and 307
       Flutter tests (2 new) pass; the template lints clean. Not run in
       Floci: your main folder's services were running.
220. **Settings showed profile "none", a bug: there should always be a
     profile. Like the device ID, create one when the app starts if there
     isn't one, owned by no identity; the first sign-in makes that
     identity own it.**
     - App: `ProfileId` (the device ID's adjectives and the API's 1031
       animals) makes a profile at the first start, kept as the `profile`
       settings record (`EventStore.profileId`, `setProfileId`).
       `RolesService.profile` is always this device's profile; each roles
       check sends it (`GET /api/auth?profile=<id>`) and keeps the profile
       the API answers with. Signing out, a failed check and DEV keep it.
       Settings no longer shows *none in DEV*, *checking…*, *not signed
       in* or *unavailable*.
     - Auth API: a subject's first sign-in creates its profile with the
       app's ID when it's valid (`ProfileId.valid`: two different
       adjectives and an animal from the lists) and free, so the subject
       owns it; otherwise a fresh ID as before. A linked subject keeps its
       profile. Unsigned-in profiles stay on the device: nothing creates
       server rows without a sign-in.
     - Specs: [Profiles](profiles.md), [Settings screen](settings.md),
       [Auth API](auth-api.md), [Devices, users and
       places](devices-users-places.md), [Sign-in](sign-in.md), and the
       index, which listed Profiles twice. 64 JUnit tests (2 new) and 309
       Flutter tests (3 new, 2 rewritten) pass. Not run in Floci: the
       main folder's services are shared.
221. **(Fix found releasing 0.6: the RC deploy failed in the identity
    stack.)** (2026-10-04)
    - #144 had changed the authenticated role's description, which needs
      `iam:UpdateRoleDescription`. The RC deploy role lacks it, so
      `presence-rc-identity` failed and its rollback failed too
      (`UPDATE_ROLLBACK_FAILED`). The description is back to the deployed
      text, with a comment saying why it stays.
222. **In the detection pipeline, when a tag is detected, also store the
     frame where that was. When a user clicks the label, open the player
     paused at that position, for both subject labels and tag labels.**
     (2026-10-04)
     - Recognition already stored the position: each object tag keeps the
       `ms` of the first frame it was seen on, and each subject tag its
       `frameId` and `frameMs` (with the frame's JPEG). Nothing changed in
       what's stored; object tags still keep only the time.
     - App: the clip card's subject names (`EventSubjects`) and object tag
       chips (`ClipObjectTags`) are clickable (`OpenAtLabel`, with a "Show
       at 0:02.5" tooltip) when the clip is playable. A click opens the
       player (`showClipPlayer(at:)` → `ClipPlayerDialog.startAt` →
       `ClipPlayerView.startAt`, web and native) loaded at that point and
       paused, clamped to the clip window (`startPosition`). A subject
       opens at its earliest tagged frame; a tag without a frame plays
       from the start, as the card does.
     - Specs: [Clips](clips.md), [Subjects](subjects.md), [Subject
       recognition](recognition.md). 311 Flutter tests pass (2 new); web
       release builds. Not tried in the running app: the main folder's
       services are shared.
223. **Empty both the RC and prod buckets (all events).** An operation, not
     a code change. The RC user-data bucket was already empty. The prod
     bucket had 14 objects, all under one identity: 7 events, 2 clips
     (record, thumbnail and WebM, 62.6 MB in all) and 1 device settings
     record. `aws s3 rm --recursive` deleted all 14, so both buckets now
     list no objects. The bucket is versioned, so the deleted objects
     stay as old versions behind delete markers until the
     `expire-old-versions` rule removes them after 30 days. No feature
     spec changed.
224. **Show a log panel with the latest log events at the end of Settings,
    capturing all log messages: the AWS sync indicator said it failed, but
    not why. Then: make it its own view, only viewable by admins.**
    (2026-10-04)
    - New [Log](log.md) screen, opened from a **Log** button on the Admin
      screen (so `presence_admin` only); it isn't in Settings.
    - `AppLog.capture` in `main()` keeps the latest 500 entries: every
      `debugPrint` and `print`, Flutter errors and uncaught errors, each
      still printed as before.
    - Cloud sync now logs Cognito failures too (they weren't logged), the
      stack trace of other failures, the auth API's response when it
      refuses credentials, and renewed credentials.
    - Specs: [Log](log.md), [Membership](membership.md), [Cloud
      sync](cloud-sync.md), the index. 312 Flutter tests (3 new) pass; the
      web build compiles.
225. **Let DEV mode see the log screen; the log should be its own section
    in the nav bar. In DEV mode the anonymous user should be equivalent to
    root.** (2026-10-04)
    - The Log is a fourth tab after Settings (`HomeTab.log`,
      [lib/log_view.dart](../presence_app/lib/log_view.dart)), shown when
      the user is an admin; the Admin screen's Log button is gone. The tab
      controller is rebuilt when the roles add or remove it.
    - DEV's anonymous user already had every role up to `presence_root`
      (the auth API's `Roles.anonymous` and the app's fallback), so DEV
      gets the Log tab through the role check; a test now asserts
      `isRoot` in DEV. The Admin screen stays hidden in DEV: it needs a
      signed-in token.
    - Specs: [Log](log.md), [Navigation](navigation.md), [Execution
      mode](execution-mode.md), [Membership](membership.md), the index.
      312 Flutter tests pass; the web build compiles.
226. **On the create code screen, let me write the code that I want.
    Suggest a code containing the current season, an animal and a
    number. Also let vouchers have a discount value, default to 100%.**
    (2026-10-04)
    - App: the Admin screen's voucher form has a **Code** field,
      prefilled with a suggestion (`suggestVoucherCode`:
      `AUTUMN-OTTER-4821`, the northern meteorological season, one of 63
      animals, 100 to 9999), a dice button for another, and blank for a
      random code; and a **Discount** field (1 to 100 %, 100 by
      default). Cards show "N% off"; a taken code says so.
    - Auth API: `POST /api/auth/vouchers` takes optional `code` (6 to 40
      letters, digits and dashes, normalized to upper case with single
      dashes; 409 when taken) and `discount` (1 to 100, default 100).
      `discount` is stored, listed and returned on redemption; old items
      read as 100. Random codes and loose typing still work.
    - Specs: [Membership](membership.md), [Auth API](auth-api.md). 15
      VoucherTest (2 new) and 313 Flutter tests (4 new) pass. Not run in
      Floci: the main folder's services are shared.
227. **When a user redeems a voucher, only grant the role if the voucher
    is 100%; otherwise they should pay the remaining value, to be done
    later.** (2026-10-04)
    - Auth API: redeeming's conditional update also requires a full
      discount (or none stored). When it fails, the code is read
      (`Store.find`, a `GetItem`, now allowed to the voucher function),
      and one this email could otherwise redeem with a partial discount
      gets 402 `{"error", "discount"}`: no role, no use counted. Every
      other refusal is the same 404.
    - App: `PaymentRequiredException` (402, with the discount); the
      Request access sheet says "That code gives N% off. Paying the rest
      isn't available yet, so it can't let you in." Payment itself is
      left for later.
    - Specs: [Membership](membership.md), [Auth API](auth-api.md). 16
      VoucherTest (1 new) and 314 Flutter tests (1 new) pass. Stacked on
      #152.
228. **Make sure the log view is only viewable by admin users in OIDC
    mode.** (2026-10-04)
    - It already was (`RolesService.isAdmin`); now tested for every case:
      admin and root see it; signed out, no role, member, admin without
      `presence_user` and a failed roles check don't; a member's refresh
      remembered on the Log tab doesn't reopen it; losing the admin role
      (at the next roles check) or signing out removes it. Roles aren't
      re-checked on token renewal, as for the Admin screen.
    - Specs: [Log](log.md). 324 Flutter tests pass.
229. **Run the app on the attached Android USB device (create a script to
    do this).** (2026-10-04)
    - New [scripts/flutter-android.sh](../scripts/flutter-android.sh) and
      `devbox run android`: finds `adb`, picks the USB phone
      (`ANDROID_SERIAL` for several), and runs `scripts/flutter-run.sh -d
      <serial>`; clear errors for no phone, several, or an unauthorized
      one. Documented in the README and [Android](android.md).
    - Tested with a fake `adb` and `flutter` (one phone, one beside an
      emulator and a wireless device, several, unauthorized,
      `ANDROID_SERIAL`). Not run on a phone: none was attached (macOS saw
      no phone on USB).
230. **When the brightness setting changes, restart the camera view with
    the new setting.** (2026-10-05)
    - `CameraRig` still applies a new brightness live, then closes and
      reopens the open camera 0.8 s after the last change
      (`brightnessRestartDelay`), so dragging the slider restarts it once.
      Skipped while a camera is opening or switching (it opens with the
      current value).
    - Specs: [Settings](settings.md). 324 Flutter tests pass (the
      brightness test now checks the restart).

230. **When the grab button is pressed in the All cameras mode, generate a
    global capture event that makes all cameras take a grab, so the next
    S3 sync shows the current state of all cameras; in the single camera
    mode (default), only grab this camera.** (2026-10-04)
    - Clip with the All grid showing publishes a `capture_all` event
      (`AppEvent.captureAll`) and clips this camera with the new trigger
      `all` ("Capture all"). The event syncs to S3; each other device of
      the profile that fetches it from another device, under 5 minutes old,
      takes one clip of its own (`CameraRig.answerCaptureAll`), which
      syncs back to the asker's grid. Without the grid, Clip is unchanged.
    - Capture all requests count as grabs in the Monitoring timeline.
    - Specs: [Camera screen](camera.md#capture-all), [Navigation](navigation.md),
      [Events](events.md), [Recording and data formats](data-formats.md).
      New `capture_all_test.dart`; 330 Flutter tests pass.

230. **Cognito failures repeat in the log: if it fails, stop trying, and
    print a better error to debug it.** (2026-10-04)
    - The app: a failure to get credentials (`/api/auth/credentials` or
      Cognito) stops cloud sync. No pass runs, for new events or every
      15 s, until the Google ID token changes, the account sheet's new
      **Retry** button, or a profile link's reconnect. It's logged once,
      as `Presence: cloud sync failed, stopped until sign-in or retry:
      Cognito HTTP 502 from /api/auth/credentials: <error> (cause: …;
      request …)`, instead of two lines a pass.
    - The auth API: the 502 now carries `cause` (the AWS service, error
      code and status, or the exception type) and `requestId` (the Lambda
      request ID, also in its log line), still without AWS's message.
    - Specs: [Cloud sync](cloud-sync.md), [Log](log.md),
      [Profiles](profiles.md). ProfileTest (2 new) and 328 Flutter tests
      (4 new) pass.
231. **Make voucher have start and end validity dates and defaults to start
    and end of season.** (2026-10-05)
    - The auth API: vouchers have a `startsAt` beside `expiresAt`.
      `POST /api/auth/vouchers` takes an optional `startsAt` (before
      `expiresAt`, up to 366 days back; now when absent), stores and lists it, and
      redeeming before it gets the usual 404 (also in the conditional
      update). Vouchers stored without one start at their creation.
    - The app: the Admin form has **Valid from** and **Valid through**
      date pickers, defaulting to the current season's first and last days
      (`seasonStart`, `seasonEnd`), instead of a week from today. Cards
      show "valid from … · expires …" and "Not yet valid".
    - Specs: [Membership](membership.md), [Auth API](auth-api.md),
      [README](README.md). 17 VoucherTest (1 new) and 329 Flutter tests
      (1 new) pass.

231. **Allow production reads; allowlist frequent read-only commands
    (`/fewer-permission-prompts`).** (2026-10-05)
    - From the 50 latest transcripts: 24 read-only rules added to
      [.claude/settings.json](../.claude/settings.json), including the AWS
      reads (DynamoDB scan, Cognito Identity lookups, Lambda config,
      CloudWatch logs) the Cognito debugging needed.
    - Specs: [Dev environment](dev-environment.md).

231. **On the top of the log view add a health check panel, with the same
    checks as the settings view (API, AWS/S3, OIDC) and last update, run
    every 30 s; also show a clickable history of health checks as small
    bricks, red for any failed check, green when all pass.** (2026-10-05)
    - The Log tab opens with a **Health** card
      ([lib/system_health.dart](../presence_app/lib/system_health.dart),
      `HealthPanel`): the Settings health line, "Last update HH:MM:SS",
      and a row of bricks, one per check, oldest first: green when all
      passed, red when any is ❌ or ⚠️. Tapping a brick shows that check's
      time and the three statuses; tapping it again hides them.
    - The checks run when the tab opens and every 30 s while it's open:
      `RolesService.checkApi` asks `GET /api/auth/anonymous` again and
      updates the API status and the settings it reports (the execution
      mode stays the start check's). AWS shows the cloud sync's latest
      pass. The history (`HealthHistory`, the latest 120 checks) is in
      memory, so it outlasts closing the tab but not a restart.
    - Specs: [Log](log.md), [Settings screen](settings.md). 329 Flutter
      tests (1 new) pass.
    - Follow-up: the panel wasn't showing because this PR was unmerged
      and conflicted with `main`; rebased (only this log conflicted), 329
      tests pass, and merged.
232. **Make AWS access work in prod: events synced through S3 with the
    Cognito identity pool; verify the policy and how profile IDs are
    handled.** (2026-10-05)
    - Found: every `/api/auth/credentials` failed with `NotAuthorizedException:
      Logins don't match`. The profile's identity came from Google sign-in
      (`GetId`), and `GetOpenIdTokenForDeveloperIdentity` with only the
      profile ID can't add a login to it. Reproduced on the RC pool with a
      throwaway identity (deleted after).
    - Fixed: the API retries with the caller's Google ID token beside the
      profile ID, which links it once; a link code links it too.
    - Checked in prod: the pool (authenticated only, Google client and
      developer provider), the authenticated role (trust limited to the
      pool and `authenticated`; Get, Put and List only under
      `${cognito-identity.amazonaws.com:sub}/`), the bucket policy (TLS
      only) and CORS (the prod origin). No change needed.
    - Specs: [Profiles](profiles.md). ProfileBackendTest (2 new) and 71
      auth API tests pass.

234. **In the health check panel on the Log tab, also add the count of
     distinct devices from events.** (2026-10-05)
    - The panel shows **📱 Devices N** under the health line: the distinct
      device IDs of the user's events (`HealthPanel.devicesIn`, over
      `EventTimeline.ofUser`), local and synced, with events not saved yet
      counted as this device. Updates live.
    - Specs: [Log](log.md). 331 Flutter tests (2 new) pass.

## 2026-10-05

233. **Reloads ask to sign in again: check whether already signed in and
     don't prompt if so.** On web, a reload restored the remembered session
     but still ran Google's quiet check (`attemptLightweightAuthentication`),
     which starts the FedCM prompt.
    - Now, when a still-valid session is restored, the app skips that check
      at launch and runs it only five minutes before the ID token expires
      (`SavedSession.refreshIn`), to refresh the token. Every sign-in
      schedules the next refresh; sign-out cancels it. Android and iOS are
      unchanged.
    - Specs: [Sign-in](sign-in.md). session_test (1 new) and all 329 app
      tests pass.

233. **Show the profile name and all the profile's device IDs, collected
    from events, on the popup the user icon opens.** (2026-10-05)
    - The account sheet shows the profile ID (the profile's only name)
      and every device ID on the signed-in user's events, this device
      first and labelled, the rest sorted; the list updates live.
    - Specs: [Sign-in](sign-in.md). 332 Flutter tests (3 new) pass.

235. **Cognito still not working; the logs are still insufficient.**
     (2026-10-05) The log showed `Cognito HTTP 502 from
     /api/auth/credentials: the profile service failed (cause:
     CognitoIdentity UnknownOperationException (HTTP 400); request …)`.
    - Found: the requests ran on the local stack. The auth API's Lambda
      runs inside Floci, which received `cognito-identity GetId` and
      doesn't implement Cognito Identity. Production's profile function
      logged no failures in that hour.
    - Logs: the API's `cause` now names the operation that failed
      (`CognitoIdentity GetId: UnknownOperationException (HTTP 400)`), and
      an `UnknownOperationException` adds that the endpoint doesn't
      implement it (a local AWS emulator?). The function's log line
      carries the same cause.
    - Not fixed: cloud sync on the local stack needs Cognito Identity,
      which Floci lacks; recorded under [Profiles](profiles.md#known-limitations).
    - Specs: [Profiles](profiles.md), [Log](log.md). 73 auth API tests
      (1 new) pass.
236. **Sign-in failed on Android: check the reason, make sure application
    logs are readable and check for Android errors.** (2026-10-05)
    - Found: Play services' sign-in flow failed with code 28473, after the
      account was picked. The app's signing key matches the Android
      client's registered debug-key SHA-1. The app's own error was lost:
      sign-in errors were shown but never logged, and the phone's 256 KB
      log buffer held only minutes.
    - Sign-in errors are now logged in full (code, description, details).
      New `devbox run android-log`
      ([scripts/android-log.sh](../scripts/android-log.sh)): a 16 MB
      buffer, and only the app's lines plus Google sign-in and crash
      lines. Phone lookup shared in `scripts/android-device.sh`.
    - With the new log: `[28473] Caller could not be verified`, both times
      from an account sheet answered long after it opened (17 min, then
      3 h 45 min; Play services' caller-verification token had expired).
      A fresh sheet works. That failure also made the app call sign-in
      "unavailable" (hiding the button) until a restart; now only a
      library that can't start does.
    - Also seen: the debug build starts slowly enough that the launch
      check of the auth API timed out (5 s) again.
    - Specs: [Android](android.md), [Sign-in](sign-in.md), [Log](log.md).
      330 Flutter tests pass (1 new).
237. **Verify profiles: the same account on two devices must find and use
    the same profile; no profile (null) while nobody is signed in, and no
    sync to S3 then; at sign-in, events get the profile and sync.**
    (2026-10-05)
    - Found: the server already found the account's profile by its
      subject, but the app made a profile per device at its first start
      and kept the last account's after sign-out, and events belonged to
      the Google account (`userId`), not the profile. So linked accounts
      didn't share events, and signed-out events went to the account.
    - Changed: no profile until a sign-in; `RolesService.profile` is the
      API's answer for the signed-in account (null signed out, in DEV and
      until the answer; another account drops it at once), not stored.
      The app no longer makes or sends profile IDs (`ProfileId` and its
      store removed). Every event gets `profileId`; once the profile
      arrives, the device's events without one become its
      (`Persistence.claimForProfile`). Cloud sync runs only with a profile,
      uploads its events and gives fetched ones its ID. The Events count,
      the All grid, the health panel's device count and the account
      sheet's devices go by profile. Settings shows *none until signed
      in*.
    - Specs: [Profiles](profiles.md), [Devices, users and
      places](devices-users-places.md), [Cloud sync](cloud-sync.md),
      [Events](events.md), [Recording and data formats](data-formats.md),
      [Settings screen](settings.md), [Auth API](auth-api.md),
      [Sign-in](sign-in.md), [Camera screen](camera.md), [Log](log.md),
      [README](README.md). 346 Flutter tests (5 new) pass.
238. **On the events page, show every device's events by default; let
     users check Only this device otherwise, and re-filter the map and the
     events when it changes.**
    - Was: **Only this device** was checked at launch, and it filtered only
      the events list; the subjects map always showed every device.
    - Changed: the chip starts unchecked (`ValueNotifier(false)` in the
      app, `MonitoringView` and `EventTimeline`). `SubjectsMap` takes the
      device ID and the chip and keeps only this device's events while
      it's checked (`EventTimeline.ofDevices`); toggling it redraws the
      dots and fits the map to them again (`_SightingsMap.fitKey`).
    - Specs: [Events](events.md), [Monitoring](monitoring.md),
      [Subjects](subjects.md), [Navigation](navigation.md). 348 Flutter
      tests (1 new) pass.
239. **On Android the API health check still shows ❌: check why in the
    app logs, and make health checks print somewhere findable.**
    (2026-10-05)
    - Found: the start check timed out (5 s) on the phone's debug build,
      and the request reached the API 4 s later; nothing checked again
      unless the Log tab was open, so ❌ stayed.
    - Now an unanswered start check is retried (5 s, 15 s, 30 s, then
      every minute) until the API answers; later checks wait 15 s. Every
      check is logged with its duration (`Presence: auth API …`), in the
      Log tab and in logcat (`devbox run android-log`).
    - Specs: [Execution mode](execution-mode.md), [Log](log.md). 344
      Flutter tests pass (1 new).
240. **Make the Settings map open on the detected place, only as a default
     when nothing is set; users can move it elsewhere.** The map used to
     follow only device readings that came after it was ready, so a saved
     location that loaded late, or a reading that came before the map was
     ready, left it on the whole world. And a reading that arrived just
     after a drag pulled the map back. Now, until the user moves the map, it
     follows the location in force: the saved one once it loads, then the
     device's reading. A reading that came before the map was ready is
     applied when it's ready. Once the user drags the map it stays put, and
     only My location makes it follow the device again. Updated
     [Device location and battery](device-location.md). 3 new widget tests
     pass, and so do the existing location tests.
241. **Improve the health checks on the Log tab: a card per check, the
    devices as a number in a pill, all aligned, and the timeline with
    proper times and scrolling.** (2026-10-05)
    - The panel is now a card per check (Auth API, AWS, OIDC) with its
      status in a colored pill (OK, Failed, Mismatch, Checking, Syncing,
      Off) and what it means under the name, plus a Devices card with the
      count in a pill. Four across from 720 dp, two by two below, each
      row's cards the same width and height; under 200 dp the pill goes
      under the name.
    - The history of bricks became a timeline card: a row per check, a
      colored cell per run, the newest on the right and scrolled to,
      sideways scrolling, and the time (HH:MM) under the first run of
      every 2 minutes. Tapping a run still shows its details.
    - Checked by rendering the panel at 360 and 1100 dp.
    - Specs: [Log](log.md). 350 Flutter tests (3 new) pass.
242. **When a user logs in, restore all of the device's settings. Save
     them all on S3, per profile per device.**
    - Was: the settings record (`devices/<deviceId>/settings.json` in the
      profile's folder) held the Settings values only, not the location
      set on the map, and the newer `updatedAt` always won: signing in to
      profile B on a device last used, and changed later, by profile A kept
      A's settings and wrote them over B's record.
    - Changed: the record is `{deviceId, profileId, updatedAt, config,
      location}`. Setting the location on the map (or going back to My
      location) is a settings change; device readings aren't. At the
      first pass for a profile (start or sign-in), the profile's record
      for this device wins when it's newer **or when the local settings
      are another profile's**; then they're claimed for the profile
      (`DeviceSettings.claimSettings`) and uploaded if different. Its map
      location is restored (`LocationController.applyRemote`). A
      reinstall or cleared storage still makes a new device ID, whose
      record starts from the defaults.
    - Specs: [Configuration](configuration.md), [Cloud
      sync](cloud-sync.md), [Recording and data formats](data-formats.md),
      [Device location and battery](device-location.md),
      [Storage](storage.md). 352 Flutter tests (4 new) pass.
243. **On the timeline of health checks, make it a single block per check:
     red if any fails, green if all pass.** (2026-10-05)
     - Was: a column per run with a colored cell per check (API, AWS, OIDC)
       and their names on the left.
     - Changed: each run is one block (`health-block-<i>`), red (the error
       color) when any check failed (❌ or ⚠️, `HealthCheck.failed`) and
       green otherwise; the names column is gone. Tapping a run still shows
       the three statuses.
     - Specs: [Log](log.md). 359 Flutter tests pass.
244. **Add an x beside each subject and tag label to delete that label from
     the event, and update the app's state so the subjects and tags are
     counted right everywhere.**
    - Each subject name and object tag on a clip's card has a small x
      (tooltip "Remove Rex from this event"). A subject's x removes every
      tag of that name on the clip (`ClipAnnotations.removeName`; pending
      suggestions stay) and frames no entry uses any more. An object tag's
      x removes that label (`ClipAnnotations.removeObject`). Removal is
      immediate, with no confirmation or undo.
    - Everything that counts subjects and tags is already worked out from
      each clip's annotations and listens to them, so one change updates
      it all: the card, the subjects map's dots and names, a subject's
      screen, the Events search and its matching / all count. The event is
      saved and queued for cloud sync like any tag edit.
    - Specs: [Subjects](subjects.md), [Subject
      recognition](recognition.md), [Clips](clips.md), [Events](events.md).
      363 Flutter tests (4 new, `label_remove_test.dart`) pass.
245. **Make the health check period 15 s in DEV mode and 60 s in standard
     (RBAC) mode.** (2026-10-05)
     - Was: the Log tab's health panel checked every 30 s in both modes.
     - Changed: `HealthPanel.intervalFor` picks 15 s in DEV and 60 s in
       RBAC from `RolesService.mode` (the build's mode before the start
       check), read again before each run, so the period follows the mode.
       The timeline's header says "every 15 s" or "every 1 min". The 120
       runs kept now span 30 min in DEV and 2 h in RBAC.
     - Specs: [Log](log.md), [Settings screen](settings.md),
       [README](README.md). 361 Flutter tests pass (2 new).
246. **If the health check fails, show an icon warning pill on the camera
     screen as well.**
    - Was: a failed health check showed only in Settings' health line and
      the Log tab's health panel.
    - Changed: over the camera, first among the status pills, a pill with
      only a warning icon (error color) while any check fails (❌, or ⚠️);
      its tooltip names the failed checks, and tapping it opens the Log
      tab's health panel (admins) or Settings. `StatusPill`'s label is
      now optional.
    - Specs: [Navigation](navigation.md), [Settings screen](settings.md).
      361 Flutter tests (2 new) pass.
247. **Add an "about" navigation icon that explains what this app is, made
     with love by prodbytes, links, a call to action to support it by
     becoming a member, etc. Make it always visible.**
    - Added: an About icon (`info_outline`) in the app bar, shown signed
      out, signed in without access, with access and in DEV. It opens an
      About screen: what Presence does, the version, "Made with ♥ by
      prodbytes", a support card (sign in, then Become a member, which
      opens Request access; members are thanked), links (the web app,
      the source, prodbytes, the license) and the install command.
    - `url_launcher` is back, for the links; one that can't open is
      copied.
    - Specs: [About](about.md) (new), [Navigation](navigation.md).
      364 Flutter tests (5 new) pass.
248. **The prodbytes URL is https://prodbytes.substack.com.**
    - Changed: About's prodbytes link opens `https://prodbytes.substack.com`
      (was `https://github.com/prodbytes`).
    - Specs: [About](about.md).
249. **Ensure that on Android the device keeps capturing even if untouched
     for a long time: prevent the camera and device from sleeping to the
     point the app stops working; turning only the screen off to save
     battery is fine.** (2026-10-05)
     - Found on the S40: under Google's sign-in chooser at launch, Android
       refused the camera ("can't use the camera from an idle UID"), as it
       does with the screen off; a running camera taken away was closed
       without telling Dart, so capture stopped silently; and with the
       screen off, the undrawn preview could stall the recording.
     - Changed: a `CaptureService` foreground service (camera, microphone)
       with a partial wake lock and a Wi-Fi lock, started when the app is
       shown; the preview leaves the capture request while the app isn't
       shown; a lost camera is reported (`CameraSource.lost`) and reopened
       every 10 s until it opens; the app asks once to skip battery
       optimization.
     - Verified on the S40: the camera kept recording with the screen asleep
       for over a minute. Specs: [Android](android.md). 361 Flutter tests
       pass (2 new).
250. **When events are synced, update them on screen, so a tag removed on
     one device stops showing on the others at the next sync. Check
     whether it already works that way, or make it so.**
    - Checked: it didn't. The fetch only downloaded events the device
      didn't have and never overwrote local ones, so another device's
      change to an event (a tag added, renamed or removed) never reached
      a device that already had it. Also, the sync runs every 15 s, not
      every 5 minutes; events older than yesterday are only listed in
      the hourly full pass.
    - Changed: the listing now reads each event's ETag (the MD5 of its
      bytes for this bucket, `S3Bucket.listETags`), and the `synced`
      store keeps the ETag of each event as this device last uploaded or
      downloaded it (`etag:<key>`). An event whose ETag differs comes down
      again (`RemoteRecords.updated`), unless the device has its own
      change not uploaded yet, which then goes up over it. The app
      replaces that clip's tags, suggestions, object tags and frames in
      the event on screen (`Persistence.updateFromRemote`,
      `ClipAnnotations.replaceWith`) and saves it, so the card, the
      subjects map, a subject's screen and the Events search and count
      update at once. Then that version counts as synced, so it isn't
      uploaded back.
    - Specs: [Cloud sync](cloud-sync.md), [Subjects](subjects.md),
      [Storage](storage.md). 365 Flutter tests (6 new) pass.
251. **Verify that a grab event is triggered, captured, recognized and
     synced when the app loads and every 3 hours. Make that interval
     configurable and show a countdown in Settings.** (2026-10-05)
    - Verified: a new end-to-end test runs the whole app, signed in and
      syncing, with recognition on fake models. The startup grab and the
      one 3 h later are each triggered, captured, recognized (object tags)
      and uploaded with their recording and thumbnail; none comes a minute
      early. To let the test use fake models, `PresenceApp` now takes an
      optional `recognizer` factory.
    - Changed: the default interval is **3 h** (was 4 h). It was already
      configurable (30 min to 24 h); devices that saved their settings
      before keep what they saved.
    - Added: under the **One clip every** slider, a countdown that updates
      every second: "Startup clip: once the camera is ready", then "Next
      clip in 2 h 59 min 58 s", or "Next clip: due, once a camera is open";
      hidden while scheduled clips are off.
    - Specs: [Scheduled clips](scheduled-clips.md),
      [Settings](settings.md), [Configuration](configuration.md),
      [Camera](camera.md). 362 Flutter tests (3 new) pass.
252. **Add to CLAUDE.md: "do a barrel roll" is to run a complete cycle of
     commit changes, rebuild, run tests, merge PRs, cut RC and GA releases,
     deploy locally starting the dev servers, and redeploy and restart on
     the Android phone connected by USB.**
    - Added: a "Do a barrel roll" section to [CLAUDE.md](../CLAUDE.md)
      listing those steps in order, with the commands for each. No app
      change; no feature spec changes.
253. **Make the HTML page's title Presence, and every reference to the app
     too, not presence_app (seen when the URL was dragged).** (2026-10-05)
     - Was: the web page's title, `apple-mobile-web-app-title` and the
       manifest's `name` and `short_name` were `presence_app`, and the
       description was Flutter's "A new Flutter project."; the Linux window
       and iOS `CFBundleName` said `presence_app` too.
     - Changed: all of them say Presence, and the web description says what
       the app does. The Dart package, the Linux binary and its application
       ID keep `presence_app` (the install script runs that binary).
     - Specs: [App icon](app-icon.md) (a new Name section),
       [README](README.md). Verified in a `flutter build web` output.
254. **In the events monitoring view, replace the "Only this device"
     checkmark with a dropdown with a checkbox per line: the first line
     always this device, in bold; all checked by default; let users check
     or uncheck all or each one; always refresh the map and events list
     accordingly.** (2026-10-05)
     - Was: an **Only this device** filter chip (`ThisDeviceOnly`).
     - Now: a **devices dropdown** (`DeviceFilter`): a chip ("All devices",
       or "1 of 2 devices") opening a menu with a checkbox per device with
       events, **This device** first in bold, then the others by ID, and an
       **All devices** line that checks them all, or unchecks them all when
       all are checked. The filter keeps the unchecked devices
       (`hiddenDevices`), so every device, including ones whose events
       arrive later, is checked by default. The map, the events list and the
       count refilter on every change; opening an event of an unchecked
       device checks them all again.
     - Specs: [Events](events.md), [Monitoring](monitoring.md),
       [Subjects](subjects.md), [Navigation](navigation.md).
255. **The Android app on the USB phone seems to have crashed: no events
     from it all day. Keep the app alive even when the phone is
     unattended, log messages so they can be retrieved for debugging, check
     why the last run failed, and restart it.** (2026-10-05)
     - Found: nothing brought the app back once its process died (a
       crash, a kill, Back, a reboot), and a camera that stopped sending
       frames without an error went unnoticed. The app's messages lived
       only in memory and in logcat, which the phone overwrites within
       hours, so the last run left nothing to read.
     - Changed: `KeepAlive` reopens the app (a watchdog alarm every 15 min,
       10 s after a crash, when Android restarts the sticky capture
       service, and at boot); a camera without frames for 60 s is reopened;
       `FileLog` writes every Dart and native message to daily files on the
       phone, and saves the app's logcat at each start;
       `devbox run android-pull` fetches them with the phone's status and
       crash records.
     - Why the last run failed: at 09:22 its process died while it ran as a
       foreground service, right after recognition on a clip (30 frames,
       50 s, the main thread skipping frames), with no crash or native crash
       on record, while the 3 GB phone was killing idle apps for memory:
       most likely the low-memory killer. Nothing reopened it, and nobody
       answered Google's account chooser it opened under, so it ran signed
       out (no sync) before that too.
     - Verified on the S40: a forced crash was logged with its stack and the
       app came back by itself within 18 s, camera open.
     - Specs: [Android](android.md). 385 Flutter tests pass (2 new).
256. **Add a pause/play button to the camera view, to let users shut off
     the camera if needed; then: fold it into the All button, with three
     states, One (this camera), All and None.** (2026-10-05)
     - Added: the All button is now the view button, showing what the
       Camera tab shows and cycling One → All → None → One. None switches
       the camera off: it's closed, nothing is recorded and no clips are
       taken; the view says "Camera off" with Turn on, the readiness pill
       says Off, and Flip and Clip hide. None is the `camera.paused`
       setting, saved with the device's settings, so a restart (or the
       Android watchdog) keeps the camera off.
     - First built as a separate Pause / Play button (in the bottom row it
       overflowed a 320 dp phone by 63 px, so it went to the camera's top
       right), then replaced by the third state, as asked.
     - Specs: [Camera screen](camera.md), [Navigation](navigation.md),
       [Configuration](configuration.md), [README](README.md). 387 Flutter
       tests pass (4 new).
257. **Do a barrel roll, and include checking the live updated version as
     part of it: confirm it's updated live or report the failure.**
    - Added: a step 5 to the "Do a barrel roll" section of
      [CLAUDE.md](../CLAUDE.md): after the RC and GA tags are pushed, wait
      for the Deploy and Deploy RC runs, then check that
      `/app/version.json` on https://presence.nu01.com and
      https://rc.presence.nu01.com reports the new version; report it
      live, or the failure. Local deploy and the Android redeploy are now
      steps 6 and 7. No app change; no feature spec changes.
258. **Review the specs after merging #184–#187.**
     (2026-10-05)
     - Fixed: the [README](README.md) index's Camera screen entry now names
       the One / All / None view button, and its Android entry the
       keep-alive and on-phone log files; [Camera](camera.md) lists
       `camera_pause_test.dart`; entry 254 matches the log's format.
     - Found and left as history: older duplicate or out-of-order numbers
       in this log (39, 230, 231, 233, 234) and four links in old entries
       to paths that no longer exist. Every feature spec is indexed and
       its claims spot-checked against the code match.
259. **Make sure the infra code has a Route 53 health check for the top
     level domain and a specific path /health that checks the required
     services and dependencies, with an argument of emails for
     notifications, default julio+health@nu01.com.** (2026-10-05)
     - Added: `GET /health` (`HealthFunction`, `presence.auth.HealthHandler`,
       public). It checks the settings, the six tables, the user-data
       bucket, the identity pool and Google's signing keys, in parallel
       within 1.5 s. It answers 200 `"status":"ok"` or 503 with each
       check's ok/fail, and reuses a result for 20 s. CloudFront routes
       `/health` to the API, uncached.
     - Added to `site.yaml`: an `HTTPS_STR_MATCH` Route 53 health check of
       `https://<domain>/health` (30 s, three regions), an alarm on
       `HealthCheckStatus`, and an SNS topic with one email subscription
       per address in the new `HealthNotificationEmails` parameter
       (default julio+health@nu01.com, via `Fn::ForEach`).
       `scripts/deploy.sh` passes it from `PRESENCE_HEALTH_EMAILS`
       (environment, `.env` or the workflows' repository variable),
       deploys with `CAPABILITY_AUTO_EXPAND`, and smoke-tests `/health`.
       Both GitHub deploy roles got the needed permissions; that stack
       must be redeployed by hand before the next tag deploy.
     - Specs: [Health check](health-check.md) (new),
       [Production deploy](deploy.md), [Auth API](auth-api.md),
       [README](README.md). 77 Java tests pass (4 new).
260. **Go ahead with the performance plan, starting with running a release
     build on the phone; do a barrel roll when done.** (2026-10-05)
     - Measured on the S40: the debug build that `flutter run` installs
       took 384 MB (PSS) against 173 MB for the release build of the same
       code; at rest with the screen off, the release app used ~42% of one
       core, mostly the camera pipeline (motion reader 9%, codecs 9%, audio
       7%), with Dart nearly idle (~0.5%).
     - Found: after `flutter run` installed a release build, the app
       didn't start: Google's account chooser was still on top of the
       app's task, so Android brought that back instead of starting the
       app.
     - Added: `devbox run android-release` (`scripts/android-install.sh`):
       builds a release APK, installs it, starts it in a fresh task and
       checks it runs; the barrel roll redeploys the phone with it. The
       watchdog also opens the app in a fresh task, and the app opens
       after an update (`MY_PACKAGE_REPLACED`) when it wasn't stopped.
     - Specs: [Android](android.md). The recognition, sync and camera
       pipeline changes of the same plan are their own requests.
261. **Make cloud sync light enough for a very old Android phone running
     24/7 (MT6739, 3 GB RAM, often under 100 MB free): no UI stalls, no
     memory spikes.** (2026-10-05)
     - Uploads only what changed: `Persistence.changes` now names the
       saved events; an ordinary 15 s pass reads just those and their
       clips (`EventStore.getEvent`, `clipsOfEvent`). A reconciliation of
       every stored event runs on the first pass, with each hourly full
       fetch, and after a null notification, letting frames through every
       20 records. The `synced` store stays in memory between
       reconciliations. The fetch reads only event and clip IDs, and a
       stored event only when its ETag differs.
     - Recordings upload streamed from storage with `UNSIGNED-PAYLOAD`
       (`S3Bucket.putStream`, `MediaStore.read`), not read whole nor
       hashed. A restore stores each recording as it's downloaded and
       hands events over in batches of 25 (`RemoteRecords.media` and
       `importRemote`'s `media` are gone).
     - Retention prunes the deleted events' and clips' `synced` and
       `etag:` entries. `updateFromRemote` reads events by ID.
     - Failed passes back off (15 s doubling to 4 min), with the stack
       logged once per streak; the status notifies only on a change.
       Large S3 listing pages are parsed on another isolate.
     - S3 layout and JSON formats unchanged.
     - Specs: [Cloud sync](cloud-sync.md), [Storage](storage.md),
       [Event retention](event-retention.md). 397 Flutter tests pass (8
       new).

262. **Implement low-risk performance fixes in the Android camera pipeline
     (DOOGEE S40: the app used ~42% of one core with the screen off).**
     (2026-10-05)
     - Motion: the motion `ImageReader` runs on the camera thread (one
       thread fewer); frames between the ~5/s that are used are released
       with a single acquire and no other work. Same 64×48 luma at ~5/s.
     - Audio: 16 kHz mono AAC at 32 kbps, read 100 ms at a time (was
       44.1 kHz, 64 kbps, ~40 ms reads), falling back to 44.1 kHz if the
       microphone or encoder refuses. Timestamps already follow the rate.
     - Codec waits: 100 ms idle timeouts (were 10 ms) for encoder output
       and audio input; the drain loops now also exit cleanly when a codec
       is stopped or fails.
     - Video: 1.5 Mbps (was 2.5), VBR where the encoder supports it.
     - `SampleRing` prunes only when a video keyframe arrives, without the
       per-sample sequence scan and boxed minimum.
     - `close()` returns at once and tears down on the camera thread,
       joining the encoder threads before the codecs are stopped; its
       future still completes when the camera device has closed.
     - Thumbnails decode straight to thumbnail size (Android 8.1+), scale
       before rotating, and recycle their bitmaps.
     - Not done: a smaller preview buffer (it's off with the screen off,
       and on LEGACY camera HALs the camera still captures at the largest
       output size); a 5 fps motion stream via a repeating burst (riskier
       on LEGACY HALs).
     - Specs: [Android](android.md).
263. **Make recognition much cheaper on a slow Android phone (DOOGEE S40:
     a 15 s clip took ~64 s, the app stuttered and was killed for memory
     right after) without changing what it recognizes: models in one
     worker isolate, cheaper frames, a memory gate with backpressure, and
     less work per frame.** (2026-10-05)
     - Worker: on Android one long-lived isolate (`vision_worker.dart`,
       `WorkerVision`) owns the four models, loads them (mapped from files
       in `files/models/`, since `tflite_flutter` never frees a model
       loaded from bytes), builds the anchors, preprocesses, runs and
       decodes; outputs are read in place, not copied (EfficientDet's
       7 MB of scores per frame). Frames go in as transferable RGBA, only
       the analysis comes back. 2 interpreter threads (was 4). Freed after
       60 s idle. `Vision` moved to `vision.dart`, with `release()`; web
       keeps `VisionModels` on its own thread.
     - Frames: new `keyframesAt` (`presence/cameras`) returns the keyframe
       nearest each time, each once, decoded alone and scaled while
       decoding (`getScaledFrameAtTime`), turned after, as raw RGBA; JPEGs
       only on demand (`encodeJpeg`). `framesAt` is gone from the channel.
       Sampling every 1 s (was 0.5 s) at 640 px (was 960), 3 per call
       (was 8).
     - Memory: `memoryStatus` on `presence/device`; while it's tight
       (low, or under threshold + 64 MB) a new clip waits 30 s at a time
       (up to 10), Auto says the phone is low on memory (new outcome
       `deferred`), and the models are freed. Only the latest 3 new clips
       wait; older ones are skipped.
     - Less work: only detections of sorts some reference is (people /
       pets) are embedded, the best 3 per frame.
     - Tests: frame times in `recognition_test.dart` follow the 1 s
       spacing; new tests for the detection cap, kinds, queue cap, memory
       gate, the worker isolate and the Android sampler. The Android
       integration test and its fixtures (`-g 30`) follow keyframes, not
       rerun. 401 Flutter tests pass.
     - Specs: [Subject recognition](recognition.md), [Android](android.md),
       [Platforms](platforms.md), [Data formats](data-formats.md).
264. **Barrel roll fix: `scripts/android-install.sh` hung on a locked phone.**
     (2026-10-06)
     - Found during the barrel roll: `am start -W` waits for the app's
       screen to be drawn, which never happens behind the S40's PIN lock,
       so the script never reached its check, though the app had started.
     - Changed: it starts the app without `-W` and then checks the process,
       as before. Specs: none changed ([Android](android.md) already says
       it starts the app and checks it runs).
265. **A simpler UI: no title, no About screen, Log tab on demand.**
     (2026-10-06)
     - Asked: remove the title; replace the About screen with a paragraph
       in the profile (account) sheet, ending with a simple message and a
       link to the repo, less on the nose; show the Log tab by default
       only in DEV, and elsewhere hide it with a setting to show it.
     - Changed: the app bar has no "Presence" title (DEV keeps its "dev"
       label). The About button and screen are gone, with the membership
       pitch, "made with ♥" and the links list; the account sheet ends with
       `AboutParagraph`: what Presence is, and "Presence X.Y.Z is open
       source:" with a link to `github.com/prodbytes/presence`. Settings
       has a **Log** section for admins with **Show the Log tab**, stored
       as `log: {show}` and, until flipped, on in DEV and off in RBAC.
     - Tests: `about_test.dart` rewritten; `roles_test.dart`'s Log tab
       tests turn the switch on (and off); `config_test.dart` covers the
       default; `widget_test.dart` expects no title. 409 Flutter tests
       pass; `flutter analyze` and `flutter build web` are clean.
     - Specs: [About](about.md), [Navigation](navigation.md),
       [Log](log.md), [Settings](settings.md), [Sign-in](sign-in.md),
       [Execution mode](execution-mode.md), [README](README.md).
266. **Expose the deployed version from the auth module.** (2026-10-06)
     - Asked: a way, perhaps in the auth module, to see when a version is
       published.
     - Changed: the auth API's public `GET /health` adds `"version":
       "X.Y.Z"`, from the stack's new `Version` parameter, which
       `scripts/deploy.sh` sets from the tag; the deploy's smoke test now
       also requires `/health` to report the release it deployed. Check
       with `curl https://rc.presence.nu01.com/health`.
     - Tests: `HealthTest.reportsTheDeployedVersion` (passing and
       failing); all 78 auth API tests pass; `sam validate --lint` passes.
     - Specs: [Health check](health-check.md), [Deploy](deploy.md).
267. **Android: restarts sign the same Google account back in silently.**
     (2026-10-06)
     - Asked: after the app restarts on the unattended phone (force-stop,
       crash, watchdog), Google sign-in showed "Choose an account for
       Presence", because two accounts on the phone had authorized the app
       and Credential Manager only auto-selects with one. A restart, and
       the hourly token refresh, must sign the same account back in with
       no UI while it hasn't signed out.
     - Changed: on Android, each sign-in remembers the account's email
       (native shared preferences); at launch and at each token refresh,
       `GoogleAuthService` first asks the new native
       `GoogleSilentSignIn` (Play services' `silentSignIn` with
       `setAccountName`, on `presence/device`) for that account's fresh ID
       token, and falls back to `attemptLightweightAuthentication` when it
       fails. Sign-out forgets the account. The app now depends on
       `play-services-auth` 21.6.0 directly. Web and iOS are unchanged.
     - Tests: `silent_sign_in_test.dart` (remembered account → silent,
       no quiet check; none or failed → quiet check, and the sign-in is
       remembered; sign-out forgets; refresh silently, same token retried
       later; the channel); `flutter analyze` clean, the full Flutter
       suite passes, `flutter build apk --release` builds. Not yet tried
       on the phone.
     - Specs: [Sign-in](sign-in.md), [Android](android.md).
268. **Reopen the camera picked with Flip after a restart.** (2026-10-06)
     - Asked: the unattended phone was flipped to its other camera to
       watch the cat, but a restart opened the default (back) camera
       again; remember the camera chosen with Flip and reopen it at
       launch, on every platform, falling back to the default if it's
       gone.
     - Changed: Flip stores the camera in this device's settings
       (`camera.chosen: {id, label, facing}` in `CameraConfig`; settings
       are per device, also in the cloud's `devices/<deviceId>/`).
       `CameraRig.load` opens it (`CameraRig.startCamera`: by ID, else
       label and facing, else facing; otherwise the default camera), and
       switches to it if the settings arrive after the camera opened. The
       app waits for the saved settings (at most 5 s) before opening the
       cameras, so a restart goes straight to the remembered camera.
     - Tests: `camera_choice_test.dart` (flip then relaunch on the same
       storage reopens it, missing falls back to the default, ID change,
       facing fallback, late settings, JSON); `widget_test.dart` gives its
       apps in-memory storage. 418 Flutter tests pass; `flutter analyze`
       is clean.
     - Specs: [Navigation](navigation.md), [Configuration](configuration.md).
269. **A new device shows every device within seconds: recordings come
     down after their events.** (2026-10-06)
     - Asked: signed in on the website (a new browser), the Camera tab's
       All grid and the account sheet showed only one device of the
       profile's three. The first fetch downloaded every clip's recording
       (about 6 MB each, 756 MB for the profile) before handing each batch
       of 25 events over, so nothing showed for minutes, and a failure
       retried the same batch forever.
     - Changed: `CloudSync` fetches and hands over events, clip records,
       thumbnails and tagged frames for all missing events first, and only
       notes each recording as pending (`fetch:` entries in the `synced`
       store) and as synced (so it's never uploaded back). Android and
       desktop download the pending recordings in the background after
       each pass, newest first, skipping failures until the next full
       fetch (`prefetchRecordings`); the web doesn't. Playing a clip whose
       recording isn't stored downloads it through the session
       (`CloudSync.fetchRecording`, via `Persistence.fetchMissingMedia`),
       with a spinner in the player meanwhile; "Couldn't load this clip"
       if it can't. `EventStore.unmarkSynced` added; `isSyncedKeyOf`
       recognizes `fetch:` entries.
     - Tests: `cloud_sync_test.dart` (metadata before any recording,
       then recordings newest first and synced; a failing recording
       doesn't hold up delivery or passes, and the next full fetch gets
       it; no prefetch with it off, `fetchRecording` on demand) and
       `persistence_test.dart` (a cloud clip whose recording failed to
       come down is downloaded when played). 413 Flutter tests pass;
       `flutter analyze` and `flutter build web` are clean.
     - Specs: [Cloud sync](cloud-sync.md), [Camera](camera.md#all-devices),
       [Event retention](event-retention.md).
270. **Android: a failed silent sign-in retries quietly instead of asking.**
     (2026-10-06)
     - Asked: the phone asked to sign in again; only ask when the tokens
       are expired and really needed.
     - Found: the app hadn't restarted. At an hourly refresh (13:52) Play
       services' silent sign-in failed once with status 8
       (`INTERNAL_ERROR`), and the code fell back to Credential Manager's
       quiet check, which showed the account chooser; nobody answered it,
       the token expired and cloud sync stopped at 14:43.
     - Changed: the native channel returns the failure's status code.
       `SIGN_IN_REQUIRED` (4) throws `SilentSignInRequired` and is the only
       case that still asks Google's check; any other failure, at launch or
       at a refresh, is retried quietly in 1, 2, 4, 8 and then every 15
       minutes (`GoogleAuthService.retryUnit`), keeping the session.
     - Tests: `silent_sign_in_test.dart` (a launch failure retried without
       the chooser; a refresh failure kept and retried; SIGN_IN_REQUIRED
       asks Google's check; the channel's failure codes). 434 Flutter tests
       pass. On the phone: installed, force-stopped and relaunched, it
       signed in silently. Specs: [Sign-in](sign-in.md).
271. **Different icons on the RC site.** (2026-10-06)
     - Asked: make the favicons different on RC and in prod, with a huge
       RC tag, so the browser tab tells them apart.
     - Changed: new masters `icon_rc.svg` / `icon_rc_maskable.svg` (a
       huge dark "RC" on Gruvbox red), rendered into
       `presence_app/web_rc/` (favicon and the manifest's icons);
       `scripts/deploy.sh` copies them over the build for `STAGE=rc`
       only. Specs: [App icon](app-icon.md), [Production deploy](deploy.md).
272. **Event flags: a yellow "unidentified" flag, with Identify.**
     (2026-10-06)
     - Asked: let events have flags besides the detections; any event with
       a person or a pet (pets only) that isn't recognized gets a yellow
       flag and an ask to identify them, so every person and pet gets
       identified.
     - Changed: `EventFlag` (new `lib/event_flags.dart`) and
       `AppEvent.flags`, worked out from the event's data, never stored
       (the event JSON is unchanged). A clip is **unidentified** while it
       has fewer subjects named (tagged, recognized or a confirmed
       suggestion) than sorts seen in its object tags: people (`human`)
       and pets (`cat`, `dog`; not other animals). Its card shows a
       yellow flag pill ("Unidentified person · Identify", tooltip
       "Unidentified person/pet — identify") under its object tags;
       tapping it opens the player paused where they were first seen,
       with a hint to click them and name them (or Auto). Naming them
       clears the flag. The Events search matches "unidentified".
     - Tests: `event_flags_test.dart` (derivation: person, pet, other
       animals and objects, everyone named, person and pet, suggestions,
       tagging and untagging, search; the card's flag, Identify opening
       the player with the hint, no Identify without a recording, 320 dp
       and wide). 448 Flutter tests pass; `flutter analyze` and
       `flutter build web` are clean.
     - Specs: [Event flags](event-flags.md) (new), [Events](events.md),
       [Subjects](subjects.md), [Subject recognition](recognition.md),
       [Clips](clips.md), [Data formats](data-formats.md).
273. **A compact Monitoring screen: a folding search, each event's
     device, a discreet system events toggle.** (2026-10-06)
     - Asked (on a small iPhone, looking at Monitoring on the web): the
       search field, the "All devices" dropdown and the "Show system
       events" chip took about 40% of the screen above the map. Make the
       search smaller, expanding when tapped so the user can type; drop
       the devices dropdown and show on each event the device it was
       taken on, tapping it to see only that device; make Show system
       events small and discreet, without a label, at the bottom.
     - Changed: the search (`EventSearch`) is a search icon until tapped,
       then a field (up to 280 dp) focused for typing; it folds back when
       unfocused empty or with its x, and stays open while it has text.
       The count beside it is smaller. The devices dropdown
       (`DeviceFilter`, `hiddenDevices`, `devicesOf`) is gone: each event
       shows its device above its card (`EventDeviceTag`); tapping it
       shows only that device's events on the list, the map and the count
       (`onlyDevice`, kept across tabs), with a small chip with an x at
       the top (`DeviceFilterChip`) to show every device again.
       Show system events is a small labelless icon toggle (tooltip only)
       at the bottom right of the page. The top is now one 40 dp row.
     - Tests: `events_search_test.dart` (the icon opens a focused field,
       typing filters, stays open with text, folds back empty; a kept
       search shows open; the toggle at the bottom; no overflow at 320
       and 390 dp), `events_filter_test.dart` (device tag, filtering to
       one device and clearing it, kept across tabs),
       `subjects_test.dart` (the map follows the device picked),
       `system_events_test.dart`, `label_remove_test.dart` and the
       `revealSystemEvents` helper updated. 434 Flutter tests pass;
       `flutter analyze` and `flutter build web` are clean.
     - Specs: [Monitoring](monitoring.md), [Events](events.md),
       [Navigation](navigation.md), [Subjects](subjects.md).
274. **An RC mark in the RC site's title.** (2026-10-06)
     - Asked: add an RC tag or emoji to the RC environment's title.
     - Changed: `PRESENCE_STAGE` is a new public dart-define
       (`scripts/dart-defines.sh`), set by `scripts/deploy.sh` to the
       stage; `AppVersion.title` is "🧪 Presence RC" for `rc` and
       "Presence" otherwise (`MaterialApp.title`, the tab). The RC deploy
       also rewrites the built `index.html` `<title>` and the manifest's
       names. Verified the rewrite on a copy of `web/`; 451 Flutter tests
       pass. Specs: [App icon](app-icon.md), [Production deploy](deploy.md).
275. **Icon-only readiness pill and view button on the Camera tab.** (2026-10-06)
     - Asked: the "Ready to clip" indicator and the view button on the
       camera screen can drop their text and be only the indicator.
     - Changed: the readiness pill (`ReadinessIndicator` in
       `lib/main.dart`) is only its colored dot, no "Ready", "Not ready"
       or "Off" label, in a round 40 dp pill (`StatusPill` keeps a 40 dp
       minimum width, centered). The motion cooldown's countdown ("4:28")
       still shows beside the dot: it's information, not a label. The
       tooltip and screen-reader label still spell the state out ("Ready
       to clip", "Motion can clip again in 4:28"). The view button (One /
       All / None) is a regular round `FloatingActionButton` with only its
       icon (square / grid / crossed-out camera), same colors and
       tooltips; `_CameraStatus.buttonsRoom` shrank to match. Clip keeps
       its label.
     - Tests: `readiness_test.dart` (new: the pill has no text, is 40×40,
       and keeps its tooltip and semantics label; the rest look for the
       "Ready to clip" tooltip), `camera_pause_test.dart` (the button's
       icon per state, no "One"/"All"/"None" text, tooltips; the paused
       pill by tooltip), `camera_all_test.dart`. 452 Flutter tests pass;
       `flutter analyze` and `flutter build web` are clean.
     - Specs: [Navigation](navigation.md), [Camera screen](camera.md).
276. **Monitoring: "subject" wording, system events toggle on top.**
     (2026-10-06)
     - Asked: say "subjects" rather than people or pets; put the system
       events filter at the top with the other filters, concise and
       discreet.
     - Changed: the yellow flag reads "Unidentified subject · Identify"
       (tooltip "Unidentified subject — identify"; the player's hint
       "Unidentified subject: …"). The `ShowSystemEvents` icon moved from
       the bottom right into the top filters row, after the count.
     - Tests: `event_flags_test.dart` and `events_search_test.dart`
       updated; 452 Flutter tests pass. Specs:
       [Monitoring](monitoring.md), [Events](events.md),
       [Event flags](event-flags.md), [Clips](clips.md),
       [Navigation](navigation.md).
277. **Admin as a tab, with the same slide as the others.** (2026-10-06)
     - Asked: the Admin screen looked different from the other sections
       (a back button, everything shown again); give it the same slide
       and navigation as Settings, Monitoring and Camera.
     - Changed: Admin is a tab (`HomeTab.admin`, last, after the Log),
       shown to signed-in admins only (not DEV), in the tab bar with the
       same slide and swipe; the app-bar Admin button and its pushed
       route are gone. `AdminScreen` became `AdminView`, a tab page with
       no scaffold, app bar or back arrow (Reload moved beside the
       "Membership requests" heading; pull to refresh stays). The home
       screen keeps the list of tabs its controller was made for and maps
       each tab to its index through it (`_indexOf`, `_tab`), so with the
       Log hidden the Admin tab is the fourth; tab memory saves the tab's
       name, not `HomeTab.values[index]`. A tab change keeps the open tab,
       or the nearest one before it if it goes. The app bar's tab width no
       longer reserves room for the Admin button.
     - Tests: `roles_test.dart` (the Admin tab: in the tab bar after
       Settings, tapped and swiped to, requests and vouchers shown, no
       back button; Reload; a refresh comes back to it and memory says
       "admin"; a member's remembered "admin" opens the camera; with the
       Log shown the Admin tab comes after it and indices follow; DEV has
       no Admin tab), the voucher and request tests open the tab;
       `widget_test.dart` (an admin's app bar fits at 320 and 1280 dp
       with the Admin tab). 457 Flutter tests pass; `flutter analyze` and
       `flutter build web` are clean.
     - Specs: [Navigation](navigation.md), [Membership](membership.md),
       [Execution mode](execution-mode.md), [Auth API](auth-api.md),
       [Local CDN](local-cdn.md), the index.
278. **Settings: paste a position, clips side by side, fewer recognition
     knobs, Advanced.** (2026-10-06)
     - Asked: on the Settings screen, a box to paste a latitude/longitude
       that sets the device's position on the map; the motion threshold's
       default at 15 % of the picture; the clip's before/after sliders side
       by side; the subjects' events setting moved to the bottom, renamed
       "How many events to load at once", default 100; "Tag automatically"
       default 85 % and no "Ask me when at least" slider (always ask
       below the auto-tag level); the Log section renamed "Advanced".
     - Changed: `parseCoordinates` (`lib/location/coordinates.dart`) reads
       decimal degrees apart by a comma, semicolon, slash or spaces,
       hemispheres before or after, and Google Maps' degrees, minutes and
       seconds; a **Paste a position** box under the Location map sets the
       location through `setOnMap` (as moving the map does), moves the map
       there and empties; unreadable or out-of-range input shows an error.
       `MotionConfig.defaultThreshold` 15 (the score already is the share
       of the picture's pixels that changed). Before press / After press
       sit in one row, half the width each. `SubjectsConfig.mapEvents`:
       default 100, 10–500 in steps of 10, last on the screen.
       `RecognitionConfig`: `autoTag` default 0.85; the `ask` field is
       gone (ignored in stored records); matches from `askFloor` (0.3: a
       face cosine of 0.45, where different people mostly score) up to
       `autoTag` are always asked about; a note under the slider says so.
       The Log switch's section is titled "Advanced". Stored values keep
       theirs; only the defaults changed.
     - Tests: `coordinates_test.dart` (formats, range edges, errors),
       `device_location_test.dart` (a pasted position sets the location
       and moves the map after a drag; errors keep it),
       `settings_test.dart` (new defaults and stored values kept; clip
       sliders side by side without overflow at 320 and 1280 dp; 15 %
       label; no Ask slider; Advanced title, and none without the switch),
       `recognition_test.dart` (an 80 % and a 40 % match are asked about,
       a 20 % one isn't; config without `ask`), `subjects_test.dart` (the
       setting last on the screen, renamed, 100 by default, up to 500);
       `roles_test.dart` swipes from Settings in its right margin, off
       the sliders the paste box moved down. 472 Flutter tests pass;
       `flutter analyze` and `flutter build web` are clean.
     - Specs: [Settings](settings.md), [Configuration](configuration.md),
       [Device location](device-location.md),
       [Recognition](recognition.md), [Subjects](subjects.md),
       [Log](log.md).
279. **Event details: "Subjects" for named animals and persons, "Tags"
     for things.** (2026-10-06)
     - Asked: in the event details screen (the clip player, where people,
       subjects and tags are named), call the named animals and persons
       **Subjects** and the names of things like "bottle" **Tags**.
     - Changed (user-visible text only; keys, JSON fields and data formats
       unchanged): the player's "People and pets" heading is now
       **Subjects** (with a face icon), "Tag this frame" is **Name
       subject**, its frame tooltip "Name more subjects on this frame",
       chips "Rename subject" / "Remove subject", the rename dialog
       "Rename subject", "Nobody tagged yet…" is "No subjects yet. Click a
       person or pet on the video to name them.", and the frame's prompt
       and screen-reader label speak of naming subjects. A new **Tags**
       section (tag icon, below a divider) lists the clip's object tags
       with their x, or says none yet / none seen. Auto's tooltip and
       messages: "Found Rex.", "No subjects recognized.", "Every subject
       named before is already on this clip.", "No subjects to look for
       yet: name someone on another clip first.", "… Tags: cat.". On
       cards, the x tooltips say "Remove subject Rex from this event" and
       "Remove tag bicycle from this event". `RemoveLabelButton` takes a
       `kind`; `ClipObjectTags` a `keyPrefix` (`player-object` in the
       player).
     - Tests: `recognition_test.dart` (Subjects and Tags headings apart,
       empty texts, a tag removed in the player, at 320 and 1000 dp; the
       new Auto messages), `persistence_test.dart`,
       `label_remove_test.dart` and `event_flags_test.dart` updated for
       the new texts. 474 Flutter tests pass; `flutter analyze` and
       `flutter build web` are clean.
     - Specs: [Clips](clips.md), [Subject recognition](recognition.md),
       [Subjects](subjects.md), [Event flags](event-flags.md).
280. **A Raspberry Pi package that boots into a camera.** (2026-10-06)
     - Asked: a new build target, a package to install on a Raspberry Pi,
       after which Presence starts on boot and works as a camera, easily;
       then, in the same change, a README section on installing and
       starting it.
     - Found: the native Linux app can't be a camera. The
       `presence/cameras` channel has no Linux implementation (the camera
       screen fails with a `MissingPluginException`), and `google_sign_in`
       has no Linux implementation (no sign-in, no sync). So the package
       runs the **web app** in Chromium, which records from USB webcams.
     - Changed: `make deb` ([scripts/deb.sh](../scripts/deb.sh),
       [packaging/raspberrypi/](../packaging/raspberrypi)) packages the
       Linux bundle as a `.deb`; the release workflow's linux-arm64 job
       runs it and uploads `presence-<tag>-raspberrypi-arm64.deb`. It
       installs the bundle in `/opt/presence`, a `presence` system user
       (`video`, `audio`, `render`), and `presence-kiosk.service`: cage on
       tty1 showing Chromium `--kiosk` (profile in `/var/lib/presence`, so
       sign-in survives reboots), `Restart=always`, no keyboard needed, a
       headless output without a screen; a Chromium policy allows the
       camera and mic for Presence's origins. Fresh installs start it
       unless a desktop is enabled; `sudo presence-kiosk enable|disable`
       swaps the desktop out and back. Upgrades keep a disabled kiosk off;
       purge deletes its data. The install script installs it with
       `PRESENCE_KIOSK=1` (checksum required) and prints a tip on a Pi.
       The README's "Raspberry Pi" section covers what you need, install,
       first setup and sign-in, start/stop/logs and uninstall.
     - Verified in Debian 12 arm64 containers: build, `apt install`
       (dependencies resolve), `systemd-analyze verify`, shellcheck, the
       install/upgrade/remove/purge and desktop paths, and the kiosk
       itself under headless cage: the web app loads, the camera is
       granted with no prompt, and after I agree the feed shows. Not yet
       run on a real Pi.
     - Specs: [Raspberry Pi camera](raspberry-pi.md) (new),
       [Release builds](release.md), [Platforms](platforms.md),
       [Install script](install-script.md).
281. **The paste-position box beside the map, under the position.**
     (2026-10-06)
     - Asked: put the position paste box only on the right side below the
       position, not a full row.
     - Changed: the box ("Paste position", compact, bodySmall text) moved
       into the position's column right of the map, under the position.
       474 Flutter tests pass. Specs: [Device location](device-location.md).
282. **Live sync, phase 1: events over MQTT (AWS IoT Core).** (2026-10-06)
     - Asked: when a device creates or updates an event, push it to S3 as
       today and also publish it over MQTT (AWS IoT Core over WebSockets,
       approved), so the profile's other devices get it within about a
       second instead of the 15 s poll; S3 stays the durable store and
       nothing is deleted. Messages carry only the event's metadata, never
       frames, thumbnails or video; a receiving device loads a new event at
       once (Monitoring, the All grid) and its thumbnail and recording
       still come from S3. Designed for a phase 2 (acks, deleting S3
       records after three acks, asking online peers at start), not built.
     - Changed: `LiveSync` (`lib/cloud/live_sync.dart`) connects once a
       cloud sync pass has a session, to `wss://<IOT_ENDPOINT>/mqtt`
       presigned with the profile's Cognito credentials
       (`SigV4Signer.presignWebSocket`, `iotdevicegateway`), client ID
       `<identityId>-<deviceId>-<session>`, topic
       `presence/<stage>/<identityId>/events` (QoS 1); it reconnects with
       back-off, renews before the credentials expire, and stops on
       sign-out, a profile change or a credentials failure.
       `MqttLiveConnection` (`mqtt_client` 10.11.11, pinned:
       `MqttServerClient` over WebSockets off the web, `MqttBrowserClient`
       on it). `CloudSync` publishes each event it uploads (last two
       weeks), right after its `PUT`, as `{v, kind, deviceId, identityId,
       sentAt, key, etag, event}` with inline media stripped
       (`LiveSync.metadataOf`); takes other devices' events at once
       (`RemoteRecords.live`), marked synced with the sender's ETag so
       they're neither uploaded back nor downloaded again, and handed over
       once; and fetches a received (or changed) event's clip and
       thumbnail from S3 in a pass started for it (`_fetchWanted`).
       Inbound messages are validated (64 KB, version, identity, safe IDs,
       no inline media). Until its clip comes, a received clip event shows
       "Recording on another device…" (`VideoClip.awaitingRemote`), then is
       shown again with it (`Persistence.showArrivedClips`,
       `EventLog.replace`). Health line and panel: a fourth check,
       📡 Live. Errors are logged without the presigned URL's query.
       Infra: `identity.yaml` gets `Stage`, the role's `own-live-sync`
       statements and the `presence-live-sync` IoT policy (output
       `LivePolicyName`); the auth API attaches it to each identity at
       `POST /api/auth/credentials` (`iot:AttachPolicy`, parameter
       `IotPolicyName`, `IOT_POLICY_NAME`; failures logged, not fatal);
       `deploy.sh` passes `Stage`, looks up the `iot:Data-ATS` endpoint
       and passes `IOT_ENDPOINT` (a new allowed dart-define, in
       `.env.example` for Android and local builds) and `IotPolicyName`;
       both deploy roles in `github-deploy.yaml` may manage their IoT
       policies and call `iot:DescribeEndpoint` (an administrator must
       update that stack by hand before the next deploy).
     - Tests: `live_sync_test.dart` (the presigned URL against an
       independent implementation; parsing, stripping, dropping
       malformed, foreign or oversized messages; redaction; off without
       an endpoint; connect, publish, receive in order and ignore its own;
       reconnect, back-off, renewal, stop; with `CloudSync`: publish on
       save without frames, received once and neither re-uploaded nor
       re-downloaded, the clip from S3 on completion, a local change wins,
       sign-out disconnects), `persistence_test.dart` (an event published
       by another device shows at once, then with its clip and thumbnail),
       `system_health_test.dart` (five cards, two across on a phone),
       `ProfileTest` and `ProfileBackendTest` (credentials attach the
       policy to the identity, once per instance; failures don't fail
       credentials). `flutter analyze`, `flutter test` (492),
       `flutter build web`, the Java tests, `sam validate --lint`,
       `aws cloudformation validate-template` and `bash -n` pass. Not
       verified against AWS IoT (needs a deploy).
     - Specs: [Live sync](live-sync.md) (new), [Cloud sync](cloud-sync.md),
       [Deploy](deploy.md), [Profiles](profiles.md),
       [Auth API](auth-api.md), [Settings](settings.md), [Log](log.md).
     - Then asked (same PR): show on the Log tab's health check whether
       the device is connected to the MQTT channel, and add a setting for
       how often it connects, every minute by default, from Never (never
       connects) to Always (always connected); and randomize the scheduled
       connections a little (each wait the interval plus up to ~10 s,
       picked anew each time).
     - Changed: **Connect to live sync** (`LiveConfig` in `config.dart`,
       stored per device as `live: {mode, everyMs}`, older records get the
       default), in a new **Live sync** Settings section for everyone (not
       the admin-only Advanced), shown when the build has live sync: nine
       steps, Never, 1, 2, 5, 10, 15, 30, 60 min, Always; default every
       1 min; a change applies at once (`LiveSync.config`, set by the app
       from the setting). Never: no connection, nothing published.
       Scheduled: a persistent session (cleanSession off,
       `MqttLiveConnection.connect(persistent:)`) as the stable
       `<identityId>-<deviceId>`, QoS 1, so AWS IoT queues messages while
       the device is away (1 h by default; the 60 min step waits 59 min
       plus jitter); it stays until 3 s without messages (at most 30 s),
       then disconnects; waits the interval plus a random 0–10 s each
       time (`LiveSync.nextWait`, injectable `Random`); a new local event
       connects at once to send it. Always: as before, with the per-run
       client ID and a clean session. Two tabs sharing the stable ID: the
       older connection is dropped, rarely, and that tab gets the events
       from S3 (documented). Messages are listened to before subscribing,
       and `MqttLiveConnection` buffers them, so a session's queued
       messages aren't lost. Health: 📡 Live gains 💤 **Idle** ("Idle ·
       next in 0:42", counting down on the panel) and ⚪ off for Never;
       only a failed connection fails a timeline run. The IoT policy
       already allows both client IDs (`<identityId>-*`); only its comment
       changed.
     - Tests: `live_sync_test.dart` (Never connects and publishes nothing;
       scheduled: persistent session, stable client ID, disconnects once
       quiet, connects again on time, stays while queued messages come up
       to its maximum, connects at once to publish then disconnects;
       waits within [interval, interval + 10 s], seeded, the 60 min step
       within the hour; setting changes apply at once; Always keeps a
       clean session), `system_health_test.dart` (Live states; idle and
       Never aren't failures, an error is), `config_test.dart` (steps,
       default, round-trip, older records), `settings_test.dart` (the
       slider, Never to Always, only with live sync),
       `persistence_test.dart` (the app applies the setting).
       `flutter analyze`, `flutter test` (509) and `flutter build web`
       pass.
     - Specs: [Live sync](live-sync.md), [Settings](settings.md),
       [Configuration](configuration.md), [Log](log.md).
     - Review fixes (2026-10-06), asked: fix the review findings on the
       PR: a pass could put an older version of an event back over one
       live sync had just taken from another device; a wanted clip whose
       fetch failed (or the app closing) was never fetched; a hung
       credentials request or connection stalled live sync; an event
       arriving while signing out was still stored; and the health line's
       "sent" count wasn't a broker acknowledgement.
     - Changed: `_syncAll` reads each event again from storage just before
       uploading it (after the clips), and marks it as uploading
       (`_eventUploads`), which `_onLive` waits for, so the pass never
       uploads or publishes a stale version. `_onLive` checks that the
       profile is still the one syncing (and not stopped or disposed)
       after each wait, before storing or marking anything. Wanted clips
       (`_wantedClips`, with a serial per want) stay wanted until fetched
       or found missing; a failed fetch is retried at the next pass (at
       most 5 times) without failing the pass; each full fetch re-wants
       the clips of the window's events that have no clip record here
       (`_rewantClips`, the newest 100), so they come after a restart.
       `LiveSync` times out credentials and connecting after 15 s each
       (`connectTimeout`) into the usual back-off. The count is renamed
       `LiveSync.sent` and documented as handed to the connection, not
       acknowledged (PUBACK isn't awaited).
     - Tests: `live_sync_test.dart` (a hung credentials request and a hung
       connection time out and retry; an update received while a pass
       uploads the recording isn't put back nor published; an event
       received while signing out isn't taken; a failed wanted clip comes
       at the next pass; after a restart the first pass fetches a missing
       clip; the four `CloudSync` ones fail on the code before the fix).
       `flutter analyze`, `flutter test` (514) and `flutter build web`
       pass.
     - Specs: [Live sync](live-sync.md).

283. **The cooldown after any clip, in the readiness pill.** (2026-10-06)
     - Asked: the readiness indicator / clip "doesn't seem to be working":
       after grabbing any event, wait for the timeout (5 minutes by
       default) before taking another, and show it in the same pill.
     - Why it seemed broken: only motion clips started the cooldown. A
       Clip press, a scheduled or startup clip, or Capture all left the
       pill on Ready, scheduled clips ignored the cooldown, and with
       motion clips off there was no cooldown at all (its slider was
       disabled too). After a restart it was restored only from the last
       motion clip, and from any device's, so a clip another device of the
       profile took (fetched from the cloud) could hold this one back.
     - Changed: every clip, whatever took it, starts the cooldown
       (`CameraRig.cooldownEnds`, Settings' cooldown) when it's grabbed.
       During it, motion is ignored and a scheduled or startup clip due is
       taken when it ends (the next one counts from then; the Settings
       countdown shows that moment). The Clip button is never blocked; a
       press restarts the countdown. The pill counts down after any clip
       (red while the clip saves, then amber; "Next automatic clip in
       4:28"), with motion clips off too, and the cooldown slider stays
       adjustable. On launch the cooldown is restored from this device's
       latest clip of any trigger.
     - 483 Flutter tests pass. Specs: [Navigation](navigation.md),
       [Motion clips](motion-clips.md), [Scheduled
       clips](scheduled-clips.md), [Camera](camera.md),
       [Settings](settings.md).
     - Review fixes (2026-10-06):
       - Steady motion no longer starves a scheduled or startup clip due
         during the cooldown: when the cooldown ends, a due one goes ahead
         of a motion clip, and a one-shot timer wakes the schedule check
         at the cooldown's end (it used to wait for the next 5 s check,
         which motion within 200 ms usually beat, restarting the
         cooldown).
       - A last-clip time later than now (restored, or a clock set back)
         counts as now, so the cooldown never runs longer than its
         length.
       - With motion and scheduled clips both off, there's no cooldown:
         the pill stays Ready instead of counting down to an automatic
         clip that won't come.
       - 488 Flutter tests pass. Specs: [Navigation](navigation.md),
         [Motion clips](motion-clips.md), [Scheduled
         clips](scheduled-clips.md).

284. **The Monitoring map close up on the latest event; more room for
     events.** (2026-10-06)
     - Asked: on the Monitoring page, zoom the map to the latest event,
       and closer; less space for the map and more for the events.
     - Changed: the subjects map shows only the located events of tagged
       subjects; it opens on the newest of those at street level (zoom
       16–17, fitting only dots within 300 m; was zoomed out to show every
       dot, up to 17), also once the events load, and follows each newer
       one until the map is moved by hand.
       Phones: the map takes 30% of the room under the filters (was 35%
       of the page), at least 160 dp.
       Wide: the events column is 55% of the width, 360–880 dp (was 40%,
       360–520 dp). A subject's own map is unchanged. 481 Flutter tests
       pass; web build compiles. Specs: [Monitoring](monitoring.md),
       [Subjects](subjects.md).
     - Review fixes: the fit the map opens on is worked out once, so a
       resize (rotation, keyboard, window) after the map was moved no
       longer snaps it back to the newest event (flutter_map applies the
       initial fit at the first real size, which could come late); the
       300 m check uses the haversine distance, as Vincenty's throws for
       nearly antipodal dots; the stacked map's height comes from the room
       under the filters, not the whole page, so a page under ~116 dp tall
       (640x100) no longer overflows. Tests: a resize after a drag, an
       antipodal dot, a 640x100 page. 483 Flutter tests pass; web
       build compiles.

285. **Each event's operating system; the devices list shows OS and latest
     event.** (2026-10-06)
     - Asked: add the operating system name to each event, and in the
       account sheet's devices list show each device's OS with a fitting
       icon and the time of its latest event.
     - Changed: every event records its device's OS (`AppEvent.os`, set
       when published from `DeviceOs.current`: `Android`, `iOS`, `macOS`,
       `Windows`, `Linux`, or `Web (<browser>, <system>)` from the user
       agent), saved and synced in the event JSON as `os` (left out when
       unknown; older events have none). The event's device tag shows the
       OS icon and ` · <OS>` after the ID. The account sheet's devices show
       the OS icon (tooltip with the name), and under the ID the OS name
       and how long ago the device's latest event was (exact time in a
       tooltip), or "No events". Fits 320 dp. New tests: record
       round-trip with and without `os`, user-agent parsing, icons, the
       device tag at 320 dp, the devices list at 320 dp, and an event's OS
       uploading and a cloud event keeping its own (or none).
       484 Flutter tests pass. Specs: [Events](events.md),
       [Sign-in](sign-in.md), [Data formats](data-formats.md),
       [Devices, users and places](devices-users-places.md).
     - Review fixes (2026-10-06): the devices list's age ("5 min ago")
       was a `Text` in a `WidgetSpan`, scaled twice at a large system font;
       it's now plain text in the line, with the exact-time tooltip on the
       whole line. The user agent parser takes a Mac user agent on a touch
       screen (`navigator.maxTouchPoints` above 1) for iOS, since iPadOS
       Safari presents itself as a Mac, and names Edge (`EdgiOS`) and
       Opera (`OPT`) on iOS instead of Safari. New tests: the devices list
       at 320 dp with text scaled 2x (no overflow, no widget inside the
       line), iOS browsers, Edge and Opera on Android, and the touch-screen
       Mac. 487 Flutter tests pass. Specs: [Events](events.md),
       [Sign-in](sign-in.md).

286. **Review, merge it all, barrel roll, restart on the S40.** (2026-10-06)
     - Asked: review the code and specs of the open PRs for correctness,
       merge them all, do a barrel roll and restart the app on the S40.
     - Changed: reviews of #213, #215, #216 and #217 found issues that were
       fixed in each PR before merging (see their "Review fixes" notes).
       Merging main into each PR in turn renumbered the request entries
       out of order (three 283s); they are back in merge order: 282 live
       sync, 283 the cooldown after any clip, 284 the Monitoring map, 285
       each event's OS.
     - Deploy: the `0.6.202610061801` Deploy and Deploy RC runs failed
       (`presence-identity` / `presence-rc-identity`: `LivePolicy` create,
       `iot:CreatePolicy` access denied; both stacks rolled back). With the
       user's go-ahead the `presence-github-deploy` stack was updated with
       admin credentials (adding the IoT rights from #213), the runs were
       re-run and both sites serve `0.6.202610061801`. Specs:
       [Deploy](deploy.md), [Live sync](live-sync.md).


287. **Larger device and profile ID text.** (2026-10-06)
     - Asked: make the device ID and profile ID font size larger.
     - Changed: in Settings, the Device and Profile lines under the
       version went from `bodySmall` (12 sp) to `bodyMedium` (14 sp),
       labels included. In the account sheet, the profile ID went from
       `titleSmall` (14 sp) to `titleMedium` (16 sp) and each device ID
       from the default `bodyMedium` (14 sp) to `bodyLarge` (16 sp). The
       device ID and its "this device" label are now a `Wrap`, not a
       `Row`, so at 320 dp with a 2x system font the label moves under
       the ID instead of overflowing (it overflowed by 25 px before). New
       tests check the sizes and the fit at 320 dp at 1x and 2x text.
       Specs: [Settings](settings.md), [Sign-in](sign-in.md).


288. **Tap a tag or subject to filter the events by it.** (2026-10-06)
     - Asked: "When you click a tag or subject, on an event card or event
       detail, highlight it and filter it on search."
     - Changed: in the Monitoring tab's timeline, tapping a clip card's
       object tag or subject name, or a tag or subject chip in the player
       opened from a card, sets the events search to it (the field opens
       with it, and only the events with it show); from the player it
       also closes, back on the filtered list. While it's the search, that
       tag or subject shows highlighted (accent container fill and
       outline, bold, selected for screen readers) on every card shown and
       in the player. Tapping it again, or clearing the search, removes
       both. The labels' earlier tap actions move: a long press on a
       card's label opens the player where it was seen, and a long press
       or right click on a subject's chip in the player renames; the x
       still removes. Cards and players outside the timeline (a subject's
       screen, the Camera tab) are unchanged. New `EventSearchScope` in
       `lib/events.dart`. New `tag_filter_test.dart` (7 tests, including
       320 dp). 557 Flutter tests pass. Specs: [Events](events.md),
       [Clips](clips.md), [Subjects](subjects.md),
       [Subject recognition](recognition.md), [Monitoring](monitoring.md).


289. **Opening All asks every device for a fresh grab.** (2026-10-06)
     - Asked: when the All mode starts, fire an event to the profile's
       event bus and get an updated grab on all devices.
     - Changed: the All mode is the Camera tab's view button's **All**
       grid. Entering it (One → All) now sends a Capture all request
       (`CameraRig.askAll`), as Clip in the grid already did, so each
       other device of the profile takes a clip (trigger `all`) and the
       grid shows what it sees now. The request rides the existing paths:
       it uploads to the bucket and live sync publishes it on the
       profile's `events` topic when connected (within a second), or the
       others get it from the bucket (within 15 s) with live sync off; no
       new topic or IoT permission. At most one request a minute per
       device (`askAllEvery`; Clip in the grid shares it); an answering
       device takes one clip per 30 s at most (`answerAllEvery`),
       answers each request ID once (MQTT and bucket copies), and ignores
       one dated over 5 min ahead. Opening the grid takes no clip here
       (the camera's cell is live) and asks nothing in DEV or without
       cloud sync. The message pill says "Asked N devices for a fresh
       grab…" and each cell with an older image shows a spinner until a
       newer one arrives (at most 90 s). New tests: opening All asks once
       a minute with live sync off; a request over live sync, delivered
       twice and then listed from the bucket, takes one clip; duplicate,
       close-together and far-future requests; `askAll`'s minute; the
       grid's spinners. 556 Flutter tests pass. Specs:
       [Camera screen](camera.md), [Navigation](navigation.md),
       [Live sync](live-sync.md).

290. **Grab in All asks every device; device presence dots.** (2026-10-06)
     - Asked: when "grab" is clicked in All mode, trigger a grab in all
       devices; also ping all devices on MQTT and show a green indicator
       if a device is live and responding, yellow if it is recently
       known, red if it is old.
     - Changed: **Clip in the All grid always asks** every device for a
       grab (`CameraRig.askAll(pressed: true)`), even within the minute
       that opening the grid keeps (`askAllEvery`), unless a request went
       out in the last 5 s (`pressAllEvery`, a double tap); answering
       devices now make one Capture all clip per **10 s** (was 30 s,
       `answerAllEvery`), so a press soon after opening still gets new
       clips. **Device presence** ([device-presence.md](device-presence.md)):
       live sync subscribes to the profile's `requests` and `acks` topics;
       `LiveSync.ping` publishes a ping with a random nonce (at most every
       25 s), each other connected device answers a pong on `acks` (at
       most every 5 s, not to pings over 2 min old), own messages are
       ignored and messages validated (`parsePresence`: version, kind per
       topic, identity, safe device ID, integer `sentAt`, nonce, 1 KB).
       A dot by each device in the All grid's cells and the account
       sheet's devices list: green answered within 90 s (this device:
       connected to live sync), yellow heard from or an event within
       24 h, red older or never; tooltip and screen-reader reason; no
       green without live sync, and the reason says so. The grid pings
       when shown and every 30 s while on screen; the devices list when
       the sheet opens and every 30 s. No IoT policy change: the
       policies already allow `presence/<stage>/<identity>/*`. New tests
       in `device_presence_test.dart` (ping/pong round trip, own and
       invalid messages, rate limits, thresholds, dots in the grid and
       list at 320 dp) and `capture_all_test.dart` (a press asks within
       the minute, not within 5 s). Specs: [Device
       presence](device-presence.md), [Camera screen](camera.md),
       [Live sync](live-sync.md), [Sign-in](sign-in.md),
       [Navigation](navigation.md), [index](README.md).

291. **Delete a device: its events move to a deleted state.** (2026-10-06)
     - Asked: in the profile's devices list, let a user delete a device,
       moving all its events to a "deleted" state where they're no longer
       shown anywhere; and on the Camera tab's All grid, let devices be
       deleted too (all their events emptied).
     - Changed: every other device in the account sheet's device list and
       each other device's cell in the All grid has a delete button; a
       dialog confirms ("Delete device X? Its N events will be hidden on
       every device."). `Persistence.deleteDevice` soft-deletes: each of
       the device's events in the profile, and the "Is this Rex?"
       suggestions about its clips, get `deletedAt` (new optional field of
       the event record and JSON), leave the event log (so the timeline,
       count, search, subjects, maps, grid and device list drop them), and
       upload deleted through cloud sync, published over live sync, so
       the profile's other devices hide them too. Deleted stays deleted:
       not restored at launch, stored but not shown when fetched, a
       deleted copy wins over a local change not uploaded yet, and a copy
       that isn't deleted (the deleted device still running) doesn't bring
       it back and is uploaded over, deleted. This device can't be deleted
       (its next event would bring it back); a device that keeps recording
       reappears with its new events. Clips and recordings stay (on the
       devices until retention, in the bucket until it expires them); no
       hard delete. Merged with 290 (device presence): a deleted device
       has no presence dot and its last ping or pong is forgotten
       (`LiveSync.forget`); in a grid cell the delete button sits top left,
       clear of the spinner (top right) and the label with its dot
       (bottom), and a cell under 96 x 84 dp leaves it out. New tests in
       `device_delete_test.dart` and `device_presence_test.dart`. 599
       Flutter tests pass. Specs: [Device deletion](device-deletion.md)
       (new), [Device presence](device-presence.md),
       [Sign-in](sign-in.md), [Devices, users and places](devices-users-places.md),
       [Camera screen](camera.md), [Events](events.md),
       [Cloud sync](cloud-sync.md), [Data formats](data-formats.md),
       [Event retention](event-retention.md).


292. **Pin this device's position.** (2026-10-06)
     - Asked: in Settings, let a position be pinned: fixed for this
       device, which then always sends that position as the location in
       its events.
     - Changed: the Location section has a **Pin position** button under
       the position (from the detected position, a pasted one, or where
       the map was moved); pinned, it's **Unpin**. While pinned, the
       label reads "Pinned: Position (latitude, longitude)" with a pin
       icon, the status "Pinned · used for every event", a push-pin
       marker sits on the place (the map only looks around), My location
       is off, and a pasted position moves the pin. Every event carries
       the pinned position (`source: map`, new `pinned: true`, absent
       otherwise, so older readers see a map location), and the device's
       GPS or browser geolocation is never asked, so no permission prompt.
       Unpin goes back to the automatic location. Saved in the settings
       store and synced in this device's settings record (per device).
       Positions must be finite, latitude -90..90, longitude -180..180;
       stored or synced records out of range read as none. New tests in
       `device_location_test.dart` and `persistence_test.dart`. Specs:
       [Device location](device-location.md#pinning-the-position),
       [Settings screen](settings.md), [Configuration](configuration.md),
       [Devices, users and places](devices-users-places.md).

293. **Copies count on events; copy on capture over S3 and MQTT.** (2026-10-06)
     - Asked: "I still don't see the copies count on events. When an
       event is taken, copy to S3 and send an MQTT message to other
       devices to copy."
     - Checked: the flow already worked as asked: a saved event is
       uploaded to S3 by the next pass and then published on `events`
       (at capture, and again when its clip completes, after the
       recording, thumbnail and clip record are up); receivers store it
       at once and fetch the clip, thumbnail and recording from S3. A
       new end-to-end test covers it.
     - Changed: **copy acks** ([Event copies](event-copies.md)): a device
       that holds a full copy of another device's event (record, tagged
       frames, clip with its recording; the record alone without a clip)
       publishes `{v:1, kind:"copied", deviceId, identityId, sentAt,
       eventIds}` on `acks`, batched (1 s, up to 32 IDs and 1 KB per
       message, one per second, at most 1000 waiting), once per event,
       retried at the next full fetch if it didn't go;
       `LiveSync.parseCopied` validates them (version, kind, identity,
       safe IDs, integer `sentAt`, 1 KB), own ones are ignored, repeats
       change nothing. **`EventCopies`** keeps per event whether this
       device and the cloud hold it (`CloudSync.copyOf`) and which devices
       acked it, saved in the `settings` store (`copies`, the 2000 most
       recent events). **A copies count** on every event card (beside the
       device tag) and in the clip player: "3 copies", "1 copy — not
       uploaded yet", with the holders in the tooltip; with live sync
       off, what's known, and a note that other devices' copies are
       unknown. Holders are not written into the event JSON in S3 (each
       ack would change its ETag and loop uploads between devices):
       MQTT only. Deleted events are neither counted nor acked nor
       shown with a count, and a deleted device is dropped as a holder. No IoT
       policy change. New `event_copies_test.dart`. Specs: [Event
       copies](event-copies.md), [Live sync](live-sync.md),
       [Events](events.md), [Cloud sync](cloud-sync.md), [Device
       presence](device-presence.md), [Recording and data
       formats](data-formats.md), [index](README.md).

294. **A larger version label.** (2026-10-06)
     - Asked: make the version label larger as well (after the device and
       profile IDs, #219).
     - Changed: the build's version at the bottom of Settings ("Presence
       0.6.…") went from `bodySmall` (12 sp) to `bodyMedium` (14 sp), the
       IDs' size under it. The About text and the dev-mode label in the
       title bar are unchanged. Specs: [Settings](settings.md).

295. **Auth review fixes: roles, vouchers and link codes.** (2026-10-06)
     - Asked: fix every finding of a code review of the auth API and its
       client (roles, vouchers, profiles, link codes), with tests.
     - Changed (security):
       - **Root domains need `hd`:** a `PRESENCE_ROOT_DOMAINS` match now
         also needs the ID token's `hd` claim to be that domain (the
         account is managed by its Google Workspace). A personal Google
         account registered with a `nu01.com` address, verified once, was
         root forever. Root emails are unchanged, documented as Gmail or
         Workspace addresses only. The HTTP API's JWT authorizer passes
         every claim, `hd` included.
       - **Admin codes stay with roots:** `GET /api/auth/vouchers` sends a
         `presence_admin` voucher's code to roots only (`"code": null,
         "hidden": true` otherwise), and only roots delete one (403, a
         conditional delete); the Admin tab shows "Hidden code" without
         buttons.
       - **Linked accounts share membership only:** a subject linked to
         another account's profile gets `presence_user` when the owner
         has it, never `presence_admin` or `presence_root`.
       - **Only verified owner emails:** the profile keeps `ownerEmail`
         (and the new `ownerHd`) only from a verified token; an unverified
         email never replaces it, and one kept unverified before is
         dropped at the owner's next unverified sign-in.
       - **Voucher codes:** Admin vouchers always get a random code (a
         chosen one is 400); chosen Member codes need at least 10 letters
         and digits; after 10 wrong codes within an hour an email gets 429
         for the rest of the hour (counted in `UserRolesTable`). The Admin
         tab's code field is blank (random) by default, the suggestion
         only on the dice, never for Admin codes; the redeem field takes
         40 characters.
       - **Atomic grants:** a role grant is one `ADD` to the roles string
         set (a list or string written by hand is rewritten as a set,
         conditionally, with retries), so concurrent grants can't lose
         roles.
       - **Link codes:** a link checks the code, then refuses (409) before
         using it up with a conditional delete, so a refusal leaves it
         usable.
     - Changed (code): one `Caller.from(event)` (claims, verified email,
       `hd`, bearer token) for all five handlers; `Http`, `Aws` (one
       DynamoDB client per function instance; the sanitized 502 every
       handler now answers on AWS failures), `Attrs` and `UserRoles`
       helpers replace the copies in each handler.
     - Documented: the anonymous route's flood risk and per-IP WAF rules
       (not deployed), `iot:AttachPolicy` on `*`, profile-ID squatting,
       and that a 402 reveals a partial-discount code.
     - Deploy: profiles of root-domain owners share membership with
       linked accounts again once the owner signs in after the deploy
       (which stores `ownerHd`).
     - Specs: [Auth API](auth-api.md), [Membership](membership.md),
       [Profiles](profiles.md), [Sign-in](sign-in.md).
     - Deploy fix: the `0.6.202610061950` deploys failed creating the
       auth API's change set ("Template format error: 'Description' length
       is greater than 1024": this change made the template's description
       1081 characters). It was shortened to 960, with a note of the limit.

296. **UI review fixes: Monitoring focus, timeline scroll, filters and
     pills.** (2026-10-06)
     - Asked: fix everything a code review found in the UI (Monitoring,
       events, subjects, status pills, settings sliders), with tests.
     - Changed:
       - Opening an event (a dot on a subject's map) is a **one-shot
         request** (`EventFilters.focus`, taken once): coming back to
         Monitoring no longer re-opens it, which cleared a search typed
         since, reset the device filter and system events toggle, and
         threw "setState() called during build". Filter resets happen
         after the frame, never during a build.
       - The timeline no longer **jumps to the top** on every change of
         the log: `EventLog.addHistory` notifies only when it added
         something, and the list scrolls up only for a new newest event
         while it's within 200 dp of the top.
       - **One filter model**, `EventFilters` (device, system events,
         search, focus) with `viewOf`, whose steps are kept until their
         inputs change; it replaces the home screen's four loose
         notifiers and the fallback copies in `MonitoringView`,
         `EventTimeline` and `EventCount`. `EventLog.events` is a snapshot
         made once per change (`version`), `eventsOf(profile)` is kept the
         same way, and `EventLog.annotations` reports clips' tag changes
         (no more merged listenable over every clip per rebuild); the
         subjects are worked out again only on a change.
       - The timeline, the subjects map and a subject's screen show only
         the **signed-in profile's events**, like the count (which read
         "5 / 5" over 6 cards); the known limitation is gone.
       - **Status pills** are live regions only for the camera message
         and the health warning (the readiness countdown was read out
         every second); tappable pills are buttons to screen readers.
       - **Settings sliders** change (save and sync) their setting once,
         when let go, not on every drag frame.
       - The battery reader and the filters are made only when used (the
         battery was started in `dispose`); the timeline's card keys are
         pruned to the cards shown; subject frames decode at display
         size; the subject chips' always-matching pattern is a field.
       - Refactors: one time-format helper (`lib/time_format.dart`), one
         `Dot` widget, `HomeTabs` (`lib/home_tabs.dart`) for the tabs,
         `_HomeAppBar` and `_CameraButtons` out of `HomeScreen`.
       - Docs: the system events toggle is in the top row, cards are
         4 px apart.
     - Tests: `event_log_test.dart`, `status_pill_test.dart`, and new
       cases in `events_search_test.dart`, `subjects_test.dart` (the
       focus repro in the app), `widget_test.dart` (scroll kept) and
       `settings_test.dart` (slider commits on release). Specs:
       [Events](events.md), [Monitoring](monitoring.md),
       [Navigation](navigation.md), [Subjects](subjects.md),
       [Settings](settings.md), [Devices, users and
       places](devices-users-places.md).

297. **Sync and storage integrity fixes from a code review.** (2026-10-06)
     - Asked: fix everything a code review found in cloud sync, live
       sync and local storage (one of five fix PRs from the review).
     - Changed:
       - **A pass belongs to one profile** (`CloudSync._Pass`): it keeps
         the session, store and profile it started with, stamps, hands
         over and uploads for that profile only, and checks before each
         step; signing out, moving to another profile or reconnecting
         ends it at its next step (`_epoch`).
       - **One damaged record no longer stops syncing or the history:**
         a new codec, `Records` (`lib/storage/records.dart`), reads
         events, clips and settings tolerantly (required fields, integral
         doubles as ints, wrong-typed text dropped, damaged recording
         references dropped) for `Persistence` (restore, `importRemote`)
         and `CloudSync`; a damaged bucket object is skipped, logged and
         not downloaded again until its ETag changes; damaged settings in
         the cloud count as none and are replaced; a 404 between listing
         and download is skipped.
       - **IDs from the bucket are validated** like live sync's (event,
         clip, frame IDs safe; an event's `id` must be its key's); media
         IDs must be `[A-Za-z0-9_-]` (Android file names).
       - **Clock skew:** S3's `RequestTimeTooSkewed` corrects a shared
         `AwsClock` from the answer's `ServerTime` or `Date`, used to sign
         S3 and live sync and to judge credential expiry; the pass runs
         again, and a persistent one says "This device's clock is off by N
         min".
       - Live sync closes a dropped connection; the ack flush is tied to
         the connection loop's generation; one envelope parser and one
         random-ID helper. Cognito credential fetches are single-flight,
         and one cleared meanwhile isn't kept. A recording download that
         meets expired credentials is retried with new ones at once.
         `PresencePinger` takes on a new live sync or interval.
       - Storage: restores read only the clips the events show (live
         imports no longer reread every clip); unreadable saved settings
         no longer stop settings from saving; a cloud settings record of a
         newer config version isn't applied; each retention run deletes
         recordings no clip uses and settles clips left `recording` by a
         crash; moving the signed-in account to another profile brings
         its events not yet uploaded from the profile before.
       - `cloud_sync.dart` helpers deduplicated (record decoding, event
         key and recording key patterns, media listing, pending marks).
       - Deferred: streaming recording downloads into the media store
         (documented in Cloud sync's limitations); AWS IoT's own clock
         refusal isn't recognized.
       - Tests: `record_integrity_test.dart` (new), and new cases in
         `cloud_sync_test.dart`, `s3_test.dart`, `live_sync_test.dart`,
         `profile_test.dart` and `device_presence_test.dart`.
     - Specs: [Cloud sync](cloud-sync.md), [Live sync](live-sync.md),
       [Recording and data formats](data-formats.md),
       [Profiles](profiles.md), [Event copies](event-copies.md),
       [Device presence](device-presence.md), [Event
       retention](event-retention.md), [Storage](storage.md).

298. **Reliability fixes from a code review.** (2026-10-06)
     - Asked: fix everything a code review found in the app's sign-in,
       camera, clips and recognition code.
     - Changed:
       - Sign-in: a failed roles check retries on its own (5 s, 15 s,
         30 s, then every minute, and at once when the auth API answers
         again), so an unattended phone that rebooted offline gets its
         access back; the silent sign-in backoff starts over at a UI
         sign-in and at sign-out; emails in the log (Dart and Kotlin, kept
         in files on the phone) are masked (`maskEmail`).
       - Camera: on web an ended video track reports the camera lost and
         it's reopened every 10 s like Android's; a recorder that can't
         start is retried at the next interval and logged once instead of
         throwing every second; pausing and resuming are serialized, and
         an open overtaken by a pause, resume or flip releases its camera
         (no leaked camera, no stale error); unhandled clip futures are
         logged.
       - Web memory: live and loaded recording Blob URLs are revoked once
         nothing uses them (`MediaUrls`, `ClipMedia.persisted`,
         `acquireUrl`/`releaseUrl`); platform views reuse one factory and
         release their elements; the canvas-to-JPEG code is one helper
         (`web_dom.dart`); the TFLite model gets only its own bytes.
       - Clips: the WebM cutter copies slices once instead of spreading
         bytes into lists (output byte-identical); a failed frame grab
         no longer leaves Name subject stuck; the Android player disposes
         a controller that failed or was overtaken by a newer load.
       - Recognition: Auto goes ahead of waiting new clips, and a new clip
         waiting for memory steps out of the queue instead of holding it
         (and Auto) for up to 5 min; searched clips and reference
         embeddings no longer in the log are dropped; checking for
         references no longer sorts the whole log.
       - Kept: the cooldown's clamp of a clock set back stays where the
         cooldown is read (only there can it see the clock went back).
       - Tests: roles retry, silent backoff reset and masked log, masking,
         `MediaUrls`, recorder start failure, pause/resume/flip during an
         open, a throwing frame grab, Auto ahead of a memory wait.
       - Specs: [Sign-in](sign-in.md), [Camera screen](camera.md),
         [Clips](clips.md), [Subject recognition](recognition.md),
         [Android](android.md).

299. **The copies label: just "X copies" or "Not synced".** (2026-10-07)
     - Asked: on the events' copy label, just say "X copies", or "Not
       synced" for zero copies.
     - Changed:
       - The label is "Not synced" when no copy is held beyond this
         device (not in the cloud, no other device holds it; it was "1
         copy — not uploaded yet"), and otherwise "N copies" counting
         every holder, this device included ("1 copy" in the singular).
         A not-synced event shows a cloud-off icon.
       - The event details (clip player) show the same label; the
         holders, listed after the count there before, are in the tooltip
         and screen-reader label, as on the cards (with the live-sync-off
         note).
       - Tests: the label for cloud-only, received-not-uploaded, here-only
         and unknown events; the not-synced card's tooltip; the details'
         label, tooltip and semantics.
       - Specs: [Event copies](event-copies.md), [Events](events.md).

300. **Event details: map, device and Delete event.** (2026-10-07)
     - Asked (voice): in the event detail page, at the end, show the
       event's map and device, and a delete button that deletes the event
       from all devices.
     - Changed: the clip player (the event's details) ends, after Tags,
       with **Where** (a small, still 140 dp map of the event's location
       with a pin, its coordinates and how the position was found; "No
       location for this event" without one), **Device** (the recording
       device's OS icon, ID, "this device" for this one, OS name, and
       signed in its presence dot), and, signed in with the event's
       profile, an error-colored **Delete event** button. It asks "Delete
       this event? It will be hidden on every device."; Delete closes the
       player and a snack bar says "Event deleted on every device". New
       `Persistence.deleteEvent(id, profileId:)` soft-deletes the event
       and the "Is this Rex?" suggestions about its clip the way device
       deletion does (`deletedAt`, out of the event log, uploaded deleted
       and published over live sync; a deleted copy wins and isn't
       resurrected), sharing its code (`_softDelete`); the event's copies
       are forgotten. Any device's event can be deleted, this one's too.
       Not in DEV (no profile), as device deletion. New
       `lib/event_details.dart` (`EventDetailsScope`, `EventMap`,
       `EventDevice`, `DeleteEventDialog`) and
       `test/event_details_test.dart`. Specs: [Clips](clips.md),
       [Events](events.md), [Device deletion](device-deletion.md),
       [Data formats](data-formats.md), [Cloud sync](cloud-sync.md),
       [Event copies](event-copies.md).

301. **The device and profile IDs first in Settings, in two columns.**
     (2026-10-07)
     - Asked: "On the management page, let device ID and profile ID be the
       first thing on the page"; then "make it two columns for the ids to
       save space". The management page is read as Settings, where the
       IDs were (at the very bottom); the Admin tab manages users and
       vouchers, not this device, and has no device ID.
     - Changed: the Device and Profile IDs moved from under the version
       to the very top of Settings, above Location, side by side (Device
       left, Profile right), each a label over its selectable ID, wrapping
       within its column; stacked only when a column would be under 120 dp
       at 1x text (scaled with the font: at 320 dp, two columns at 1x,
       stacked at 2x). Same style (`bodyMedium`, `onSurfaceVariant`). The
       version, health line and Add a device stay at the bottom; the
       health line now sits under the version.
     - Tests: the IDs come first (above the first section), in two columns
       at 320 and 1280 dp at 1x and 1280 dp at 2x, stacked at 320 dp/2x,
       within the screen; the add-device tests read the ID at the top; the
       Log-switch tests scroll Settings at its edge (`scrollSettingsTo`).
     - Specs: [Settings](settings.md), [Navigation](navigation.md).

302. **Capture all requests are system events.** (2026-10-06)
     - Asked: consider "Capture all" a system event: the one without
       video; the clips taken for it can stay marked as Capture all.
     - Changed: the Capture all request (`capture_all`, no video) is no
       longer a grab (`EventTimeline.isGrab`), so Monitoring hides it
       while system events are hidden. The clips each device takes for it
       (`ClipRequested`, trigger `all`) are still grabs, titled "Capture
       all" with the grid icon. Test: `capture_all_test.dart` (a restored
       request isn't a grab). Specs: [Events](events.md),
       [Camera screen](camera.md#capture-all).

303. **Every view change looks the same.** (2026-10-06)
     - Asked: make all navigation transitions equal; the Admin view
       shouldn't change differently, it only needs the role.
     - Changed: Admin (and the Log) were already tabs flipping with the
       same slide (#209). The one view that still changed differently,
       a subject's screen (pushed from Monitoring, with the platform's
       zoom or fade), now slides in sideways like the tabs: the theme's
       page transition is `TabSlidePageTransitionsBuilder` on every
       platform (300 ms, `Curves.ease`, the tabs' own), so any screen
       pushed later moves the same way. Test: `theme_test.dart`. Specs:
       [Navigation](navigation.md), [Subjects](subjects.md).

304. **Better recognition of subjects and object tags.** (2026-10-06)
     - Asked: detection was poor (subjects rarely recognized, objects
       wrongly tagged); improve image recognition on the device, every
       point found: several models together if it helps, bigger crops,
       more frames, taking more time if needed.
     - Found, measured in Python on public datasets with the same models
       and pre-processing (COCO val2017, LFW, Market-1501; see the
       models' README):
       - EfficientDet's anchors were wrong (4 strides across instead of 3
         cells, the largest off-center): boxes a third too big.
       - Faces were cropped from BlazeFace's box, not aligned: LFW pairs
         76 % right (98.7 % aligned); strangers scored where the same
         person should.
       - The look embedder (MobileNetV3) couldn't tell people apart (16 %
         right first on Market-1501), and its scale started above the
         same person's typical score.
       - One unsure frame was enough for an object tag, or a subject tag.
     - Changed: anchors as the model file lists them;
       **EfficientDet-Lite2** (448 px) on the whole frame (squared, not
       stretched) plus overlapping squares along a wide one, merged (small
       people found 13 → 135 of 434 on COCO, box precision 0.73 → 0.83);
       BlazeFace looks around the head first (faces found 241 → 295 of
       336, misplaced 36 → 12); faces **aligned** to MobileFaceNet's
       template and averaged with their mirror image, compared only from
       9 px between the eyes; **OSNet** for people's looks (95 % right
       first), MobileNetV3 on a square for pets; new confidence scales
       (faces 0.30–0.65, people's looks 0.53–0.82); each subject's
       confidence over the clip is their surest face, or else the mean
       of their best 3 frames, tagged or asked about on their best frame; object tags need 2
       frames (or one at 0.7); frames up to **1280 px**, shrunk by
       averaging; 5 people or pets a frame; memory margin 96 MB. The
       models are 26 MB (were 14); a frame takes about three times the
       models' work. Frames stay one a second (Android reads keyframes
       only). Tests: `recognition_test.dart` (anchors, squares, merging,
       averaging, alignment, pooling, object frames), the Chrome real-model
       test (aligned face cosines, a small far person found by a tile).
       Not yet run on a phone. Specs: [Subject recognition](recognition.md),
       [Android](android.md), [Data formats](data-formats.md).

305. **Least-privilege, stage-separated deploys and trustworthy releases.**
     (2026-10-07)
     - Asked: a hardening follow-up to a code review: permissions
       boundaries for the roles CI creates, specific Lambda actions instead
       of `lambda:*`, the prod and RC roles from one definition, RC scoped
       away from prod's CloudFront, ACM and Cognito resources and SAM
       bucket, CI checks that tags are on `main`, RC-only manual RC
       deploys, no "latest" release from another branch, signed tags,
       systemd hardening and a polkit rule for the Raspberry Pi kiosk, a
       postinst that doesn't start the kiosk on its own console, pinned
       devbox, Floci, SAM CLI and Flutter, a CSP for the site, and
       `deploy.sh` saying how to roll back.
     - Changed: `github-deploy.yaml` builds, per stage (`Fn::ForEach` over
       `presence` and `presence-rc`), two deploy managed policies, a
       permissions boundary (`<prefix>-app-boundary`) and a SAM artifact
       bucket (`<prefix>-sam-artifacts-<account>`); roles may be created
       or given permissions only with the stage's boundary, attach only
       `AWSLambdaBasicExecutionRole`, never lose a boundary, and never
       touch the deploy roles or stack. Distributions, certificates and
       identity pools are scoped by a new `presence:stage` tag (added in
       `site.yaml`, `presence_sh/template.yaml`, `identity.yaml`), records
       by domain (prod now too). The templates take `PermissionsBoundary`
       (SAM's `Globals`), `deploy.sh` passes it and the stage's bucket
       (`resolve_s3` dropped), checks both exist, and on failure prints the
       previous live version and the redeploy command. New
       `scripts/tag-stage-resources.sh` tags the existing resources once.
       Deploy, Deploy RC and Release check the commit is on `main`
       (`fetch-depth: 0`); Deploy RC takes only RC tags; manual releases
       off `main` are always prereleases (`--latest=false`);
       `tag-release.sh` signs tags and requires `main` for RCs too; the
       workflows pin Flutter's commit and SAM CLI 1.165.0. `site.yaml` has
       its own response headers policies: a CSP for `/app*` (checked in
       headless Chrome against the live app: `'unsafe-eval'` is needed by
       TensorFlow Lite's Emscripten glue, `'unsafe-inline'` styles by
       Flutter, `blob:` in `connect-src` by clip read-back) and one for
       `/`, `Permissions-Policy`, `X-Frame-Options: DENY`. The kiosk unit
       gets `NoNewPrivileges`, `ProtectSystem=strict`, kernel/cgroup
       protections, `RestrictSUIDSGID`, `LockPersonality`, and loses
       `ProtectHome=yes`, which hid `/run/user` (cage's Wayland socket);
       a polkit rule denies the kiosk user power, network and storage
       actions; postinst only enables the kiosk (and asks for a reboot)
       from tty1 or without systemd. The dev container installs devbox's
       release binary by checksum; Floci is pinned by digest.
     - Deferred: a separate RC AWS account (recommended; HTTP APIs, origin
       access controls, response headers policies,
       `SetIdentityPoolRoles` and health checks can't be separated by
       stage in one account), a dev bucket for local development (it uses
       prod's), and GitHub tag rulesets (documented, need an admin).
     - Specs: [Production deploy](deploy.md), [Release builds](release.md),
       [Raspberry Pi camera](raspberry-pi.md), [Install URL](install-url.md),
       [Auth API](auth-api.md), [Dev environment](dev-environment.md),
       [Local CDN](local-cdn.md).

306. **The home screen split out of `main.dart`.** (2026-10-07)
     - Asked: break up `presence_app/lib/main.dart` (about 1700 lines)
       without changing behaviour.
     - Changed: a pure refactor. `lib/main.dart` keeps `main()` and
       `PresenceApp` (the app's services and their wiring); the home
       screen moved to `lib/home/`: `home_screen.dart` (`HomeScreen`),
       `home_app_bar.dart` (`HomeAppBar`, was `_HomeAppBar`),
       `camera_buttons.dart` (`CameraButtons`, was `_CameraButtons`, and
       `CameraViewMode`), `camera_status.dart` (`CameraStatus`, was
       `_CameraStatus`, and `ReadinessIndicator`), `camera_messages.dart`
       (`CameraMessage`, `CameraMessagePill`, and a new `CameraMessages`
       notifier that holds the message and its 4 s timer, which
       `HomeScreen` kept itself) and `dev_mode_label.dart`
       (`DevModeLabel`). `main.dart` re-exports every public name it had,
       so imports of `package:presence_app/main.dart` still find them.
     - Tests: unchanged; all pass.
     - Specs: [Navigation](navigation.md).

307. **Split `lib/clips.dart` into `lib/clips/`.** (2026-10-07)
     - Asked: a pure refactor, no behaviour change: split the 1,347-line
       `lib/clips.dart` into the model, the timeline card and the player
       dialog, breaking the player's ~300-line `build` into section
       widgets; and share the playback logic the native and web
       `ClipPlayerView`s repeat, only if the load-race fixes stay intact
       and tests prove the two equivalent.
     - Changed: `lib/clips/clip_model.dart` (`VideoClip`, `ClipTrigger`,
       `ClipRequested`, `formatClipTime`), `clip_card.dart`
       (`ClipEventCard`), `clip_labels.dart` (`ClipObjectTags`,
       `OpenAtLabel`, `RemoveLabelButton`), `clip_player_dialog.dart`
       (`showClipPlayer`, `ClipPlayerDialog`, now built from
       `_SubjectsSection`, `_FrameRow`, `_SubjectChip` and `_TagsSection`)
       and `frame_tagger.dart` (`FrameTagger`, was `_FrameTagger`).
       `lib/clips.dart` re-exports them, so importers are unchanged. The
       two `ClipPlayerView`s were left as they are: the web one has no
       tests (the tests run on the VM) and the native one's loading isn't
       exercised (no `video_player` fake), so no test could prove a
       shared controller equivalent; what they share is short
       (`_start`, `_showFull`, `_onClipChanged`), while their loading and
       stale-load guards differ by platform.
     - Tests: unchanged; all pass.
     - Specs: [Clips](clips.md) (new Code section, the player's file).

308. **Split `camera_feeds.dart` (refactor, no behaviour change).**
     (2026-10-07)
     - Asked: split `presence_app/lib/camera_feeds.dart` (1327 lines;
       `CameraRig` mixed the camera's lifecycle, the brightness restart,
       the motion trigger, the cooldown and schedule, and Capture all,
       beside the All grid's widgets) without changing behaviour.
     - Changed: `lib/camera_feeds.dart` (332 lines) keeps
       `CameraFeedsView`, `FeedMessage` and `describeCameraError`, and
       re-exports the rest, so it's still the one import.
       `lib/camera/camera_rig.dart` (698): `CameraRig` (opening, the open
       generation, pause, lost-camera retry, brightness restart, timers,
       `requestClips`). `lib/camera/auto_clip_policy.dart` (138):
       `ClipReadiness`, `AutoClipPolicy` (cooldown end, next scheduled
       clip, its countdown, startup/scheduled due) and `MotionTrigger`
       (frames in a row over the threshold), pure of time and settings.
       `lib/camera/capture_all.dart` (89): `CaptureAll`, the ask and
       answer rate limits and the seen request IDs. `lib/camera/device_grid.dart`
       (249): `DeviceLatest`, `latestByDevice`, `gridColumns`,
       `describeAge` and the grid's cells (`_Cell` is now `DeviceGridCell`,
       `_DeviceImage` `DeviceImage`). `CameraRig`'s constants
       (`motionFramesToTrigger`, `captureAllWithin`, `askAllEvery`,
       `pressAllEvery`, `answerAllEvery`) stay, naming the moved ones.
     - Tests: unchanged and passing; new `auto_clip_policy_test.dart`
       covers `AutoClipPolicy`, `MotionTrigger` and `CaptureAll` alone.
     - Specs: code pointers in [Camera screen](camera.md),
       [Motion clips](motion-clips.md), [Scheduled clips](scheduled-clips.md),
       [Navigation](navigation.md), [Device deletion](device-deletion.md).

309. **Cloud sync split into parts, without a change in behaviour.**
     (2026-10-07)
     - Asked: split `lib/cloud/cloud_sync.dart` (one `CloudSync` class of
       2252 lines) into cohesive parts without changing behaviour, keeping
       its public API; and split `LiveSync._loop` if safe.
     - Changed: `CloudSync` stays the public API and runs the passes;
       its parts are `part of` the same library (they share its private
       state): `_Pass` (`cloud_sync_pass.dart`), `_Fetcher`
       (`cloud_sync_fetch.dart`), `_Uploader` (`cloud_sync_upload.dart`),
       `_Recordings` (`cloud_sync_recordings.dart`), `_LiveBridge`
       (`cloud_sync_live.dart`), `_CopyTracker` (`cloud_sync_copies.dart`)
       and the key helpers (`cloud_sync_keys.dart`). Each part owns its
       own state (damaged objects and wanted clips, uploads under way,
       recording downloads, the live identity, the copy checks).
       `CloudSession`, `CloudBackend` and `AwsCloudBackend` moved to
       `cloud_backend.dart`, exported by `cloud_sync.dart`, so imports
       don't change. `LiveSync._loop` now calls `_connectOnce`,
       `_subscribe`, `_runScheduled` and `_runAlways`; its shared `_wake`
       completer is unchanged.
     - Tests: none changed; `flutter analyze` clean, `flutter test` and
       `flutter build web` pass.
     - Specs: [Cloud sync](cloud-sync.md), [Live sync](live-sync.md),
       [Event copies](event-copies.md).

310. **Device and profile IDs back to one column, last in Settings.**
     (2026-10-07)
     - Asked: move the device ID and profile ID back to one column, and
       make them the last thing on the Settings page.
     - Changed: the IDs left the top of Settings (where #238 put them in
       two columns) for the very end, after the version, the health line
       and Add a device: one centred line each, a bold label then the
       selectable ID (`bodyMedium`, `onSurfaceVariant`), the ID wrapping
       under its label when the line doesn't fit. Location is now the
       first thing on the page. The two-column layout (`_Ids`) is gone.
     - Tests: the settings test checks the IDs are the list's last child,
       below the health line and Add a device, one column, inside the
       screen with no overflow at 320 and 1280 dp, 1x and 2x text;
       `add_device_test` checks Add a device sits between the health line
       and the IDs and scrolls to the IDs to read them.
     - Specs: [Settings screen](settings.md), [Navigation](navigation.md),
       [Add a device](add-device.md).

311. **No delete button in the Camera tab's All grid.** (2026-10-07)
     - Asked: "No need for the delete device button in the camera view;
       only on the profile view is fine."
     - Changed: the All grid's cells no longer have a delete button.
       `DeviceGridCell` lost `onDelete`, `deleteTooltip`, `deleteKey` and
       `deleteRoom` (and its size check); `CameraFeedsView` lost
       `onDeleteDevice`, and `HomeScreen` no longer wires it. Devices are
       still deleted from the account sheet's device list, unchanged.
     - Tests: `device_delete_test.dart`'s two grid delete tests replaced
       by one asserting no cell has a delete button; the account sheet's
       deletion tests are unchanged.
     - Specs: [Device deletion](device-deletion.md),
       [Camera screen](camera.md).

312. **About: Raspberry Pi, and no version.** (2026-10-07)
     - Asked: on the About paragraph, add the Raspberry Pi and remove the
       version.
     - Changed: the paragraph now reads "a phone, tablet, laptop or
       Raspberry Pi"; the open-source line is just "Presence is open
       source:" (the version stays at the bottom of Settings). Specs:
       [About](about.md).

313. **A connectivity indicator in the account sheet.** (2026-10-07)
     - Asked: add a connectivity indicator to the profile page (the
       account sheet). The unattended phone showed as offline on other
       devices because live sync wasn't set up in its build, and nothing
       on it said so.
     - Changed: under the email, a `ConnectivityIndicator`
       ([lib/connectivity.dart](../presence_app/lib/connectivity.dart))
       for this device: a dot and a headline, green only when the auth
       API answers, cloud sync is set and live sync is connected; amber
       when degraded (checking, connecting, idle with the countdown to
       the next connection, live sync off or "isn't set up in this
       build", cloud sync not set up); red when the API is unreachable
       ("Offline: can't reach the server"), cloud sync failed or live
       sync failed. It reuses the health checks
       (`SystemHealth.statusOf` / `liveStatusOf`), asks the auth API
       again when the sheet opens and on the health panel's interval,
       and taps open each check's details. This device's presence dot
       in the devices list now takes the same color and reason
       (`ProfileDevices.thisPresence`). Cloud sync's routine 15 s
       syncing passes stay green rather than flicker amber.
     - Tests: new `connectivity_test.dart`: not set up, connected,
       idle with a running countdown, connecting, failed (with the
       error in the details), the API down then back, live updates, and
       the account sheet at 320 dp with a 2x font (this device's dot
       following the row). `flutter analyze` clean, `flutter test` and
       `flutter build web` pass.
     - Specs: [Sign-in](sign-in.md) (account sheet),
       [Device presence](device-presence.md), [Live sync](live-sync.md).

314. **One Clip button that is also the readiness indicator.** (2026-10-07)
     - Asked: merge the readiness indicator and the grab (Clip) button:
       greenish when ready, yellow during the cooldown with the time left
       in the label, red when disabled or recording a clip.
     - Changed: the separate readiness pill (`ReadinessIndicator`) is
       gone; `ClipButton` (`lib/home/clip_button.dart`) replaces the old
       Clip FAB and carries it. **Green**, "Clip", tooltip "Ready";
       **amber** during the cooldown, "Clip · 4:59" / "Clip · 45 s"
       (the time alone where that doesn't fit, the icon alone with very
       large text), tooltip "Next automatic clip in 4:28"; **red** while
       the latest clip's after part is saving, tooltip "Clip saving…"
       (plus the countdown), now also with automatic clips off
       (`ClipReadiness.recording` is set when ready too); **red-tinted
       and disabled** when no clip can be taken, with the reason as the
       tooltip ("Camera off", "No camera", "Camera starting…", "Camera
       unavailable", "Camera not ready"). Clip used to be hidden then; it
       now always shows with access. Presses during the cooldown and
       while saving still take a clip and restart the cooldown (kept);
       in the All grid a press still asks every device. Colors meet
       4.5:1 on dark and light themes; the countdown is not a live
       region. The status pills keep the health warning, battery,
       temperature and message.
     - Tests: `readiness_test.dart` asserts the button's colors, labels
       and tooltips (ready, saving, cooldown, disabled), contrast on both
       themes, a press while saving, 320 dp with Flip at 1x and 2x text;
       other tests find Clip by its key (`Key('clip')`) and expect it
       disabled, not missing, without a camera or with the camera off.
     - Specs: [Navigation](navigation.md), [Camera screen](camera.md),
       [Motion clips](motion-clips.md), [Scheduled clips](scheduled-clips.md),
       [Sign-in](sign-in.md), [Execution mode](execution-mode.md),
       [Device location](device-location.md), [README](README.md).

315. **Live sync by role: admins always connected, others every 30 s at
     most.** (2026-10-07)
     - Asked: let user roles have different limits on **Connect to live
       sync**: free and premium users default to every 1 min, at most
       every 30 s; admins stay connected.
     - Changed: the app can't tell free from premium users (both are
       members, `presence_user`; vouchers only grant roles, and payment
       isn't built), so every non-admin user gets the same rules. A
       **30 s** step joins the slider (Never, every 30 s, 1, 2, 5, 10,
       15, 30, 60 min, Always: ten steps). How live sync connects is
       `LiveConfig.effective(isAdmin:)` of the saved setting and the
       roles: **admins** (`presence_admin`, so roots too) are always
       connected, whatever is saved; **members** connect as saved, but
       Always (or anything under 30 s) becomes every 30 s, and their
       slider stops at every 60 min. The app applies it at start, on each
       change of the setting, and on each change of the roles (sign-in,
       sign-out, a role granted or taken); the saved setting isn't
       rewritten, so a former admin gets their own choice back (clamped).
       For admins the slider shows Always, locked, with "Always connected
       for admins…".
     - Tests: `effective` for both; the 30 s step and label; a scheduled
       connection every 30 s with the real timings (3 s drain, 30–40 s
       waits, the same persistent session); the slider's range for
       members, a saved Always shown as every 30 s, the locked slider for
       admins; the app switching live when the roles change; the Live
       check's ✅ for an admin and its 30 s countdown.
     - Specs: [Live sync](live-sync.md), [Settings](settings.md),
       [Configuration](configuration.md), [Membership](membership.md).

316. **Device names lead to the device's events in Monitoring.**
     (2026-10-07)
     - Asked: when device names are clicked, navigate to the Monitoring
       view with the search on that device name.
     - Changed: every device name is a button (tooltip "Show this
       device's events"): an event card's device (`EventDeviceTag`), the
       device in an event's details (`EventDevice`), the account sheet's
       device list (`ProfileDevices`) and the All grid's labels
       (`DeviceGridCell.device`). A tap closes what's open over the tabs
       (player, sheet, subject's screen), switches to Monitoring and sets
       the events search to the device's ID through one app-level scope,
       `ShowDeviceEvents` (`lib/device_events.dart`), put by the home
       screen and passed on to dialogs and sheets with `capture`. The
       search now matches device IDs (`eventSearchFields`), and a search
       that is a device's whole ID shows only that device's events on the
       timeline, the count and the subjects map
       (`EventFilters.searchedDevice`, `showDevice`). That replaces the
       separate device filter (`EventFilters.onlyDevice` and its chip,
       `DeviceFilterChip`): the card's device tag now toggles the search.
       Selectable IDs stay selectable (`SelectableText.onTap`). Without
       access the names are plain and do nothing.
     - Tests: new `device_events_test.dart` (account sheet, grid label,
       event details, card; 320 dp; no access; the link's button and
       tooltip); `events_filter_test.dart`, `events_search_test.dart`,
       `subjects_test.dart` and `device_os_test.dart` moved from the
       device chip to the search.
     - Specs: [Events](events.md), [Monitoring](monitoring.md),
       [Navigation](navigation.md), [Sign-in](sign-in.md),
       [Camera screen](camera.md), [Clips](clips.md),
       [Subjects](subjects.md).

317. **The Clip button's tone in its text, discreetly.** (2026-10-08)
     - Asked: the grab (Clip) button's readiness color should be its text
       color, not its background, in discreet colors.
     - Changed: the background is one quiet neutral for every state
       (Gruvbox `bg1` on the dark theme); the state shows in the label and
       icon only, in muted colors: green `#A9B665` ready, amber `#D8A657`
       cooldown, soft red `#EC8F82` saving, warm grey `#B0A08A` disabled
       (was red-tinted). Light theme variants on `#F9F5D7`. All at least
       4.5:1 (tested), dark ones muted (tested). Tests:
       `readiness_test.dart`. Specs: [Navigation](navigation.md),
       [Camera screen](camera.md).

318. **Cameras ordered by activity, with online status.** (2026-10-07)
     - Asked: in the camera section, order the cameras most recently
       active first, with an online or offline indicator if possible,
       checked by pinging over MQTT.
     - Changed: the All grid's other devices are now ordered by activity
       (`byActivity`): live devices first (answered a live-sync ping
       within 90 s), then by when last heard from or last event, newest
       first; ties by device ID. Among live devices their latest event
       decides, so cells don't swap at every ping round. Cells slide to
       their new place (300 ms). The online indicator was already there:
       each cell's presence dot (green live, yellow seen within 24 h, red
       older), from the MQTT pings the grid sends every 30 s. Tests:
       `camera_all_test.dart`. Specs: [Camera screen](camera.md#all-devices),
       [Device presence](device-presence.md).

319. **Easter egg: "do a barrel roll" in the events search.** (2026-10-07)
     - Asked: "lets add an easter egg. if the user searches for "do a
       barrel roll", roll the screen, like google".
     - Changed: typing **do a barrel roll** (or "barrell", any case and
       spacing) in the Monitoring tab's events search spins the whole
       app one turn over 2 s, as Google's search does; once when the
       text becomes the phrase, again on each submit; not during a turn
       or with reduced motion. New `lib/barrel_roll.dart` (`BarrelRoll`,
       wrapped around the app in `MaterialApp.builder`) and
       `test/barrel_roll_test.dart`.
     - Specs: [Events](events.md).

320. **S3 sync only for premium (rbacr); free members sync device to device.** (2026-10-08)
     - Asked: improve role-based access control, starting with cloud (S3)
       sync of events only for premium and admin users; free users sync
       device to device over MQTT. Premium comes from rbacr
       (github.com/prodbytes/rbacr, https://rbacr.nu01.com; its token in
       `.env`), which also decides who is premium at release; free
       members share events and thumbnails; their S3 data is left to
       expire. Also: rbacr in the health checks.
     - Changed: the auth API asks rbacr for the caller's roles in its
       `presence` system (`Rbacr`: 2 s timeout, answers reused 60 s,
       fails closed) and gives `presence_premium` for `premium` or
       `admin` (a linked account shares its owner's). Credentials are
       tagged `tier=premium|free` (Cognito principal tags), and the
       identity role's S3 statements require `premium` (trust policy
       allows `sts:TagSession`; deploy roles may update it). Free
       profiles' app sync never touches S3: it publishes each event over
       live sync with its clip's record and thumbnail (`clip` in the
       message, at most 48 KB), and receivers store it. Tier changes start
       sync over; `AccessDenied` renews credentials once. The account
       sheet and connectivity say Free. RBACR in health: the API's
       `/health` `rbacr` check, `settings.rbacr` in
       `/api/auth/anonymous`, the app's 👮 RBACR card, and the local
       monitor. `deploy.sh` requires `RBACR_TOKEN` (CI: the repository
       secret) and checks `rbacr` in its smoke test. Tests: auth API
       (`RbacrTest`, roles, tagged credentials), app (`free_sync_test.dart`,
       RBACR health). Specs: [Premium and free](premium.md) (new),
       [Membership](membership.md), [Cloud sync](cloud-sync.md),
       [Live sync](live-sync.md), [Auth API](auth-api.md),
       [Profiles](profiles.md), [Health check](health-check.md),
       [Execution mode](execution-mode.md).

321. **The account sheet always shows the user's roles.** (2026-10-08)
     - Asked: always show the user's roles in the profile view.
     - Changed: the account sheet shows, under the email, a chip per role
       (`AccountRoles`): Member, Premium, Admin, Root (another role keeps
       its ID), the role ID as tooltip; "No roles yet" without any,
       "Checking roles…" meanwhile. Tests: `account_sheet_test.dart`.
       Spec: [Sign-in](sign-in.md).

322. **Stricter recognition: higher confidence thresholds.** (2026-10-10)
     - Asked: still too many wrong recognitions; increase the expected
       confidence threshold.
     - Changed: subjects are tagged automatically from **90 %** (default;
       was 85 %; a device left at 85 % moves to 90 %), and asked about
       from **50 %** (was 30 %; also the slider's minimum, so it reads
       50–95 %). Object tags need a score of **0.6** on a frame (was 0.5)
       and 0.8 to count from a single frame (was 0.7); people and pets
       are detected from 0.5 (was 0.4). Tests: `recognition_test.dart`,
       `settings_test.dart`. Specs: [Subject recognition](recognition.md),
       [Settings screen](settings.md), [Configuration](configuration.md).

323. **Bottom navigation, Strava-style layout.** (2026-10-10)
     - Asked: improve the look and feel; instead of the top navigation
       bar, use a bottom navigation bar, as is more common on phones, with
       Strava's UI as the reference for layout and components (keeping
       the Gruvbox colors).
     - Changed: the tabs moved from the app bar to a bottom navigation
       bar (`HomeNavigationBar`, a Material `NavigationBar`): icon over
       label, the open tab filled and in yellow with a bold label, no
       indicator pill, 64 dp, flat with a hairline on top; hidden signed
       out. The app bar now names the open screen, bold and on the left
       (none over the camera), with the account on the right. Tabs no
       longer swipe: only a tap flips. The camera fills the screen above
       the bar. Snackbars float above the bar. Tests: `widget_test.dart`
       (the bar, the screen's name, no swiping), the rest moved to the
       bar. Specs: [Navigation](navigation.md), [Theme](theme.md),
       [Monitoring](monitoring.md), [Membership](membership.md),
       [Sign-in](sign-in.md), [Execution mode](execution-mode.md),
       [Device location](device-location.md), [Camera](camera.md),
       [Subjects](subjects.md).

324. **Settings in grouped sections.** (2026-10-10)
     - Asked: follow-up to the Strava-style layout: group the Settings
       screen's sections.
     - Changed: each Settings section (`SettingsSection`) is a bold
       heading over an edge-to-edge block a step lighter than the page
       (bg1), the controls 16 dp in, 16 dp between groups; the version,
       health line, Add a device and IDs follow on the page. Tests:
       `settings_test.dart` (the groups at 320 and 1280 dp). Spec:
       [Settings](settings.md).

325. **Monitoring as a feed.** (2026-10-10)
     - Asked: follow-up to the Strava-style layout: make Monitoring a
       feed of event cards, with a rounded, filled search field.
     - Changed: each timeline entry is one card (`FeedCard`): the device
       and copies as its header row, the event's own card square inside
       it; cards 12 dp apart (were 4). The events search field is filled
       and rounded with no outline. A new event arriving while reading
       further down now scrolls the list on by the new card's height, so
       the cards being read don't move (taller cards had exposed that
       they shifted down). Tests: `widget_test.dart` (the feed card, the
       search field). Specs: [Events](events.md),
       [Event copies](event-copies.md).

326. **Every role from rbacr.** (2026-10-10)
     - Asked: migrate authorization from the auth API (`presence_api_auth`)
       to rbacr, so everything about authorization is an rbacr call. Roles
       map `free` to member and `admin` to admin; vouchers stay here for
       now (rbacr will get creating and redeeming for another address);
       the old roles table is copied into rbacr.
     - Changed: `Roles` takes every role from rbacr's `presence` system
       (`RBACR_SYSTEM`): `free`, `premium` or `admin` gives
       `presence_user`, `premium` or `admin` `presence_premium`, `admin`
       `presence_admin`, and an rbacr root (its root list) all four with
       `presence_root`. `Rbacr` asks once per email (`POST /api/roles`, no
       `systemId`, so `globalRoles` says root), and grants (`POST
       /api/systems/:id/grants`): an approved membership grants `free`, a
       redeemed voucher `free` or `admin` (its answer lists the app's
       roles that gives). Gone: the root allowlist (`RootDomains`,
       `RootEmails`, `PRESENCE_ROOT_*` in deploy, CI, Floci and `.env`),
       and reading or writing `UserRolesTable`'s roles, which now holds
       only the voucher lockout (and its IAM is cut to that). Without an
       rbacr token nobody has a role: `deploy.sh` requires one (no more
       `RBACR_TOKEN=none`), `/health`'s `rbacr` check fails without it,
       and the app's 🛂 RBACR card warns. The local Floci stack gets
       `RBACR_*` from `.env`. New `scripts/migrate-roles-to-rbacr.sh`
       copies the table's roles into rbacr (dry run by default). Tests:
       `RolesTest`, `RbacrTest`, `MembershipTest`, `VoucherTest`,
       `ProfileTest`, `ProfilesTest`, `UserRolesTest`, app
       `system_health_test.dart`. Specs: [Auth API](auth-api.md),
       [Membership](membership.md), [Premium and free](premium.md),
       [Profiles](profiles.md), [Sign-in](sign-in.md),
       [Health check](health-check.md), [Execution mode](execution-mode.md),
       [Deploy](deploy.md), [Local CDN](local-cdn.md).

327. **Local development on rbacr's RC, prod on GA rbacr.** (2026-10-10)
     - Asked: rbacr already handles root roles; for now, make local
       development use RC rbacr and prod use GA rbacr.
     - Changed: the local Floci stack takes its rbacr from `.env`'s new
       `RBACR_RC_URL` (default https://rc.rbacr.nu01.com), `RBACR_RC_TOKEN`
       and `RBACR_RC_SYSTEM` (`process-compose.yaml`, `05-auth-api.sh`),
       so local grants go to the RC, and the GA token in `RBACR_TOKEN`
       stays for deploys. The local monitor checks the RC's `/health`.
       `scripts/deploy.sh` refuses a prod deploy whose `RBACR_URL` isn't
       https://rbacr.nu01.com. Specs: [Local CDN](local-cdn.md),
       [Auth API](auth-api.md), [Deploy](deploy.md).

328. **Local cloud sync fails: say why.** (2026-10-10)
     - Asked: the local app says cloud sync is failing; check the logs and
       improve them if needed.
     - Found: the local auth API runs in Floci, which has no Cognito
       Identity, so `POST /api/auth/credentials` fails (`GetId ... not
       supported by floci`) whenever `.env` sets an identity pool (a known
       limitation, see [Profiles](profiles.md)). The health monitor still
       said 🪣 aws ✅ "events sync to S3".
     - Changed: the health monitor asks Floci for Cognito Identity and,
       without it, reports 🪣 aws ❌ with the reason and what to do. The
       auth API's cause for an `UnknownOperationException` names the
       emulator and the missing service, and says it works only against
       AWS (the RC or production), instead of "(a local AWS emulator?)".
       Tests: `ProfileTest`. Specs: [Dev environment](dev-environment.md),
       [Profiles](profiles.md).

329. **The account as a bottom-bar tab, called Profile.** (2026-10-10)
     - Asked: move the profile icon to the bottom navigation bar as well,
       and make it open just like the other panes; then call it Profile
       (it was first named Account).
     - Changed: a new last tab, **Profile** (`HomeTab.profile`), shown
       signed in (not DEV): its icon is the user's avatar, ringed in the
       accent color while open, tooltip "Signed in as …"; it opens the
       account sheet's content as a page of the tabs, named "Profile" in
       the app bar. The app bar's account button is gone with access; it
       stays, with its bottom sheet, for a signed-in user without access.
       Sign-out only closes a sheet when there is one. Tests:
       `widget_test.dart` (the tab, its page, sign-out), the tab counts and
       the account-sheet tests moved to the tab. Specs:
       [Navigation](navigation.md), [Sign-in](sign-in.md),
       [About](about.md).

330. **Screen off to save battery.** (2026-10-10)
     - Asked: a good way to save battery on Android; whether the screen
       can be turned off while capture goes on, and if so a button for
       it in the camera view.
     - Changed: capture already went on with the screen off (the capture
       service and its wake lock), but the app kept the screen on. A new
       icon-only **Screen off** button on the Camera tab (Android only)
       covers the app in black, stops keeping the screen on, drops it to
       the lowest brightness and pauses the preview, so the system's
       timeout turns the screen off; a tap brings it back. Tests:
       `screen_off_test.dart`. Specs: [Camera](camera.md),

331. **One health-check line per run.** (2026-10-10)
     - Asked: make the health check script print only one line per run,
       one icon per check with a status flag.
     - Changed: `scripts/health-check.sh` now prints one line per pass:
       the time, then `<emoji> <label> ✅|❌|⚪` per check joined by ` · `
       (as the Settings health line), with no reasons. Follow-up: each
       icon got a short label (`🏠 Index`, `🔌 API`, `👮 RBACR`, …); AWS is ☁️ (as in the
       app's Settings line, was 🪣), so the CDN is 🚚, and RBACR is 👮 (was
       🛂). rbacr's own `/health` got
       its own icon, 💎, apart from the API's 👮 rbacr setting. The pass
       is a `run_checks` function; sourcing the script defines it without
       starting the loop. Specs: [Dev environment](dev-environment.md),
       [Premium and free](premium.md); README sample updated.

332. **Encrypt every image and recording with a key per device.**
     (2026-10-10)
     - Asked: generate a symmetric key for each device together with its
       device ID; encrypt every image with it before it's stored or sent,
       so all images in storage and in transit are encrypted (in the
       spec); event metadata (times, subjects, tags) needn't be. Then:
       delete the existing unencrypted data and events, always encrypt,
       and share the keys with the profile's other devices so they open
       each other's events, through the devices' settings in S3.
     - Changed: an AES-256 key per device, made with the device ID in one
       transaction (`EventStore.deviceIdentity`). Thumbnails, tagged
       frames and recordings are sealed (`SealFormat`: chunked
       AES-256-GCM, the key's device ID in the header) when they're made
       or saved, and opened only in memory (`SealedImage`) or into a
       temporary file deleted after playing or searching (`MediaUrls`
       now tracks files off the web). Native recordings are
       `clips/<id>.sealed`. Cloud sync and live sync move only sealed
       media (S3 type `application/octet-stream`); unsealed images are
       never sent and are skipped when received. Keys: `mediaKey` in
       `devices/<id>/settings.json`, read for the profile's other devices
       on the first pass, hourly and when one is missing; also in each
       live event message (free profiles have no bucket); kept locally in
       `keys`. Unencrypted data is deleted: on the device, when an older
       install gets its key; in the cloud, once per device and profile,
       everything under `events/`, `clips/` and `media/` older than the
       profile's `encryption.json` marker. Infra: `s3:DeleteObject` on the
       profile's folder, `DELETE` in the bucket's CORS. Package:
       `cryptography`. Tests: `media_seal_test.dart`,
       `encryption_test.dart`, and fixtures sealed across the suite.
       Specs: [Media encryption](encryption.md) (new),
       [Devices, users and places](devices-users-places.md),
       [Cloud sync](cloud-sync.md), [Live sync](live-sync.md),
       [Recording and data formats](data-formats.md),
       [Android](android.md).
333. **Feedback and Help.** (2026-10-10)
     - Asked: in the navigation bar, a new view, Feedback and Help, where
       users submit messages; admins see and reply to them.
     - Changed: a **Help** tab (after Settings; the app bar says "Feedback
       & Help", via a new `HomeTab.title`) for signed-in members, not in
       DEV: their conversation with the administrators as chat bubbles,
       with a Message field and Send (`HelpView`, `lib/feedback/`). The
       Admin tab gained a **Feedback** section between the requests and
       the vouchers: every conversation, the latest active first, marked
       awaiting a reply or answered, opening on the conversation and a
       Reply field. Auth API: `FeedbackHandler` with `GET`/`POST
       /api/auth/feedback` (members; 2000 characters, 20 a day, throttled
       1/s) and `GET /api/auth/feedback/threads`, `POST
       /api/auth/feedback/reply` (admins), a new `FeedbackTable` (email +
       sentAt), in the health check's tables and Floci's local routes.
       Members aren't told which admin replied. Tests: `FeedbackTest`,
       `feedback_test.dart`; `roles_test.dart`'s tab indices moved by
       one. Specs: [Feedback and Help](feedback.md) (new),
       [Navigation](navigation.md), [Membership](membership.md),
       [Auth API](auth-api.md), [Health check](health-check.md).

334. **Tell free and premium users apart, and limit their devices.**
     (2026-10-10)
     - Asked: differentiate free and premium users, said clearly with a
       message in the profile screen; free users sync up to 2 devices,
       other devices can sync but their data is hidden and the user is
       asked to sign up by visiting nu01.com; premium users sync up to 50
       devices.
     - Changed: the auth API keeps each profile's devices in the order
       they came (`devices` on the profiles table's item, up to 50):
       `POST /api/auth/credentials` takes the device ID as its body and
       answers with `deviceLimit` (2 free, 50 premium) and `devices`; the
       new `POST /api/auth/profile/devices/remove` takes a deleted device
       off it. The app (`DeviceSlots`, `CloudSync.deviceSlots`) hides the
       events of devices past the limit (`EventLog.visibleDevices`): on a
       device that shows, the others'; past the limit, every other
       device's. They still sync. A device the list doesn't know, while
       there's room, gets the list again (once per device, at most every
       30 s). The
       account sheet has a Free / Premium box under the devices (what
       each gives, a **Sign up at nu01.com** button for Free, a warning
       when devices are hidden) and labels hidden devices; the Monitoring
       tab shows a card with a Sign up button while events are hidden.
       The free sync line is now "Your devices sync with each other
       while online". Local Floci routes the new endpoint. Tests:
       `ProfileTest` (the list, its limit of 50, refusals, removal),
       `device_slots_test.dart` (the slots, the credentials request, the
       event filter, the sync's refresh and release, both messages, the
       account sheet). Specs: [Premium and free](premium.md),
       [Profiles](profiles.md), [Auth API](auth-api.md),
       [Sign-in](sign-in.md), [Monitoring](monitoring.md),
       [Device deletion](device-deletion.md), [README](README.md).

335. **Maintenance mode.** (2026-10-10)
     - Asked: let admins put the system in maintenance mode; while it's
       on, no UI is shown at all, just a sorry message.
     - Changed: a `SystemTable` in the auth API keeps the state
       (`Maintenance`); `GET /api/auth/anonymous` reports it
       (`"maintenance": {"on", "message", "since"}`, off if unreadable),
       and the new admin routes `GET`/`POST /api/auth/maintenance` read and
       switch it (form `on`, optional `message` up to 500 characters). The
       app asks every minute; `MaintenanceGate` (in `MaterialApp.builder`)
       replaces the whole app with `MaintenanceScreen` for everyone but
       admins, who keep the app under a yellow strip. The Admin tab starts
       with a Maintenance mode card (switch, message, Update message).
       `scripts/maintenance.sh` switches it with AWS credentials, for a
       signed-out admin. The deploy smoke test accepts either state; the
       health check lists the new table; Floci gets the two routes. UI
       only: recording and sync go on behind the sorry screen. Tests:
       `MaintenanceTest.java`, `maintenance_test.dart`. Specs:
       [Maintenance mode](maintenance.md) (new), [Auth API](auth-api.md),
       [Membership](membership.md), [Execution mode](execution-mode.md),
       [Production deploy](deploy.md), [Health check](health-check.md).

336. **Commit everything: the local certificates stay out.** (2026-10-10)
     - Asked: commit every pending change, with PRs.
     - Found: a worktree showed `presence_floci/certs` as untracked: the
       main folder's mkcert certificate and private key, linked in. The
       ignore rule (`presence_floci/certs/`) only matched a folder.
     - Changed: `.gitignore` ignores `presence_floci/certs` as a
       folder or a link, so the key can't be committed from a worktree.

337. **Deploy RC failed at its first step: fixed.** (2026-10-10)
     - Found: the `0.6.202610101329-RC` Deploy RC run stopped in "Resolve
       the tag" with `unexpected EOF while looking for matching '`: its
       message `${tag:-main's commit}` has an apostrophe inside a
       parameter default, which bash reads as an opening quote (from the
       hardened workflow, #245).
     - Changed: the message says "the commit on main" instead. Every
       workflow's `run:` scripts now pass `bash -n`. Spec: none (the
       workflow's behavior is unchanged).

338. **Status pills at the top of the camera.** (2026-10-10)
     - Asked: move the pills (battery, temperature, …) to the top of the
       screen, so they're not layered over the buttons.
     - Changed: the camera's status pills (health warning, battery,
       temperature, message) sit top left, 8 px under the app bar, in one
       row that wraps where it doesn't fit (they were bottom left, stacked
       above the buttons on phones). The All grid starts below a row of
       pills (`CameraFeedsView.topInset`). Fixed on the way: the grid
       counted the app bar's height twice (it's already in the body's top
       padding), starting 56 px lower than meant. Tests:
       `device_location_test.dart`, `readiness_test.dart`,
       `camera_all_test.dart`. Specs: [Navigation](navigation.md),
       [Device location and battery](device-location.md),
       [Camera](camera.md).

339. **Keep `.claude/` out of git.** (2026-10-10)
     - Asked: there were many `.claude` changes showing in git; put them
       all in `.gitignore`.
     - Changed: `.gitignore` ignores `.claude/`, and
       `.claude/settings.json` is no longer tracked (each checkout keeps
       its own copy). Agent worktrees under `.claude/worktrees/` no longer
       show as untracked. [.vscode/settings.json](../.vscode/settings.json)
       stops VS Code from listing those worktrees as repositories in Source
       Control, and hides them from the Explorer, search and the file
       watcher. Specs: [Dev environment](dev-environment.md).

340. **Screen off as a mode of the mode button.** (2026-10-10)
     - Asked: make "screen off" an option of the camera's mode button
       instead of a button of its own, so the button flips between Normal
       (one camera), All (all devices), Unattended (the screen off but
       still capturing and syncing) and Stopped (no capturing or any
       activity).
     - Changed: the view button (One / All / None) is the **mode button**,
       Normal → All → Unattended → Stopped → Normal; the Screen off button
       is gone. Unattended is the old screen off (the black cover, and on
       Android the screen let go off); a tap wakes it, still Unattended,
       and it's dark again 15 s after the last touch, so the button can
       move on to Stopped. Stopped is the old None (the camera closed,
       kept across restarts) and now also halts cloud sync, live sync and
       recording downloads (`CloudSync.setHalted`). Specs:
       [Camera](camera.md), [Navigation](navigation.md),
       [Cloud sync](cloud-sync.md), [Android](android.md),
       [Configuration](configuration.md).

341. **No voucher creation form: codes are made in rbacr.** (2026-10-10)
     - Asked: remove the voucher creation form; that will be done in rbacr.
     - Changed: the Admin tab's Voucher codes section has no form any
       more, only the list (with Copy code and Delete) and a line saying
       codes are created in rbacr. Gone with it: `MembershipClient
       .createVoucher`, the code suggestion and season helpers
       (`voucher_code.dart` keeps only the redeem field's length), and
       `AdminView.canCreateAdmins`. The auth API's `POST
       /api/auth/vouchers` stays, for now the only way to make a code.
       Tests: `roles_test.dart` (list and delete, no form);
       `voucher_code_test.dart` removed. Specs:
       [Membership](membership.md), [README](README.md).

342. **No access requests: users subscribe.** (2026-10-10)
     - Asked: remove the access request stuff; users must subscribe to
       become premium.
     - Changed: the Sign up sheet's request form (message, Send request)
       is now "Subscribe": **Subscribe at nu01.com** (opens
       https://nu01.com, or copies the link), with voucher redeem,
       linking another account and Check again kept. The Admin tab has no
       Membership requests section. The auth API loses
       `POST /api/auth/membership` (`MembershipHandler`) and the
       Admin's list, grant and dismiss routes, `MembershipFunction` and
       `MembershipTable` (kept in AWS: `DeletionPolicy: Retain`); the
       name cleaning feedback uses moved to `FeedbackHandler`. Floci's
       routes, the health check's tables and the docs follow. Tests:
       `roles_test.dart` (Subscribe; reload fetches vouchers), the API's
       (requests' tests removed, the rest moved). Specs:
       [Membership](membership.md), [Auth API](auth-api.md),
       [Sign-in](sign-in.md), [Feedback](feedback.md),
       [Local CDN](local-cdn.md), [Navigation](navigation.md),
       [Profiles](profiles.md), [README](README.md).

343. **Feedback and Help straight from the app.** (2026-10-10)
     - Asked: move the feedback conversations to their own DynamoDB table,
       with client-side lookups and no API (part of slimming the auth API:
       health to its own module, vouchers and the start check through
       rbacr, maintenance mode from rbacr, profiles and Cognito kept).
     - Changed: `FeedbackTable` in the presence-user-data stack, one
       conversation per profile (keyed by its Cognito identity ID). The app
       queries, scans and puts there itself with the profile's credentials
       (`DynamoFeedbackClient`, a SigV4 DynamoDB client), `FEEDBACK_TABLE`
       at build time. IAM (`own-feedback` on the identity role): members
       only their own conversation, never the replying admin's email, never
       as an admin; credentials of administrators carry an `admin` tag
       (`POST /api/auth/credentials`, from their own email's roles) that
       lets them read every conversation and reply. The auth API loses
       `FeedbackHandler`, its routes and its table (kept in AWS). Tests:
       `feedback_test.dart` (the DynamoDB client), `ProfileTest`,
       `ProfileBackendTest` (the admin tag). Specs: [Feedback and
       Help](feedback.md), [Auth API](auth-api.md), [Health
       check](health-check.md).

344. **`/health` in its own module.** (2026-10-10)
     - Asked: move `GET /health` out of the auth API into its own module,
       as part of slimming the auth API, keeping its checks, answer and
       status codes so the Route 53 health check keeps working.
     - Changed: new `presence_health/` (Maven project `HealthFunction`,
       Java 25, the auth API's AWS SDK versions; SAM template with its own
       HTTP API), deployed per stage as `presence-health` and
       `presence-rc-health` with the stage's permissions boundary.
       `presence.health.HealthHandler` is the old handler, made
       self-contained, with its tests. It reads the auth API's table names
       from new exports of the auth API stack (`<stack>-UserRolesTable`
       and the other five; `LinkCodesTableName` is a new output) and gets
       the settings and rbacr's URL (never its token) from
       `scripts/deploy.sh`, which deploys it right after the auth API and
       passes its `ApiDomain` to the site. The auth API loses
       `HealthFunction`, its `/health` route and throttle, its `Version`
       parameter and the `HasRbacr` condition. `site.yaml` routes
       `/health` (still uncached) to a new `health` origin
       (`HealthApiDomainName`). Nothing changed in the GitHub deploy
       policies (the stacks, functions and roles are `<prefix>-*`). Not
       deployed into Floci, as before. Specs: [Health
       check](health-check.md), [Production deploy](deploy.md), [Auth
       API](auth-api.md), [Local CDN](local-cdn.md),
       [Premium](premium.md), [Maintenance](maintenance.md),
       [README](README.md).

345. **Deploys may tag HTTP API stages again.** (2026-10-10)
     - Found: the `0.6.202610101630-RC` deploy failed creating the new
       `presence-rc-health` stack: its HTTP API stage needs
       `apigateway:TagResource` (SAM tags it `httpapi:createdBy`), which
       the deploy policies lost when the hardened ones (#245) were merged
       over the older policy that had it.
     - Changed: the stage deploy policy allows `apigateway:TagResource`
       and `UntagResource` on the stage's APIs again;
       `presence-github-deploy` redeployed. Spec: [Production
       deploy](deploy.md) (unchanged rules; the list was incomplete).

346. **Pick the recognition that best tells Suerte from other black cats,
     then run it in the cloud for premium users.** (2026-10-11)
     - Asked: compare popular libraries, frameworks and services on
       `test.local/images/cats` (Suerte, and other black cats; more added
       later, with video stills and HEIC photos converted to JPEG there),
       Amazon Rekognition included; then build a Lambda API with the best
       (DINOv2-L) for premium users, a training check at start and every
       24 h (labels timed, the last training kept in the settings,
       training on enough new labels or enough time), and a separate
       inference API that places the labels on subjects.
     - Measured: MobileNetV3 (the app's), DINOv2 S/B/L, CLIP, SigLIP2,
       MegaDescriptor T/L, MiewID; in a place Suerte was never seen, only
       a classifier per subject over DINOv2-L separated her well (AUC 0.91
       against the black cats). Rekognition's labels only say "Black
       Cat"; Custom Labels and Bedrock's embeddings weren't allowed in the
       account.
     - Changed: [Cloud recognition](cloud-recognition.md), new. The auth
       API gets `RecognitionTrainFunction` (`/api/recognition/status`,
       `/labels`, `/train`) and `RecognitionInferFunction`
       (`/api/recognition/identify`), premium only, DINOv2-L through ONNX
       Runtime (the model fetched into `/tmp` and kept in the bucket's
       `models/`), the `RecognitionTable` and throttles; built by a
       Makefile into their own jar (`RecognitionFunction`); Floci gets
       the routes. The app: tags get `labeledAt`, settings
       `recognition.cloudTrainedAt` and `cloudCheckedAt`; `CloudTrainer`
       checks and trains, `SubjectRecognizer` asks the cloud about up to 8
       crops a clip and keeps the surer verdict; Settings shows the last
       training and **Train now**. Specs: [Subject
       recognition](recognition.md), [Data formats](data-formats.md),
       [Configuration](configuration.md), [Settings](settings.md),
       [Premium](premium.md), [Auth API](auth-api.md),
       [README](README.md).

347. **Launch the app on the connected iPhone.** (2026-10-11)
     - Built a signed release for the iPhone 12 mini (automatic signing
       with the Mac's development identity), installed it with
       `devicectl` and launched it; it runs. Spec: [iOS](ios.md), now
       verified on a physical iPhone (launching, not its features).

348. **Reusable test data, in the repo.** (2026-10-11)
     - Asked: copy the useful test data from the local, ignored
       `test.local/` into a new test data folder, structured and labelled
       so tests can be re-run.
     - Changed: `presence_app/test/data/` holds `cats/suerte` (16 photos,
       6 clips, 31 stills) and `cats/other` (38 photos of other cats), as
       `<species>/<subject>/{photos,stills,clips}/` with `labels.csv`
       (`path,species,subject,kind`). The repo is public, so
       `import.sh` cleans what it copies: metadata and GPS dropped,
       rotation applied, at most 1280 px, clips as H.264 with a keyframe
       a second and no audio, HEIC twins of JPEGs skipped (217 MB → 21
       MB). Spec: [Test data](test-data.md) (new), [Subject
       recognition](recognition.md), [README](README.md).

349. **Sign up only for free members, in the profile view.** (2026-10-10)
     - Asked: in the profile view, only show the sign-up call to a free
       member; a premium or admin account doesn't need it.
     - Changed: the account sheet's plan box (`PlanNotice`) counts an
       admin as Premium (`roles.isPremium || roles.isAdmin`), so its
       "Sign up at nu01.com" button and the sign-up text show only for a
       free member. The auth API already made every admin premium; this
       keeps the profile view right when an admin's roles lack
       `presence_premium`. Test: `device_slots_test.dart`. Specs:
       [Premium and free](premium.md).

350. **Free, Premium or Admin Access in the profile view.** (2026-10-10)
     - Asked: in the profile view, show "Free Access", "Premium Access" or
       "Admin Access" instead of "Member", using the role fetched from
       rbacr.
     - Changed: the roles under the email (`AccountRoles`) start with one
       access chip in place of the Member, Premium and Admin chips. It
       reads the rbacr `presence` role back from the app's roles, as the
       auth API maps them: admin, else premium, else free. Its tooltip
       names it ("rbacr: premium"). Root and unknown roles keep their own
       chips. Tests: `account_sheet_test.dart`. Specs:
       [Sign-in](sign-in.md).

351. **Always merge.** (2026-10-11)
     - Asked: always merge pull requests, and add that to CLAUDE.md.
     - Changed: [CLAUDE.md](../CLAUDE.md) replaces "Merge only when the
       user says so" with "Always merge": a ready PR (tests pass, code
       reviewed) is merged into `main` without asking, and a conflicting
       one is first brought up to date with `origin/main` and retested in
       its own worktree. Specs: [README](README.md) (Workflow).

352. **Slim the auth API: the app asks rbacr directly.** (2026-10-10)
     - Asked: the app gets the signed-in user's roles, maintenance mode
       and voucher redemption straight from rbacr with the user's Google
       ID token; Presence's own maintenance mode and voucher API are
       removed.
     - Changed: `GET /api/auth` is gone. The roles check
       (`HttpRolesClient`) asks, at once, rbacr's `GET /api/me` (own
       roles in the build's `RBACR_SYSTEM`, mapped as `presence.auth.Roles`
       does; a root gets all four) and the auth API's
       `GET /api/auth/profile`, which now also makes the profile at the
       first sign-in and answers `shared` (the membership a linked account
       shares from its owner, computed with the root token); both must
       answer, else denied with the same retries; errors say "Auth API
       HTTP n" or "rbacr HTTP n". Maintenance mode is rbacr's flag (R11,
       R12): asked with each roles check and every minute; the sorry
       screen shows to every signed-in user, admins and roots too, with
       no message or admin strip; signed-out users and DEV never see it.
       Vouchers are redeemed with rbacr's `POST /api/vouchers/redeem`
       (404/409, 402 with or without a percent, 429 messages; a second
       roles check 2 s later; up to 64 characters). Removed:
       `VoucherHandler`/`VoucherFunction`, `AdminHandler`/`AdminFunction`,
       `/api/auth/voucher`, `/api/auth/vouchers` (and `/delete`),
       `/api/auth/maintenance`, `Maintenance`, `SystemTable` (deleted),
       `scripts/maintenance.sh`, `scripts/migrate-roles-to-rbacr.sh`, the
       app's `MembershipClient`, and the Admin tab's maintenance and
       voucher sections; `VoucherTable` and `UserRolesTable` leave the
       stack but are retained in AWS. The Admin tab keeps Feedback (with
       Reload) and adds "Vouchers and maintenance", a link to rbacr.
       `GET /api/auth/anonymous` has no maintenance field (the smoke test
       compares it exactly) and the smoke test checks 401 on
       `/api/auth/profile`, now throttled (burst 50, rate 20). New
       dart-defines `RBACR_URL` and `RBACR_SYSTEM` (`deploy.sh` exports
       the stage's; `make.sh`, `flutter-run.sh` and `android-install.sh`
       default to GA; local web builds use `.env`'s `RBACR_RC_*`; https only).
       `presence_health` imports only the three remaining table exports,
       and `deploy.sh` deploys an existing health stack before the auth
       API (a new stage's after). The site's CSP `connect-src` allows
       the stage's rbacr (`site.yaml` parameter `RbacrUrl`). Floci's
       routes follow. Specs:
       [Auth API](auth-api.md), [Maintenance mode](maintenance.md),
       [Membership](membership.md), [Profiles](profiles.md),
       [Sign-in](sign-in.md), [Execution mode](execution-mode.md),
       [Health check](health-check.md), [Production deploy](deploy.md),
       [Local CDN](local-cdn.md), [Configuration](configuration.md),
       [Premium](premium.md), [Navigation](navigation.md),
       [Feedback and Help](feedback.md), [Cloud sync](cloud-sync.md),
       [Dev environment](dev-environment.md), [README](README.md).

353. **Labels look: round subjects, square tags, edged by confidence.**
     (2026-10-11)
     - Asked: subject labels with a round border and tags with a square
       one; user-made labels (100 % confidence) edged in yellow (the
       theme's main color), detected ones in greys, lighter the higher
       the confidence; every label (subjects and tags) to store its
       confidence with the event.
     - Changed: `EventSubjects` chips are pill-shaped and always
       bordered; `ClipObjectTags` chips are square; both borders come
       from `labelBorderColor` (yellow at 100 %, `#5C5C5C`→`#E0E0E0`
       grey below). Annotations now store `confidence` for every tag: 1
       for manual and confirmed ones (older records read as 1); object
       tags already stored their `score`. Specs: [Clips](clips.md),
       [Subjects](subjects.md), [Subject recognition](recognition.md),
       [Data formats](data-formats.md).

354. **Smaller text in the event's details.** (2026-10-11)
     - Asked: a smaller title, device ID and device OS label in the event
       detail view (the clip player).
     - Changed: the player's title (camera · time) from the list tile's
       default (`titleMedium`, 16 sp) to `titleSmall` (14 sp); the device
       ID from `bodyLarge` (16 sp) to `bodyMedium` (14 sp); the OS name
       from `bodySmall` (12 sp) to `labelSmall` (11 sp). Spec:
       [Clips](clips.md).

355. **Fix: an iPhone clip that never finished; motion while it was off.**
     (2026-10-11)
     - Asked: a manual clip on iOS started but never finished, and motion
       was detected though it was disabled.
     - Found, in the profile's events in the bucket: of the iPhone's first
       8 clips, 6 stayed `partial` (the "before" part only). The iOS
       recorder's `SampleRing.write` fed `AVAssetWriter` one list in
       arrival order and waited on an input that the writer held until
       the other track got data: a deadlock, reproduced on the simulator
       (the old writer hangs; the new one writes the same 15 s in 6 s).
     - Changed: each track fed through `requestMediaDataWhenReady`, and a
       30 s limit per stage (cancelled, the part answers nothing).
       `SampleRingTests` added. Spec: [iOS](ios.md).
     - Motion: no change. After motion was turned off on the iPhone
       (13:10:32), the only motion clip (13:11:21) was the Android
       phone's (`joyous_ultimate_disco`), whose motion is on; motion is a
       per-device setting. The iPhone's own motion clip (12:59:14) came 7 s
       after its first launch, on the defaults (motion on), before it was
       turned off.

356. **Settings: the map the full width, the position under it.**
     (2026-10-11)
     - Asked: in Settings, the location map the full row's width, and the
       position's label and the paste box in a row below it.
     - Changed: the Location section is the map (full width), then the
       position, the paste box (280 px) and Pin in one row; under 520 px,
       the position on its own row and the paste box and Pin on the next.
       The side column (36 % of the width) is gone. Spec: [Device
       location](device-location.md).

357. **Languages: English, Spanish and Portuguese.** (2026-10-11)
     - Asked: internationalization, with a Settings option to pick the
       language; support English, Spanish and Portuguese; create the
       bundles and externalize the strings.
     - Changed: [Languages](i18n.md), new. `flutter_localizations` and
       `gen_l10n` (l10n.yaml), ARB fragments per area in
       `lib/l10n/parts/` merged by `scripts/l10n-merge.py` into
       `app_en/es/pt.arb` (513 messages each), `context.l10n` with an
       English fallback; Settings' **Language** (the device's, English,
       Español, Português), kept as `language.code`; about 50 files'
       visible text externalized, English unchanged; event titles shown
       translated (stored English unchanged); the app bar title shrinks
       instead of overflowing. Specs: [Configuration](configuration.md),
       [Settings](settings.md), [README](README.md).

358. **Upgrade to Premium.** (2026-10-11)
     - Asked: a button on the profile page for free users (not premium
       ones) to upgrade to Premium: on web the Stripe payment page, on
       Android the Play Store subscription, on iOS the App Store's;
       US$20 a month, a week's free trial if possible.
     - Decided (with the user): Stripe on every platform for now. The apps
       aren't in Google Play or the App Store, and a store purchase
       wouldn't reach rbacr, which decides who is premium; rbacr already
       syncs Stripe subscriptions into a `premium` grant (its Q1 to Q3).
     - Changed: the account sheet's plan box, for a free member, says
       "Premium adds cloud backup and up to 50 devices: US$20 a month, the
       first week free." with **Upgrade to Premium** (the Stripe checkout,
       the account's email prefilled and locked, the profile as
       `client_reference_id`) and **Check again**, replacing **Sign up at
       nu01.com**; the Monitoring tab's hidden-devices card's **Sign up**
       became **Upgrade**. The link is the new build setting
       `STRIPE_PAYMENT_LINK` (`.env`, the repository variable in CI);
       unset, the buttons open nu01.com as before. The price and the
       trial are set on the Payment Link in Stripe. The new strings are in
       English, Spanish and Portuguese (`authUpgradePremium`,
       `authUpgrade`, `authPremiumShowsUpTo`). Specs: [Upgrade to
       Premium](upgrade.md) (new), [Premium and free](premium.md),
       [Monitoring](monitoring.md), [Sign-in](sign-in.md),
       [Membership](membership.md), [Configuration](configuration.md).

359. **A payments API: the Premium plans' Stripe links, set by admins.**
     (2026-10-11)
     - Asked: the Stripe link for the monthly subscription
       (https://buy.stripe.com/dRm9AT6F71VfbaN1tl2Ji03) as a setting in the
       Admin tab; the yearly subscription's link (given as the same URL)
       there too; a new API module for payments (Lambda and DynamoDB) with
       configurable Stripe links, used in GA and RC.
     - Changed: [Payments API](payments-api.md), new:
       `presence_api_payments` (stacks `presence-payments`,
       `presence-rc-payments`), a Java 25 Lambda, a DynamoDB table and its
       own HTTP API with a Google JWT authorizer, served under
       `/api/payments/*` (a new CloudFront origin before `/api/*`).
       `GET /api/payments/links` answers the monthly and yearly links;
       `PUT` saves them, for rbacr admins and roots only, each empty or an
       HTTPS stripe.com link. `scripts/deploy.sh` deploys it in GA and RC
       with `STRIPE_MONTHLY_LINK` and `STRIPE_YEARLY_LINK` as defaults (both
       the given link), and smoke-tests its 401. The Admin tab has a
       **Payments** section to edit and save them. The account sheet's
       plan box shows **Premium monthly** and **Premium yearly** (one per
       link) instead of one Upgrade button. The `STRIPE_PAYMENT_LINK` build
       setting is gone. Specs: [Upgrade to Premium](upgrade.md),
       [Membership](membership.md), [Premium and free](premium.md),
       [Sign-in](sign-in.md), [Configuration](configuration.md),
       [Production deploy](deploy.md), [README](README.md).

360. **presence-streamer: a Raspberry Pi camera CLI for premium profiles.** (2026-10-11)
     - Asked: a new module, a CLI for the Raspberry Pi (32- and 64-bit)
       that streams continuously to a profile whose ID it asks for at
       start. It ends for a free profile. For a premium one it records the
       camera with hardware encoding, saves chunks to disk and uploads them
       with rclone to a separate ingest prefix. It looks for subjects on each
       chunk: none (no human or animal), the chunk is deleted; else it's
       stored as an event, as if from a phone. In the binary builds and
       releases. Also asked along the way: answering MQTT like a phone,
       then deferred by the user until streaming is tested.
     - Decided: a profile ID alone can't grant access to a profile's
       folder, so after asking for it the streamer signs in with **Google's
       device flow** (a code entered on a phone). It checks the account's
       profile is the one given, and takes the tier from the auth API's
       credentials. Go, cross-compiled static for armhf (ARMv6, every Pi)
       and arm64. Recording uses rpicam-vid's hardware H.264 (or ffmpeg's
       h264_v4l2m2m for USB cameras; libx264 on a Pi 5, which has no
       encoder), cut by ffmpeg. Detection is YOLOv4-tiny in OpenCV's DNN
       module (`python3-opencv` from apt, on both architectures), on
       keyframes. Chunks are sealed with the device's key, ingested to
       `<identity>/ingest/<device>/`, then moved server-side to `media/`
       with a thumbnail, clip record and a `clip_requested` motion event,
       or deleted. MQTT (live sync) is left for later.
     - Changed: new [presence_streamer/](../presence_streamer) (Go module,
       detector, unit and end-to-end tests), `scripts/streamer.sh` and
       `make streamer` (tarballs and `.deb`s with a service enabled at
       boot, `packaging/streamer/`), the Release workflow's `streamer` job
       and its four assets. The auth API's credentials name the bucket
       (`bucket`), and its JWT authorizer also accepts the device sign-in
       client (`GoogleDeviceClientId` / `GOOGLE_DEVICE_CLIENT_ID` in
       `deploy.sh` and the deploy workflows). The app has a test that opens
       media sealed by the streamer. Needs a Google "TVs and Limited Input
       devices" OAuth client (`GOOGLE_DEVICE_CLIENT_ID` variable,
       `GOOGLE_DEVICE_CLIENT_SECRET` secret) before it can sign in. Specs:
       [Streamer](streamer.md) (new), [README](README.md),
       [Auth API](auth-api.md), [Cloud sync](cloud-sync.md),
       [Recording and data formats](data-formats.md),
       [Release builds](release.md), [Raspberry Pi camera](raspberry-pi.md).

361. **Install the streamer with one command, from the account sheet.** (2026-10-11)
     - Asked: a curl | shell script and URL that runs the streamer, with
       the profile ID passed as a variable or parameter, and a command to
       copy on the profile view to paste on the Raspberry Pi; once run,
       the streamer starts at every boot.
     - Changed: `scripts/install-streamer.sh`, served at
       https://sh.presence.nu01.com/streamer (the CloudFront function maps
       `/streamer` to `streamer.sh`; `deploy-sh.sh` uploads and checks
       both scripts). It takes the profile as its argument (`| sh -s --
       <ID>`) or `PRESENCE_PROFILE`, installs the release's `.deb` for the
       Pi's architecture (armhf or arm64; sha256 required), and runs `sudo
       presence-streamer setup --profile <ID>` on the terminal. That signs
       in, checks Premium and starts the service, which the package
       enables for every boot. The account sheet shows a **Stream from a
       Raspberry Pi** box with the command and **Copy command**, for a
       premium profile (`StreamerCommand`, in English, Spanish and
       Portuguese). Specs: [Install script](install-script.md),
       [Install URL](install-url.md), [Sign-in](sign-in.md),
       [Streamer](streamer.md), [README](README.md).

362. **The streamer's Google sign-in client.** (2026-10-11)
     - Asked: set the "TVs and Limited Input devices" OAuth client's
       credentials (given as Google's client JSON) as the variables, stored
       and used securely.
     - Changed: the repository variable `GOOGLE_DEVICE_CLIENT_ID` and the
       repository secret `GOOGLE_DEVICE_CLIENT_SECRET` are set (the secret
       through `gh secret set` on stdin, never on a command line), and both
       are in the private `.env` (git-ignored, mode 600) for local builds
       and deploys. Checked against Google's device flow. The release
       builds and the auth API's deploy pick them up from the next tag.
       Specs: [Streamer](streamer.md).

363. **A privacy policy at /privacy and terms of service at /tos.**
     (2026-10-11)
     - Asked: using the index component, compose and serve a privacy
       policy at `/privacy` and terms of service at `/tos`.
     - Changed: [Privacy policy and terms of service](legal.md), new:
       `presence_index/site/privacy/index.html`, `site/tos/index.html` and
       `site/legal.css` (no scripts), written from what Presence does
       (its data, AWS, Stripe, rbacr, encryption, retention, recording
       consent, Premium's terms). `site.yaml`: a CloudFront Function
       (`<stack>-pages`) maps `/privacy` and `/tos` to their `index.html`,
       and the index's CSP allows `style-src 'self'`. `scripts/deploy.sh`
       uploads all of `site/` (not `app/`) and smoke-tests both pages.
       Specs: [Site index](site-index.md), [Production deploy](deploy.md),
       [README](README.md).

364. **A barrel-roll prompt in `prompts/`.** (2026-10-11)
     - Asked: run `prompts/do-a-barrel-roll.md` (sync git, merge all PRs,
       check out main, rebuild, restart local services, update and
       relaunch the USB devices), committed on `main` locally.
     - Changed: the prompt file moved to its own PR, as nothing is pushed
       to `main` directly. No spec change: it's a shorter list than
       CLAUDE.md's "Do a barrel roll", without releases.

365. **The streamer: no detection on a Pi under 2 GB; the cloud searches.** (2026-10-11)
     - Asked: disable on-device detection when the system has less than
       2 GB of RAM. Then, when asked what to do with the chunks instead:
       upload them to S3 and delete them from the device, tag them on
       the server, run the cloud recognition, and delete from S3 those
       with no human or animal.
     - Changed: `--detection auto|local|cloud`. `auto` picks the cloud
       below 1.5 GiB of `MemTotal`, since 2 GB boards report a little under
       2 GiB. In the cloud mode the Pi uploads each chunk and then its job
       (`<clip>.ingest.json`: the clip record and event a phone would
       store), deletes the chunk, and needs no OpenCV: it moved to
       Suggests, and the install script adds it only from 2 GB. A new
       module, **presence_ingest**, is a Python 3.13 Lambda on arm64 that
       the user-data bucket notifies of each job. It opens the chunk with
       the device's key from its settings, runs the same YOLOv4-tiny
       search, and either deletes it or stores it as the profile's event
       with object tags. It trusts only the job's key. `deploy.sh`
       deploys it between two user-data deploys (the notification), and
       the Deploy workflows set up Python. The model list is shared
       (`presence_streamer/detector/models.txt`, `scripts/models.sh`).
     - Found on a real Pi Zero W (now reachable for tests):
       - the camera's raw H.264 lost real time when frames dropped, so
         the camera now sends MPEG-TS;
       - ffprobe took about 4 s a chunk there, so lengths now come from
         ffmpeg's segment list.
       With 30 s chunks the Zero keeps up even uploading everything. The
       cloud detector, in AWS's Lambda image, opened and searched the
       Zero's real chunks.
     - Reviewed before the commit. The detector now opens only MP4s
       (OpenCV's FFmpeg limited to local files and the MP4 demuxer), at
       most 1080p and 5 minutes, gives up before its timeout, and empties
       its work folder first. Jobs that can't be written are refused up
       front, and the recorder's segment list is read incrementally and
       pruned. Left as limitations: the account's Lambda quota (10) allows
       no reserved concurrency, ingest's deleted versions stay 30 days, and
       the detector's role reads every profile's keys. Specs: [Streamer](streamer.md),
       [Production deploy](deploy.md), [Install script](install-script.md),
       [Cloud sync](cloud-sync.md), [Recording and data formats](data-formats.md),
       [README](README.md).
366. **The streamer: no motion, no upload.** (2026-10-11)
     - Asked: filter out, on the device, chunks without any motion (above
       5 %), to save on S3.
     - Changed: before anything is uploaded, ffmpeg decodes each chunk's
       keyframes (one a second) at 64×48 gray. The highest motion score
       between consecutive ones is the app's: the share of pixels changed
       by more than 24/255, the median change taken off. At 5 % or less
       the chunk is deleted on the Pi (`--motion-min`, 0 turns it off).
       Verified on the Pi Zero: a still scene's chunks scored 0.0 % and
       never reached S3, and its ffmpeg passes the motion test. Specs:
       [Streamer](streamer.md), [README](README.md).

367. **The streamer's profile: an environment variable, or the account's.** (2026-10-11)
     - Asked: let the profile ID be an environment variable set before
       running; when it isn't set, fetch it after the sign-in.
     - Changed: the streamer no longer asks for the profile. It takes
       `PRESENCE_STREAMER_PROFILE` (or `--profile`), else the saved one,
       else, after the Google sign-in, the signed-in account's own profile
       (`GET /api/auth/profile`). The install script takes the profile
       optionally (argument, `PRESENCE_PROFILE` or
       `PRESENCE_STREAMER_PROFILE`), and without one sets up the account's.
       Specs: [Streamer](streamer.md), [Install script](install-script.md),
       [README](README.md).

368. **The install scripts' checksums (found installing the streamer on the Pi).** (2026-10-11)
     - Asked: install the streamer on the Raspberry Pi and verify clips
       flow. The live installer stopped: "couldn't get the checksum from
       GitHub".
     - Changed: GitHub's release API pretty-prints its JSON for curl, and
       both `scripts/install.sh` (the kiosk) and
       `scripts/install-streamer.sh` looked for compact `"name":"…"`
       fields, so they never found an asset's `digest`, and the installs
       that require one (kiosk, streamer) stopped. They now strip the
       JSON's whitespace first. On the Pi, both scripts found the streamer's
       and the kiosk's digests of 0.6.202610111933-GA, as GitHub lists them.
       Earlier tests had missed it: their fake curl answered compact JSON.
       Specs: [Install script](install-script.md).

369. **The streamer's command, with the profile, in the profile panel.** (2026-10-11)
     - Asked: the profile should be the signed-in user's; the profile
       panel should give the user the curl | sh command to stream,
       including the profile ID.
     - Already so: the account sheet's **Stream from a Raspberry Pi** box,
       under the plan, shows `curl -fsSL https://sh.presence.nu01.com/streamer | sh -s -- <profile ID>`
       with the signed-in account's profile and **Copy command**, for a
       premium profile (request 361). Without a profile the streamer takes
       the signed-in account's own (request 367), and with one it checks
       the account is that profile's.
     - Changed: released 0.6.202610112020 (RC and GA), so the install URL
       serves the installer with the checksum fix (request 368). Until then
       the command stopped at "couldn't get the checksum from GitHub".
       Specs unchanged.

370. **Local cloud sync on Floci.** (2026-10-11)
     - Asked: fix the local health line's ☁️ AWS ❌ (check the live AWS
       setup and fetch any IDs: `.env` already matched it; the cause was
       Floci's missing Cognito Identity); then, rather than giving the
       local stack real AWS credentials, run it all on Floci.
     - Found: Floci emulates S3 (over HTTPS, with CORS per bucket), STS
       and an MQTT broker (`ws://localhost:4566/mqtt`, verified with the
       app's own client), but not Cognito Identity's `GetId`,
       `GetOpenIdTokenForDeveloperIdentity` or `GetCredentialsForIdentity`.
     - Changed: [Local cloud](local-cloud.md), new. The auth API's
       `LocalCloud` parameter (`LocalCloudBackend`: identities from the
       Google subject, credentials in the answer; `deploy.sh` passes
       `false`); the app uses the answer's credentials, S3 path-style on
       `AWS_ENDPOINT`, and `ws://` IoT endpoints (the MQTT clients take
       the URL's port); `dart-defines.sh`'s `PRESENCE_LOCAL_CLOUD=1`
       (`flutter-web.sh`'s default); Floci's `03-local-cloud.sh` makes the
       bucket; the health monitor's ☁️ AWS is ✅ with it. Specs: [Dev
       environment](dev-environment.md), [Profiles](profiles.md), [Live
       sync](live-sync.md), [Feedback](feedback.md), [README](README.md).

371. **The event card's indicators: copies, the cloud, recognition.** (2026-10-12)
     - Asked: the recognition pipeline doesn't seem to work well, so change
       the indicators at the top right of the event card in the Monitoring
       view. The copies indicator shows just the number, with no "copies"
       label, and doesn't count the cloud (S3). The cloud gets a separate
       indicator icon, gray (disabled) when not synced and the theme's
       primary color when synced. A new indicator says whether recognition
       ran thoroughly and completed, even with no tags, telling "none" from
       "empty" for subjects and tags.
     - Changed: `EventIndicators` (cards and the clip player): the
       recognition indicator, the cloud (`cloud_done` in primary, or a
       crossed-out cloud disabled), and the copies (an icon and the number
       of devices; holders in the tooltip). Each clip event now records
       when its search for people and pets ran to the end, as
       `subjectSearch: {outcome, at}` (`searched`, `allTagged`,
       `noReferences`), synced. With `objectTags` (absent: not searched;
       empty: nothing seen), the recognition indicator is primary when both
       ran, plain when one did, and disabled when neither. Its tooltip says
       each part: not searched, searched with nothing found, or what was
       found. In English, Spanish and Portuguese. Specs: [Event
       copies](event-copies.md), [Subject recognition](recognition.md),
       [Recording and data formats](data-formats.md).

372. **Breeds and coats in cloud recognition.** (2026-10-12)
     - Asked: add labels to the server-side recognition: the best framework
       to name breeds and looks (a black cat, a Persian, this or that kind
       of dog), run in parallel with subject recognition so neither stops
       or waits for the other, each updating the event when it answers.
     - Measured: on the Oxford-IIIT Pet test set (1110 photos, 37 breeds),
       SigLIP2 base zero-shot named 94.5 % of breeds, SigLIP2 SO400M
       95.7 % (5× slower), a DINOv2-L classifier learned on Pet 95.6 %
       (and no coats). SigLIP2 base chosen: open labels (coats need no
       pictures to learn from), fast. As run in Lambda (int8, with house
       cats and coat-defined breeds never named as breeds), a breed on 64 %
       of Pet's photos, right 98 %; 1 breed on 72 house cats; Suerte "black
       cat" on 89 of 90 crops.
     - Changed: `POST /api/recognition/describe` (`RecognitionDescribeFunction`,
       `DescribeHandler`, `Siglip2`, `PetLabels` with 132 labels made by
       `tools/pet_labels.py`), premium only, no training, keeps nothing;
       `ModelFile` takes a model's source (DINOv2, SigLIP2). The app sends
       up to 8 cats and dogs a clip (`FrameAnalysis.pets`,
       `CloudDescriber`) beside identify, sets the device's object tags
       first, and adds the answer's labels (`ClipAnnotations.addObjects`).
       Floci routes it. Verified in the Lambda Java 25 image: 6.7 s cold
       (fetching the model), 1.1 s warm for 8 crops. Specs: [Cloud
       recognition](cloud-recognition.md), [Subject
       recognition](recognition.md), [README](README.md).

373. **Copies: the cloud isn't one.** (2026-10-12)
     - Asked: make sure S3 doesn't count as a copy, only devices, with S3
       shown separately.
     - Already so on `main` (request 371): the copies number counts the
       devices holding a copy, this device included (the user chose that
       over other devices only), and the cloud has its own icon (primary
       when synced, disabled when not). Production still ran the release
       before it. Changed: released 0.6.202610121614 (RC and GA). Specs
       unchanged.

374. **The APIs answer only through the site.** (2026-10-12)
     - Asked: the best way to make sure API calls come from the app's own
       interface, with no external API calls for now; then, rather than a
       key the app fetches at start (which a script could fetch the same
       way), the CloudFront origin secret, in effect an origin access
       identity for the APIs.
     - Changed: [Origin check](origin-check.md), new. CloudFront adds
       `x-presence-origin-verify` (the `OriginSecret` parameter of
       `site.yaml`) to the auth, payments and health origins; every API
       handler checks it first (`OriginCheck`, 403 without it).
       `deploy.sh` derives the secret from `RBACR_TOKEN` and the stage
       (or takes `ORIGIN_SECRET`), has the APIs enforce it only once the
       site sends it (`OriginVerified`), and then smoke-tests that their
       own hosts answer 403. The app and presence-streamer are unchanged
       (they call through the site). Takes effect from the second deploy.
       Specs: [Deploy](deploy.md), [Health check](health-check.md),
       [README](README.md).

375. **The streamer with a stream key: no Google sign-in.** (2026-10-12)
     - Asked: stream straight to the profile without Google or roles: copy
       one command from the profile view, with the device ID and an
       authorization key checked when it runs, and paste it on the Pi,
       headless too, uploading to S3.
     - Changed: [Streamer](streamer.md#the-stream-key). The auth API's
       `POST /api/auth/profile/stream-key` (a member: a device's key, its
       hash kept in the new `StreamKeysTable`, the profile linked to its
       identity) and `POST /api/auth/stream/credentials` (no authorizer:
       the key, profile and device give the profile's credentials, tiered
       by the owner's roles, with the key maker's `userId`); deleting the
       device revokes its key. The streamer's `--profile`, `--device-id`
       and `--key` (setup checks the key, keeps it, needs no terminal;
       renewals use it; a refused key stops it, exit 2), and credentials
       the auth API gives itself (the local stack). The installer's
       `--profile … --device-id … --key …` form. The app's **Create
       command** in the Raspberry Pi box (a new device ID and its key,
       shown once). The tier still comes from rbacr: S3 accepts only
       premium credentials. Specs: [Install script](install-script.md),
       [Auth API](auth-api.md), [README](README.md).

376. **Fix: the deploy stopped at an empty origin secret.** (2026-10-12)
     - Found shipping the stream key (0.6.202610121632): both deploys
       failed at the health stack, `sam deploy` refusing
       `OriginSecret=` ("not a valid format"). On the first deploy with
       the origin secret the APIs don't enforce it yet, so its override
       was empty.
     - Changed: `scripts/deploy.sh` leaves the `OriginSecret` override out
       while it's empty (the templates' default, empty, applies) and
       passes it once the site sends the secret. Spec: [Production
       deploy](deploy.md) unchanged (it already says the APIs enforce it
       from the next deploy).

377. **The cloud indicator's third state: archived.** (2026-10-12)
     - Asked: the cloud sync indicator has three states: grayed out
       (disabled) when not synced yet, the primary color when synced, and
       the secondary color when deleted (from the device) and archived in
       the cloud, which is the goal.
     - Changed: `EventCloudBadge` is disabled with no copy in the cloud,
       primary (Gruvbox yellow) when the cloud and this device both hold
       one, and secondary (Gruvbox aqua) when only the cloud does: "Archived
       in the cloud (not on this device)", in English, Spanish and
       Portuguese. Specs: [Event copies](event-copies.md).

378. **A spinner while more events load.** (2026-10-12)
     - Asked: in the monitoring screen's list of events, show a loading
       spinner while more events are being loaded.
     - Changed: `EventLog.loading` is up while the history restores from
       storage and while a cloud sync pass fetches the history (the first
       pass, then hourly: `CloudSync.fetchingHistory`). The timeline then
       shows a small spinner below its last card, or a centered one in
       place of "no events" while it has none yet. Tests that launch the
       app now give it in-memory storage, so its restore ends. Specs:
       [Events](events.md), [Cloud sync](cloud-sync.md).

379. **Tappable event indicators.** (2026-10-12)
     - Asked: make the event card's indicators a little larger; tapping
       the recognition indicator re-runs recognition on the event, the
       cloud indicator puts it in or deletes it from S3, and the copies
       indicator tries to sync a copy of the event to every device.
     - Changed: the indicators are 20 dp icons (from 16), at least
       40 × 32 dp, each a button with a spinner while it works and a
       snack bar saying how it went; their tooltips end with what a tap
       does. Recognition runs again, object tags included
       (`recognizeNow(again: true)`). The cloud uploads an event not in it
       at once, or, once confirmed, deletes it from the bucket and keeps
       it out (`offcloud:<id>`) until put back. The copies put it in the
       cloud if needed and publish it again over live sync, so the other
       devices fetch and ack it; one that has it gives failed recording
       downloads another try. In English, Spanish and Portuguese. Specs:
       [Event copies](event-copies.md), [Subject
       recognition](recognition.md), [Cloud sync](cloud-sync.md).

380. **Every subject on the map, at their latest event.** (2026-10-12)
     - Asked: in the map, show the latest event for each subject, all
       subjects on the map.
     - Changed: the Monitoring map (`SubjectsMap`) now has one solid dot
       per subject, in their color, at their latest event that has a
       location, however old (it used to draw up to `mapEvents` fading
       dots per subject, so a subject whose latest events had no location
       was left off). It is fitted to show every subject (it used to open
       close up on the newest event, leaving subjects farther than 300 m
       out of view) and fitted again as dots change until moved by hand.
       A device searched for narrows the events list only; the map keeps
       every subject. Tapping a dot still opens its event, a name the
       subject. Specs: [Monitoring](monitoring.md), [Subjects](subjects.md),
       [Settings](settings.md).

381. **Delete from the card, and Delete all.** (2026-10-12)
     - Asked: in the event card, beside the indicators, a delete icon to
       delete it from there; in the top row, the search's, a Delete all
       aligned to the far right.
     - Changed: each card the signed-in profile can delete has a small
       delete icon at the right end of its header, after its indicators,
       which asks as the details' Delete event does. The Monitoring top
       row ends, at the far right, with a Delete all icon button that
       deletes the events shown (all of them, or only those a search or
       filter shows) after asking "Delete N events?";
       `Persistence.deleteEvents` deletes them in one pass. New strings in
       English, Spanish and Portuguese. Specs:
       [Device deletion](device-deletion.md), [Monitoring](monitoring.md),
       [Events](events.md).


382. **Grey borders for recognition's labels.** (2026-10-12)
     - Asked: auto-recognized tags and subjects should have greyscale
       borders; only tags and subjects the user authored should be
       colored. The first automated recognition was colored.
     - Changed: a label's border color now follows who made it, not its
       confidence. `labelBorderColor` takes `authored`: yellow (the
       theme's main color) only for manual or confirmed tags; recognition's
       subjects and object tags are grey, lighter the surer, even at
       100 % (before, a recognition at 100 %, such as an object tag
       scoring 1, was edged yellow). Specs: [Clips](clips.md).

383. **The Raspberry Pi in the device list before its first event.** (2026-10-12)
     - Asked: the streamer's device wasn't in the account sheet's device
       list.
     - Found: the list came from the profile's events only, and the Pi
       (`swift_gentle_otter`) had none yet, though the auth API listed it.
     - Changed: the list also takes the auth API's devices
       (`DeviceSlots.devices`), with no OS or latest event until one comes.
       Spec: [Sign-in](sign-in.md).

384. **The streamer in low light.** (2026-10-12)
     - Asked: the Pi's events didn't show after walking past it at night;
       make it better in low light, if there's a way.
     - Found on the Pi Zero (a dim room, mean luma 10/255): every chunk of
       someone walking past scored under 1 % motion (5 % needed), since
       the app's step, 24/255, is more than a dark scene changes; so none
       reached the detector.
     - Changed: [Streamer](streamer.md). The motion step follows the light
       (a quarter of the mean luma, 4 to 24; a still dark scene measured at
       most 1.7 % with 4); 15 fps by default (twice the exposure, measured);
       both detectors brighten dark frames (gamma, then CLAHE) before the
       search, which on 54 darkened cat photos found 22 subjects instead of
       14 (23 in full light; gamma alone 10).

385. **Device sync: a phone's clip missing on the web, and a Sync button.** (2026-10-12)
     - Asked: a photo taken on the phone didn't show on the web; make sure
       device sync is right; a Sync button at the top of Monitoring that
       asks every device to sync; an event grabbed or changed is updated
       on every device.
     - Found: the iPhone's clip events and clips were in the bucket (S3).
       A clip event's record goes up before its clip record (that one only
       once the clip completes); a web pass in between kept the event as
       "Clip recording missing" (hidden) and never looked for its clip
       again until the event changed or the hourly full fetch.
     - Changed: [Cloud sync](cloud-sync.md): such a clip is wanted, and
       looked for at each pass for about ten minutes, so the event shows
       with it as soon as it's up. [Monitoring](monitoring.md): the Sync
       button (a full pass here, and a `sync` request to the other
       devices over [live sync](live-sync.md), which run one too). Changes
       to events (tags, grabbed frames, deletions, a clip completing) were
       already published and fetched by ETag; a changed event now brings
       its clip too through the same retry.

386. **Startup clips are system events.** (2026-10-12)
     - Asked: make startup grabs a system event (hidden by default).
     - Changed: `EventTimeline.isGrab` leaves out `ClipRequested` with
       `ClipTrigger.startup`, so a start's clip shows only with "Show
       system events" on; Clip button, motion, scheduled and Capture all
       clips are still grabs. Spec: [Events](events.md).

387. **A brain for recognition on the event card.** (2026-10-12)
     - Asked: change the recognition icon on the event card, since the
       magnifying glass is already the search's; a brain, an eye or
       anything else.
     - Changed: the recognition indicator is a brain (`Icons.psychology`,
       filled once it ran, outlined until it has), not
       `manage_search`/`search_off`; an eye already means hidden. Spec:
       [Recognition](recognition.md).

388. **Bigger, spaced event indicators.** (2026-10-13)
     - Asked: the card's indicators are still a bit hard to click; a
       little bigger and further apart, not too much.
     - Changed: 22 dp icons (were 20), targets at least 44 × 36 dp (were
       40 × 32), 4 dp between them (none before). They keep their size on
       a narrow card: the device's name gives way instead (the indicators
       aren't `Flexible` any more), which fits a 320 dp phone. Spec:
       [Event copies](event-copies.md).

389. **Recognition for an iPhone's clips.** (2026-10-13)
     - Asked: the recognition indicator is never on; make sure it's right.
     - Found: in the profile's events in the bucket, the web's clips had
       both object tags and a subject search (indicator on), the Pi's
       streamer clip object tags only (partial, by design), and every
       iPhone clip neither: iOS can't run recognition yet, and synced clips
       were never recognized elsewhere. The indicator itself was right.
     - Changed: [Recognition](recognition.md): a device that can recognize
       (web, Android) queues the synced clips of a device that can't (iOS)
       like its own new ones (under a day old, unsearched), and the result
       syncs back to every device.

390. **Settings: the device's memory, and labels apart from values.** (2026-10-13)
     - Asked: at the bottom of Settings, how much memory is available to
       the device, in parentheses after its name; the "Device" and
       "Profile" labels a different color from their values.
     - Changed: the Device line ends with its memory ("1.2 GB free" on
       Android and Linux, "about 8 GB" in Chromium, nothing where the
       platform doesn't say; `DeviceMemory`); the labels are in the accent
       color, the IDs in the plain text color. Spec: [Settings](settings.md).

391. **Shorter tab labels.** (2026-10-13)
     - Asked: shorter words for the long nav bar labels.
     - Changed: **Monitoring** is **Events** (Spanish and Portuguese
       **Eventos**, were Monitoreo and Monitorar) and **Settings** is
       **Setup** (Spanish and Portuguese keep Ajustes), in the nav bar,
       its tooltips and the app bar. Spec: [Navigation](navigation.md).

392. **Recognizing Suerte: the Pi's clips, and the cloud's labels.** (2026-10-13)
     - Asked: the cat isn't recognized, neither subject nor tags; the
       indicator is always grey and not clickable; check the threshold;
       the latest black cat event should have the subject "Suerte" and the
       tag "black cat".
     - Found: the latest cat clips were the Pi streamer's, tagged by its
       cloud detector only (YOLOv4-tiny: "cat" 0.89 once, "bear" 0.76 for
       the black cat in the dark), never searched for subjects: synced
       clips were only recognized elsewhere when an iPhone's. Cloud
       recognition held no label: the iPhone ran the training check at its
       start (08:06), couldn't crop (no models on iOS), and trained an
       empty model, which then waited 7 days. Suerte is tagged on 6 clips.
       The indicator was right: grey for partial and not run, and not
       clickable on iOS, where recognition can't run.
     - Changed: [Recognition](recognition.md): every synced clip without a
       subject search is recognized on a device that can (objects looked
       for again, with breeds and coats); [Cloud
       recognition](cloud-recognition.md): only devices that can crop run
       the training check, no crop means no training, and labels the API
       lacks count as new (an empty model trains again at once).

393. **The Clip button red while a clip is being taken.** (2026-10-14)
     - Asked: the grab button a different indicator color while the clip
       is being taken (its "after" seconds).
     - Changed: in that state (`ClipTone.recording`, as before: the latest
       clip's "after" part not saved yet) the whole button is red
       (`#CC241D`, `#9D0006` on a light theme) with a pale label and icon;
       it was only a soft red label on the neutral background, close to
       the cooldown's amber. Specs: [Camera](camera.md),
       [Navigation](navigation.md).

394. **The recognition indicator: spinner, then done or failed.** (2026-10-14)
     - Asked: the card's indicator, tapped, a spinner while it runs, then an
       icon when finished or failed, told apart.
     - Changed: after a tap the indicator keeps a failure: an error icon
       in the error color, its tooltip the reason, until the next tap;
       done, the brain shows the result. (The spinner was there.) Spec:
       [Recognition](recognition.md).

395. **Hide or show a device's events instead of deleting it.** (2026-10-14)
     - Asked: in the Profile view's device list, the button should not
       delete but only hide or show the device's events; then the device
       name labels a little smaller, as they broke on a small phone; then
       update the iPhone.
     - Changed: the delete button became an eye button on every device's
       row (this one's too) that hides or shows its events on this device
       only, remembered across restarts; nothing is deleted and the device
       stays listed. The delete dialog and its strings went. Device IDs in
       the list are `bodyMedium` (14 sp), not `bodyLarge`. Specs:
       [Hiding a device](device-hiding.md) (new),
       [Device deletion](device-deletion.md), [Sign-in](sign-in.md),
       [Devices, users and places](devices-users-places.md),
       [Camera](camera.md), [Premium](premium.md).

396. **Builds from a worktree lost the Google client ID.** (2026-10-14)
     - Asked: the iPhone app said its Google ID isn't configured, just
       after working; find what broke, fix it, and do a barrel roll.
     - Cause: the iPhone build was made in a git worktree, which has no
       `.env` (not committed); `dart-defines.sh` only noted it and built
       without the Google client IDs. The web RC/GA (built by CI) weren't
       affected.
     - Changed: `dart-defines.sh` falls back to the main checkout's `.env`
       in a worktree. Spec: [Configuration](configuration.md).

397. **Recognition on the iPhone, and the card's spinner until the server answers.** (2026-10-14)
     - Asked: tapping the recognition indicator on an event card did
       nothing; recognition is the most important part of the app, so make
       it work, make it clear that it ran and whether it went well, and
       let it be run again, to find the cat. Then: keep the spinner while
       the server side runs, and show success or failure when it answers.
     - Cause: the iPhone had no recognition (no frame sampler in Swift),
       so the indicator wasn't tappable there and its clips were never
       searched on it.
     - Changed: iOS recognizes, as Android does: `keyframesAt` and
       `encodeJpeg` in Swift, the LiteRT runtime on iOS. A tapped
       indicator's spinner now also waits for the cloud's breeds and
       coats, which join the result; if they don't answer, it ends in the
       error icon ("Cloud recognition didn't answer"). Specs:
       [Recognition](recognition.md), [iOS](ios.md).

398. **A smaller device ID in the event details.** (2026-10-14)
     - Asked: in the event details view the device name is too large;
       make it a bit smaller.
     - Changed: the details' device ID is `bodySmall` (12 sp), not
       `bodyMedium` (14 sp); the OS name under it stays `labelSmall`.
       Spec: [Clips](clips.md).

399. **More detail on pets: breed and color in the tags, ferrets too.** (2026-10-14)
     - Asked: when recognition sees a pet (a dog, a cat, a ferret), add its
       color or breed to the tag, to find "my black cat", "my Persian
       cat", "my yellow cat", "my poodle dog".
     - Changed: cloud recognition's breeds name their species ("Persian
       cat", "Poodle dog"); it first checks which animal it is, and a
       ferret or a rabbit the detector took for a cat or dog is tagged
       ("ferret") with a ferret's coat ("sable ferret"); the search finds
       coat colors by other words ("yellow cat" finds "orange cat").
       Measured: Suerte "black cat" on 47 of 47 photos and frames. Specs:
       [Cloud recognition](cloud-recognition.md), [Events](events.md),
       [Subject recognition](recognition.md).

400. **The device delete button is back, keeping the videos or not.** (2026-10-14)
     - Asked: in the Profile screen's device list, add the delete button
       back beside show/hide; deleting asks whether to keep the videos:
       kept, the device only leaves the list; otherwise all its events are
       deleted too.
     - Changed: every device but this one has a delete button beside its
       eye. The dialog offers Cancel, Keep videos (off this device's list
       until it records again, its events stay) and Delete videos (its
       events deleted on every device, as before). Either releases its slot
       at the auth API. Specs: [Device deletion](device-deletion.md),
       [Hiding a device](device-hiding.md), [Sign-in](sign-in.md),
       [Devices, users and places](devices-users-places.md),
       [Premium](premium.md).

401. **Night mode.** (2026-10-14)
     - Asked: detect when it's night and improve the capture's brightness;
       then, on motion, light the scene while the capture is on (a flash,
       or a screen that can be lit), to see animals in the wild at night.
     - Changed: the camera tells night from day by its motion frames'
       brightness (with hysteresis that the brighter exposure doesn't
       undo); at night it's at +2 EV, and a clip recording lights the
       scene with the camera's torch (Android, iOS, the browser where it
       can) or, for a camera facing the screen's way, the screen, white
       at full brightness. The motion step follows the light, down to
       4/255 in the dark. A Night mode switch in Settings (on), and a
       Night chip on the camera. Specs: [Night mode](night-mode.md) (new),
       [Motion clips](motion-clips.md), [Settings](settings.md).

402. **Recognition performance: review, timing logs, memory sweet spot.** (2026-10-14)
     - Asked: review the recognition pipeline's code for problems or
       improvements; log its times in CloudWatch; run recognition on the
       data samples against GA, raising the Lambda memory until it stops
       getting faster, to find the sweet spot between cost and speed; then
       redeploy everything, phones too (a barrel roll).
     - Found: in CloudWatch, a new identify instance took 109 s and used
       2,992 of its 3,008 MB (fetching and loading DINOv2's 1.2 GB), past
       the API's 30 s, so the app's request failed; a training request
       timed out at 120 s; a new describe instance took 12-13 s.
     - Changed (first part): every step logs its time to CloudWatch
       (`presence: timing ...`: model fetch, load, each request's model
       wait and embedding); ONNX Runtime reads the input in place; the app
       sends a request the gateway cut short once more, 3 s later (not
       training). Spec: [Cloud recognition](cloud-recognition.md).
     - Measured (second part): the account allows at most 3008 MB (and 10
       concurrent executions; more needs AWS Support). Describe was
       fastest at 3008 MB (2.4 s for 8 crops, 3.4 s at 2048), for some 6 %
       more a call: set to 3008. DINOv2 needs 3008 (it used 2,984 MB) and
       took 22-29 s for 8 crops warm, and 55-77 s to fetch with one
       stream. Changed: models come from the bucket in 8 ranges at once;
       the app sends DINOv2 at most 4 crops a request (identify and
       training). Spec: [Cloud recognition](cloud-recognition.md),
       "Memory".
     - Then (third part): after the deploy, a new identify instance still
       took 74 s (55 s fetching: ranges didn't help, the instance's
       bandwidth is the limit, so the ranged fetch went back to one
       stream), and 4 crops 14.6 s warm. So the
       recognition functions are warmed every 5 minutes by an EventBridge
       schedule that loads the model; the deploy role may now create
       those rules. Specs: [Cloud recognition](cloud-recognition.md),
       "Warm-up"; [Production deploy](deploy.md).

403. **The "Is this Suerte?" question under the picture.** (2026-10-14)
     - Asked: when asking about a tag or subject, put it on its own line
       below the picture, so it doesn't break (a screenshot: "Is this
       Suerte?" a letter or two a line beside the frame).
     - Changed: the suggestion card stacks the frame (now 180 px wide),
       then the question on its own full-width line, then the detail with
       the time (moved there from the question's line), then the answer,
       which now wraps instead of running off the card. Spec:
       [Subject recognition](recognition.md).

404. **Naming a subject under the image, not in a pop-up.** (2026-10-14)
     - Asked: in the event details' subject tool, instead of a pop-up for
       the name, put it under the image: click the image to point at
       exactly where the subject is, or just type the name for that frame.
     - Changed: the frame being tagged has a name field and Add under it.
       A click on the frame puts a ring there and focuses the field; the
       name goes at the ring, or at the frame's middle without a click.
       Renaming still uses its dialog. Spec: [Clips](clips.md).

405. **No OS name on the event cards.** (2026-10-14)
     - Asked: the card view doesn't need the operating system, only the
       device name and its little icon, for more room.
     - Changed: the card's device tag shows the OS's icon and the device
       ID, no "· iOS"; the ID has the whole row. The details still name
       the OS. Spec: [Events](events.md).

406. **No live sync or cloud backup line on the profile page.** (2026-10-14)
     - Asked: remove the live sync box and the cloud backup indicator
       from the profile page; they're only needed on the other pages.
     - Changed: the account sheet (Profile tab) no longer shows the
       connectivity row (`ConnectivityIndicator`) or the cloud backup line
       (`CloudSyncStatus`); both widgets went, as nothing else used them.
       This device's dot in the device list keeps its color from the
       same checks (`Connectivity.of`). Specs: [Sign-in](sign-in.md),
       [Cloud sync](cloud-sync.md), [Premium](premium.md).

407. **Trim the test suite.** (2026-10-14)
     - Asked: review the test suite (some 900 tests seemed excessive):
       are they all needed, or are some obsolete and safe to delete?
     - Found (a read-only review of 85 files, ~950 tests run): little true
       duplication; most of the size is distinct end-to-end scenarios
       (recognition 72, cloud sync 50, roles and live sync 35 each). About
       40 were redundant: duplicates of tests elsewhere, guards for
       features removed long ago (an About button, a Screen off button, a
       grid delete button, the Subjects tab), and size or text-scale loops
       whose other values add nothing.
     - Changed: 31 tests removed (944 to 913): 13 duplicate or obsolete
       tests, 1 per-trigger loop folded into one test, 17 loop cases (the
       narrowest screen or largest text kept), and 3 obsolete assertions.
       No feature lost its coverage. Specs: [About](about.md),
       [Hiding a device](device-hiding.md),
       [Device deletion](device-deletion.md).

408. **An answered suggestion stops asking.** (2026-10-14)
     - Asked: once a subject identification is answered, remove the "Is
       this Suerte?" label: it's tagged, and the card already says so.
     - Changed: an answered suggestion card shows the answer ("Tagged as
       Suerte" with a check, or "Not Suerte") in the question's place, and
       no separate answer line. Spec: [Subject recognition](recognition.md).

409. **Subject recognition at 85 %.** (2026-10-14)
     - Asked: make the default threshold, and the current setting, 85 %
       for subject recognition.
     - Changed: the "Tag automatically" default is 85 % (was 90 %).
       Settings are now version 2: a version 1 record still on 90 % (the
       user's devices, never changed) reads as 85 %, once; the old
       migration of a stored 85 % to 90 % went, so 85 % stays. Specs:
       [Settings](settings.md), [Subject recognition](recognition.md).

410. **No "black dog" for a black cat.** (2026-10-14)
     - Asked: a cat got a wrong "black dog" tag; raise the tags' threshold
       a little, still getting "black cat".
     - Found: the device's detector called the cat a dog, and cloud
       recognition picks among the detector's species' coats: as a dog,
       Suerte was a "black dog" on 46 of 47 pictures.
     - Changed: the picture must agree with the detector (its cat or dog
       at least half of the animal check), or no breed or coat: 3 of 47;
       and a coat needs 0.6 (was 0.5). Suerte called a cat is still "black
       cat" on 42 of 47. Spec: [Cloud recognition](cloud-recognition.md).

411. **"Cams", not "Camera", in the navigation bar.** (2026-10-14)
     - Asked: rename the Camera tab to Cams so it fits the menu.
     - Changed: the tab's label (and tooltip) is "Cams" ("Cáms", "Câms").
       Spec: [Navigation](navigation.md).

412. **"Running recognition…", without "again".** (2026-10-14)
     - Asked: when the recognition indicator is tapped, drop "again" from
       the message: "running recognition" is enough.
     - Changed: "Running recognition…" and the tooltip "Tap to run
       recognition" (es, pt likewise). Spec: [Subject recognition](recognition.md).

413. **Help out of the navigation bar.** (2026-10-14)
     - Asked: remove Help from the navigation menu and put it at the top
       right of the Setup and Profile views: room on the navbar, the
       feature kept.
     - Changed: no Help tab (`HomeTab.help` went); a ? button at the top
       right of Setup and Profile opens Feedback & Help as its own page,
       with a back button. Specs: [Feedback and Help](feedback.md),
       [Navigation](navigation.md).

414. **Recognition on a tap fails on the iPhone: say why.** (2026-10-14)
     - Asked: make sure recognition services are available; tapping the
       indicator seems to hit an error.
     - Found: the cloud functions answered every request during the taps
       (identify about 10 s for 4 crops, describe about 1 s, no 4xx or 5xx
       at the API); the failure is on the iPhone (its own recognition,
       new there), and a release build's log can't be read.
     - Changed: a failed run's tooltip and message include the error's
       first line, to find the cause. Spec:
       [Subject recognition](recognition.md).

415. **Device memory: shown, and recognition only from about 2 GB.** (2026-10-14)
     - Asked: devices with less than 2 GB of memory don't run recognition
       (not on a Pi; on the iPhone, the cloud or powerful devices); show
       each device's memory in the device list; and the device list's
       name, labels and details a little smaller.
     - Changed: each event records its device's total memory (`memoryMb`:
       Android's total, iOS's `physicalMemory` over `totalMemory` on
       `presence/cameras`, a browser's `navigator.deviceMemory`); the
       device list shows it ("Android · 3.5 GB · 5 min ago"); recognition
       doesn't run under 1800 MB (a "2 GB" device reports a little less).
       The row's ID and labels are 12 sp (were 14), its details 11 sp,
       its OS icon 16 px. Specs: [Sign-in](sign-in.md),
       [Subject recognition](recognition.md),
       [Data formats](data-formats.md).

416. **Check that Presence can be published in the App Store and Google
     Play.** (2026-10-14)
     - Asked: verify Presence meets all the requirements to be published
       on the Apple App Store and Google Play.
     - Found: it doesn't yet. Blockers: Premium sold through Stripe
       (both stores' billing rules), no account deletion in the app, no
       in-app privacy policy link, no Sign in with Apple (App Store 4.8),
       debug-key signing and no App Bundle (Play), no distribution signing
       (App Store), and the capture notification hidden on Android 13+.
       Met: target SDK 36, 16 KB-aligned native libraries, rising version
       codes, privacy manifests, permission texts, icons, public policy
       and terms.
     - Changed: no code. New spec: [Store readiness](store-readiness.md).

417. **The card's thumbnail shows the first subject, named on their frame.** (2026-10-14)
     - Asked: on events with subject tags, show on the card's thumbnail
       the frame, where the subject was tagged, and the tag, of the first
       subject detected.
     - Changed: a clip's card with a tagged subject shows the frame of
       the first one seen (earliest frame; suggestions aside), whole,
       with a dot and their name at the tagged spot; otherwise the clip's
       thumbnail as before. Spec: [Clips](clips.md).

418. **Store readiness: iOS permission texts, iPhone only, export
     compliance, and the privacy policy and terms in the app.** (2026-10-14)
     - Asked: fix the App Store items of the [store readiness](store-readiness.md)
       audit: a truthful camera text, `ITSAppUsesNonExemptEncryption`,
       iPhone only, and links to the Privacy Policy and Terms of Service
       in the app, signed in and out.
     - Changed: `Info.plist`'s camera text says it records video
       continuously while open and saves clips (microphone likewise);
       `ITSAppUsesNonExemptEncryption` is `false`; `TARGETED_DEVICE_FAMILY`
       is `1` and the iPad orientations are gone. "Privacy Policy · Terms
       of Service" links (to the API site's `/privacy` and `/tos`) are in
       the account sheet's About, on the consent screen, and signed out
       at the bottom of the camera, in English, Spanish and Portuguese.
       Specs: [iOS](ios.md), [About](about.md), [Legal](legal.md),
       [Consent](consent.md), [Store readiness](store-readiness.md).

419. **Store readiness: the Android capture notification, and no
     background starts.** (2026-10-14)
     - Asked: on Android 13+ ask for `POST_NOTIFICATIONS` so the capture
       notification always shows while recording, saying it records the
       camera (and microphone), also in Unattended; and where Android 10+
       blocks the watchdog and boot receiver from opening the app, post a
       "Presence stopped — tap to resume" notification instead, without
       starting the camera service from boot (Android 15).
     - Changed: the manifest has `POST_NOTIFICATIONS`, requested at launch
       with the camera and microphone. The ongoing notification is now
       "Presence is recording", naming the camera and microphone, shown at
       once and public on the lock screen. On Android 10+ `KeepAlive.open`
       also posts a high-priority "Presence stopped — tap to resume"
       (tapping opens the app; the app's screen removes it); a capture
       service restarted by Android that can't go foreground does too.
       Notification texts are Android string resources in English,
       Spanish and Portuguese. Specs: [Android](android.md),
       [Store readiness](store-readiness.md).

420. **Signed store builds for Google Play and the App Store.** (2026-10-14)
     - Asked: store-ready signed builds: an Android upload key and App
       Bundle, an App Store `.ipa` with distribution signing and an
       optional App Store Connect upload, all from secrets, and a list of
       the secrets to create.
     - Changed: Gradle signs release builds with the upload key from the
       environment (`ANDROID_KEYSTORE_PATH`, ...) or `key.properties`,
       falls back to the debug key for APKs, and fails a release App
       Bundle without a key. New `make appbundle` and `make ipa` targets,
       and `scripts/android-upload-key.sh` (creates the key outside the
       repo, prints its fingerprints and the `gh secret set` commands).
       The Release workflow builds `presence-<tag>-android.aab` with the
       `ANDROID_UPLOAD_KEY*` secrets, and `presence-<tag>-ios.ipa` with
       `APPLE_TEAM_ID` and the distribution certificate and profile
       secrets (temporary keychain, `Signing.xcconfig` included by
       `Release.xcconfig`, generated `ExportOptions.plist`), uploading RC
       and GA builds to App Store Connect when its API key is set; each
       is skipped with a notice without its secrets, and the keys are
       removed after the job. Signing files are never committed. Specs:
       [Release builds](release.md#store-signing), [Android](android.md),
       [iOS](ios.md), [Store readiness](store-readiness.md),
       [Add a device](add-device.md).

421. **Delete an account from the app, and a page on how without it.** (2026-10-14)
     - Asked: App Store guideline 5.1.1(v) and Google Play's account
       deletion policy: a signed-in user must be able to delete their
       account inside the app, on every platform, and a public web page
       must say how to ask for deletion without the app.
     - Changed: `POST /api/auth/account/delete` on the auth API (any
       verified account, the body its profile ID): a linked account
       leaves its profile (its link and its own Feedback messages); the
       owner deletes the whole profile (its bucket folder, a page at a
       time and over several requests if big, its Feedback conversation,
       Cognito identity and IoT policy, recognition data, stream keys,
       link codes, every account's link and the profile). Idempotent,
       throttled to 1/s, least-privilege IAM (and the stage boundary,
       which needs `presence-github-deploy` updated by hand). The account
       sheet ends with **Delete account**: a dialog says what goes (owner
       or linked account), that Premium isn't cancelled (with a link to
       how), and needs a tick; then the API, sign-out, and this device
       forgets the profile's events, clips, recordings and keys.
       `/delete-account` on the site (deploy smoke-tested), linked from
       the privacy policy, whose rights now name in-app deletion. Specs:
       new [Account deletion](account-deletion.md);
       [Auth API](auth-api.md), [Profiles](profiles.md),
       [Sign-in](sign-in.md), [Legal](legal.md),
       [Store readiness](store-readiness.md), [Production deploy](deploy.md),
       [Site index](site-index.md), [Local CDN](local-cdn.md),
       [Feedback and Help](feedback.md),
       [Cloud recognition](cloud-recognition.md), [Streamer](streamer.md).

422. **Premium through the App Store and Google Play on mobile; Stripe
     only on the web.** (2026-10-14)
     - Asked: keep Stripe only on the web; on iOS and Android, sell Premium
       through the App Store and Google Play (`in_app_purchase`, products
       `presence.premium.monthly` with a 1-week trial and
       `presence.premium.yearly`), never mentioning Stripe or web prices
       there; Restore purchases, Manage subscription, the terms and
       privacy links by the buttons; verify every purchase server-side
       (Apple's signed transactions to Apple Root CA - G3, Google's
       Android Publisher API with a service account), bind it to the
       verified email, grant `premium` in rbacr until it ends, App Store
       Server Notifications, re-verification at sign-in and daily.
     - Changed: the app picks how Premium is sold by platform
       (`PurchaseChannel`): the web keeps the Stripe buttons; iOS and
       Android show the store's plans with its own localized prices,
       period and trial, Restore purchases, Manage subscription, how
       renewal works and the Terms of Service and Privacy Policy, and
       complete a purchase only after the payments API verified it;
       elsewhere no purchase buttons. The Monitoring notice's Upgrade
       opens the Profile tab on mobile. The payments API adds `GET
       /api/payments/store`, `POST /api/payments/store/verify` and `POST
       /api/payments/store/apple-notifications`, a payments-table binding
       per purchase (409 for another account's), and rbacr grants with a
       root's token (`RbacrGrantToken`); store purchases stay off (503)
       until it's set, and Google Play until its secret is. The terms,
       privacy policy and account deletion page cover store purchases;
       on mobile the Delete account dialog points at the store's
       subscriptions instead of Stripe. Specs:
       [Upgrade to Premium](upgrade.md), [Payments API](payments-api.md),
       [Premium and free](premium.md), [Store readiness](store-readiness.md),
       [Legal](legal.md), [Account deletion](account-deletion.md),
       [Production deploy](deploy.md).

423. **Store readiness: no unused permissions from libraries (Android).**
     (2026-10-14)
     - Asked: (part of fixing the store readiness audit) the release
       manifest had permissions the app never uses, added by libraries.
     - Found: geolocator adds `FOREGROUND_SERVICE_LOCATION` and a
       background location service; LiteRT's GPU library, with no target
       SDK, makes Android imply `READ_PHONE_STATE` and external storage.
     - Changed: the app's manifest removes them (`tools:node="remove"`);
       the merged release manifest no longer has them. Specs:
       [Android](android.md), [Store readiness](store-readiness.md).

424. **Blink cameras through a streamer.** (2026-10-14)
     - Asked: support blinkpy in the streamer: a Blink devices section at
       the end of Settings where users add what's needed; one Linux device
       fetches the Blink videos and streams them as if recorded by the Pi;
       each Blink camera a new device with its own generated ID. (Asked:
       where the login goes; chosen: the app's Settings, sealed to the
       streamer.)
     - Changed: Settings' last section, Blink cameras: pick the Linux
       streamer, the Blink email and password, then the PIN; sealed to
       that streamer through the profile's folder. The streamer (blinkpy in
       its own virtualenv, the `presence-blink.py` helper) logs in, keeps
       only Blink's token, deletes the request, gives each camera a device
       ID, registers them with its stream key (the auth API's stream
       credentials take the cameras' IDs), and every 2 minutes fetches new
       clips into each camera's own pipeline (`os: Blink`). Specs:
       [Blink cameras](blink.md) (new), [Streamer](streamer.md),
       [Settings](settings.md).

425. **The deploy: no empty store settings.** (2026-10-14)
     - Found: the GA and RC deploys failed: `sam deploy` refused the
       payments stack's empty `RbacrGrantToken=` override (no
       `RBACR_GRANT_TOKEN` secret yet), as it once refused an empty
       `OriginSecret=`.
     - Changed: `scripts/deploy.sh` passes the store settings
       (`RbacrGrantToken`, `GooglePlaySecretName`, `StoreAllowSandbox`)
       only when set; otherwise the template's defaults (store purchases
       off) apply. Spec: [Production deploy](deploy.md) unchanged (the
       defaults were already described).

426. **Sign in with Apple, on Presence's own session tokens.** (2026-10-14)
     - Asked: App Store 4.8 needs Sign in with Apple beside Google on
       iOS. Apple's ID tokens last about 10 minutes and can't be renewed
       quietly, while every API (and rbacr) took the sign-in's ID token as
       the bearer, so build a Presence session layer: exchange any
       provider's token for a Presence-signed token with a refresh token,
       switch every authorizer to it, keep profiles mapping, offer Apple
       on iOS, and revoke Apple's tokens at account deletion.
     - Changed: the auth API's `POST /api/auth/session` verifies Google's
       or Apple's ID token itself (JWKS, issuer, audience, expiry,
       verified email; Apple's nonce) and answers a KMS-signed RS256
       session token (1 hour; `idp`/`idp_sub` carry the provider's
       identity, so profiles keep their `<iss>#<sub>` links) and a
       refresh token (256 bits, hashed, 60 days sliding, rotated, reuse
       revokes the session, a minute's grace for retries); `/refresh`,
       `/revoke`, and the issuer's openid-configuration and JWKS. The
       auth API's and payments API's JWT authorizers trust only it;
       rbacr through `RBACR_TRUSTED_ISSUERS`. Apple's name is kept from
       the first sign-in; with Apple's key (SSM), Apple's refresh token is
       kept KMS-encrypted and account deletion (merged from
       `account-deletion`) revokes it and every session. Cognito
       identities are made for the profile's developer identifier (no
       more `GetId` with a Google token). The app exchanges every sign-in,
       uses the session token as every bearer, refreshes it (Android's
       silent Google sign-in as the fallback), keeps it in secure storage
       (`localStorage` on web), and on iOS shows Sign in with Apple beside
       Google (entitlement added). The streamer exchanges its Google
       tokens. Deploy: new parameters, KMS and SSM permissions in
       `presence-github-deploy`, smoke test of the issuer; local Floci
       makes the key with the KMS API and needs
       `FLOCI_SECURITY_ALLOW_PRIVATE_JWT_TARGETS`. Specs: new
       [Sessions](sessions.md); [Sign-in](sign-in.md),
       [Auth API](auth-api.md), [Payments API](payments-api.md),
       [Profiles](profiles.md), [Account deletion](account-deletion.md),
       [iOS](ios.md), [Production deploy](deploy.md),
       [Store readiness](store-readiness.md), [Streamer](streamer.md),
       [Cloud sync](cloud-sync.md), [Configuration](configuration.md),
       [Membership](membership.md), [Maintenance mode](maintenance.md),
       [Premium and free](premium.md), [Execution mode](execution-mode.md),
       [Local CDN](local-cdn.md), [Local cloud](local-cloud.md),
       [Health check](health-check.md), [Origin check](origin-check.md),
       [Languages](i18n.md).

427. **Night mode off by default.** (2026-10-14)
     - Asked: night mode worked, but make it a setting, disabled by
       default; then update the phone.
     - Changed: it was already the Settings switch, on by default. Now
       it's off by default and saved as `nightMode`; the old `night` key,
       which devices saved as on while that was the default, is ignored,
       so every device starts with it off. Specs:
       [Night mode](night-mode.md), [Settings](settings.md).

428. **The Night indicator: a pill at the top.** (2026-10-14)
     - Asked: make the night mode indicator a pill at the top, not at the
       bottom.
     - Changed: the Night chip at the bottom left of the preview is now a
       **Night** status pill (a moon) at the top left, after the battery
       and temperature pills (`CameraStatus`, `StatusPill`), shown while
       it's night with night mode on. Spec: [Night mode](night-mode.md).

429. **Cost: the central monitor replaces the site's Route 53 health
     check.** (2026-10-14)
     - Asked: cut AWS cost across nu01 projects: tag every stack for cost
       allocation, and replace each project's Route 53 health check (paid
       HTTPS and string-match options) with one central monitor
       (`nu01-monitor`, nu01 repo) that checks every project's endpoints
       every 5 minutes and emails julio+health@nu01.com.
     - Changed: every stack is deployed with `project=presence` and
       `tenancy=GA`/`RC`/`shared`. `site.yaml` drops the health check, its
       alarm, the SNS topic and subscriptions, `HealthNotificationEmails`
       and the `LanguageExtensions` transform; `scripts/deploy.sh` and the
       workflows drop `PRESENCE_HEALTH_EMAILS`. `/health` stays. The deploy
       roles keep the health check, alarm and topic permissions until the
       next deploy has deleted them. Specs: [Health check](health-check.md),
       [Production deploy](deploy.md).

429. **The first session-token deploy failed: deploy it in two steps.**
     (2026-10-14)
     - Asked: (during the release) fix the failed deploy, so the phone can
       be updated.
     - Found: the auth API's new authorizer names an issuer whose
       `/.well-known/openid-configuration` the same API serves. API
       Gateway, which fetches it on import, couldn't, and dropped the
       authorizer and its routes; the stage's throttling settings then
       failed, and so did the rollback, on both stages. Reproduced on a
       throwaway stack. Production kept serving the previous release.
     - Changed: both stacks' rollbacks were finished by hand. The auth
       API has `SessionAuthorizer` (`on`, or `bootstrap`: Google's issuer),
       and `scripts/deploy.sh` deploys with `bootstrap` while the site
       doesn't serve the issuer's document, waits for it, then deploys with
       `on`. Specs: [Sessions](sessions.md), [Production deploy](deploy.md).

430. **The deploy roles couldn't add the cost tags.** (2026-10-14)
     - Asked: (during the release) fix the failed deploy, so the phone can
       be updated.
     - Found: the release after the session-token fix failed at the
       identity pool: the deploy roles may not add the new cost-allocation
       tags. The `presence-github-deploy` template that allows it (from the
       cost tagging change) couldn't be applied: its three new statements
       took the edge policy past IAM's 6,144-character limit (the update
       rolled back).
     - Changed: the three are one `CostTags` statement on `*`, scoped by
       the same conditions (the stage's own resources, only `project` and
       `tenancy`); applied to `presence-github-deploy` (edge policies about
       5,930 characters). Spec: [Production deploy](deploy.md).

431. **A hidden device: no recognition, nothing about it.** (2026-10-14)
     - Asked: when a device is hidden on the Profile page, don't ask for
       recognition of subjects, or show anything related to that device.
     - Changed: questions about a hidden device's clips ("Is this Rex?")
       leave the events, even when another device asked them; this device
       no longer runs recognition on its clips, new or synced. (Its events
       had already left the timeline, the subjects map and the All grid.)
       Spec: [Hiding a device](device-hiding.md).

432. **The session-token release failed again: the issuer moves to the
     site.** (2026-10-14)
     - Asked: (during the release) do what it takes to fix the deploy.
     - Found: `0.6.202610142110`'s two-step deploy got past the bootstrap,
       but the switch to session tokens dropped the auth API's authorizer
       and protected routes again (both stages, `/api/auth/profile` 404),
       though the document was served: API Gateway fetches it while it
       imports the API, which then can't serve it. The payments API,
       imported a minute later, kept its routes. Its site deploy also
       failed: the deploy roles couldn't tag the CloudFront function.
       Production went back to `0.6.202610142027` (its deploy re-run).
     - Changed: the issuer is `https://<site>`, with its documents copied
       from the auth API to the site's bucket at `/.well-known/` by every
       deploy (before switching the authorizer); rbacr trusts the new
       issuers too. The deploy roles may tag their CloudFront functions
       (applied). Specs: [Sessions](sessions.md), [Production
       deploy](deploy.md), [Auth API](auth-api.md),
       [Payments API](payments-api.md), [README](README.md).

433. **Sign-in with no roles: the auth API's routes, and payments' issuer.** (2026-10-15)
     - Asked: sign-in worked but got no roles; is rbacr updating?
     - Found: rbacr answers and holds the roles (julio@nu01.com root;
       Presence admin, premium), redeployed at 21:36 UTC with its Google
       audiences and trusted issuers. The cause was the release with
       session tokens (0.6.202610142135 live): its auth API had lost its
       protected routes (`/api/auth/profile` 404), as the session issuer's
       documents weren't fetchable; #371 moved the issuer to the site's
       root and copies them there. Its GA deploy (0.6.202610142202) fixed
       the auth API (`/api/auth/profile` 401 without a token, the site's
       `/.well-known/jwks.json` 200), then stopped: the payments template
       still required an issuer ending in `/api/auth`.
     - Changed: the payments API's `SessionIssuer` may be the site's root
       (or, as before, `/api/auth`). Spec: none changed (the template's
       pattern).

434. **The sign-in buttons: Apple's broken and too big, Google's
     unbranded.** (2026-10-15)
     - Asked: Sign in with Apple's button was broken and too big, and Sign
       in with Google's wasn't branded; fix both.
     - Changed: both are now the app's own brand buttons
       (`brand_buttons.dart`), 44 high and pill-shaped with 16 sp titles.
       Apple's replaces `sign_in_with_apple`'s `SignInWithAppleButton`
       (whose title was 43% of the height in a forced SF font): Apple's
       logo on black, white in dark mode. Google's replaces the plain
       Material button on Android and iOS with Google's branded one: the
       four-colour "G" on white (light) or `#131314` (dark) with Google's
       border and text colours; 40 high with a 14 sp title in the app bar.
       Web keeps Google's rendered button. Spec: [Sign-in](sign-in.md).

435. **Update and relaunch the app on the iPhone.** (2026-10-15)
     - Asked: install the build with the fixed sign-in buttons on the
       iPhone and start it.
     - Changed: nothing in the app. The phone build failed to sign: Xcode
       had no account, then only a free Personal Team, which can't have
       Sign in with Apple. Built without that entitlement (locally, not
       committed), installed 0.6.202610150825 on the iPhone 12 mini and
       launched it; it runs, and Apple sign-in fails on that build. Spec:
       [iOS](ios.md).

436. **Estimate the AWS cost per user per month.** (2026-10-15)
     - Asked: the AWS cost per user per month, for 5 devices recording
       full time and about 10 events an hour each.
     - Answered (us-east-1 list prices, 15 s clips of about 4 MB, 36,000
       clips a month, all 5 devices prefetching each other's recordings):
       about **US$80 a month**, against Premium's US$20. Out of that:
       - S3 data transfer out: about $52. Each recording is downloaded by
         the 4 other devices, about 576 GB a month.
       - S3 requests: about $12, mostly the LIST every 15 s.
       - Recognition Lambdas: about $8 if half the clips are identified.
       - S3 storage: about $8 at steady state, about 576 GB over 120 days.
       - IoT Core: about $2–3.
       - The APIs: under $1.
       Without the prefetch it is about $30. Shared fixed costs (KMS keys,
       Secrets Manager, Route 53) come to about $5–10 a month in total.
     - Changed: nothing. Spec: none changed.

437. **Lower the recording bit rate.** (2026-10-15)
     - Asked: lower the recording bit rate to cut storage and transfer
       cost (from the per-user cost estimate).
     - Changed: one modest target on every app platform, 720p at about
       1.2 Mbps video and 32 kbps mono audio (the Raspberry Pi streamer is
       unchanged):
       - Android: H.264 at 1.2 Mbps (was 1.5), 0.8 Mbps below 1280 wide
         (was 1); audio unchanged (16 kHz mono AAC, 32 kbps).
       - iOS: H.264 at 1.2 Mbps average (was 2.5); clip audio AAC mono at
         32 kbps (was 64 kbps, the microphone's channels).
       - Web: `MediaRecorder` asked for 1.2 Mbps video and 32 kbps audio
         (was the browser's default, ~3.4 Mbps); browsers that ignore the
         hints keep their default.
       - Fixed the stale Android row of the encoding table. Specs:
         [Data formats](data-formats.md), [Android](android.md),
         [iOS](ios.md).

438. **Cut recognition's cost per clip.** (2026-10-15)
     - Asked: from the per-user cost estimate (cloud recognition up to
       about $17 a month for a heavy profile), cut the compute per clip on
       the app's side: identify only clips with someone to identify, at
       most 2 identify crops and 4 describe crops a clip, the best ones,
       and never identify a clip again that already has a result.
     - Changed: a new clip now sends identify its **2 surest** people and
       pets over the whole clip (was the first 4 seen), and describe its
       **4 surest** cats and dogs (was the first 8), by the detector's
       score, 2 a frame as before. Auto, asked for on the player, keeps 4
       and 8; training's labels are unchanged (4 a request). Already so,
       unchanged: identify is only called when the detector saw someone
       who could be a known subject and someone known isn't tagged yet,
       and a clip is identified once (new clips when recorded, synced
       ones only without `subjectSearch`; restores, re-syncs and edits
       don't call it). The Lambdas take 1–8 crops and embed only those
       sent, unchanged. Spec: [Cloud recognition](cloud-recognition.md).

439. **Cut the S3 LIST cost: poll the bucket less, relying on live
     sync.** (2026-10-15)
     - Asked (from the per-user cost estimate, where the LIST every 15 s
       was most of the ~$10–12 of S3 requests): make the S3 poll a
       backstop instead of the main path while live sync works, keeping
       15 s without it.
     - Changed: while live sync is connected, or idle between scheduled
       connections, cloud sync's timer starts a pass only 2 min after the
       last one (`CloudSync.liveInterval`; the timer still ticks every
       15 s, and any pass restarts the 2 min). Off, Never, no IoT endpoint,
       or failing (its error state and the reconnects after it), it passes
       every 15 s as before. Received events and completed clips, saves,
       the Sync button and Retry still start passes at once; a back-off
       after failures lasts at least the 2 min while live sync works. A
       wanted clip not in the bucket yet is now looked for for 10 minutes
       after the first miss, instead of 40 passes (80 min at 2 min).
       LISTs per device drop from about 345,000 to about 54,000 a month
       (about $9 to $1.40 for 5 devices). Specs: [Cloud sync](cloud-sync.md),
       [Live sync](live-sync.md).

440. **Cut the S3 transfer cost: recordings aren't prefetched.**
     (2026-10-15)
     - Asked: cut the S3 transfer cost by not prefetching recordings
       (from the per-user cost estimate, request 436: each device
       downloading every other device's recordings was about $52 of the
       $80 a month).
     - Changed: `CloudSync` no longer downloads pending recordings in the
       background on Android, iOS and desktop (`prefetchRecordings` and
       the background run in `_Recordings` removed). Events, clip records,
       thumbnails and tagged frames sync as before; a recording comes down
       only when its clip is played, or its frames read
       (`CloudSync.fetchRecording` via `Persistence.fetchMissingMedia`,
       the web's path, now every platform's), with the player's spinner
       meanwhile, and is kept. A device asked for a copy of an event it
       has unchanged ("Tap to sync a copy to every device") downloads its
       recording then (`_Recordings.fetchPending`). So other devices'
       clips count as held here only once played or asked for.
     - Tests: `cloud_sync_test.dart` (no recording downloaded by passes
       or a full fetch; one downloaded when played, kept, not downloaded
       again; a failed one retried when played again; expired
       credentials renewed) and `event_copies_test.dart` (the other
       device holds the capture only once a copy is asked for). 995
       Flutter tests pass; `flutter analyze` is clean.
     - Specs: [Cloud sync](cloud-sync.md), [Event copies](event-copies.md),
       [Live sync](live-sync.md), [Camera](camera.md#all-devices),
       [Premium](premium.md).

441. **The profile view: device IDs on one line, the profile ID discreet
     and at the bottom.** (2026-10-15)
     - Asked: a device ID still broke over two lines (at the iPhone's large
       text); make it a little smaller so it fits, and make the profile ID
       more discreet and lower in the profile view.
     - Changed: a device ID is 11 sp (was 12) on one line beside its
       presence dot, scaled down to fit when still too long, never broken
       mid-word; "this device" and "hidden" go under it. The profile ID
       left the top of the device list for a small muted "Profile <ID>"
       line at the bottom of the profile view, above About. Spec:
       [Sign-in](sign-in.md).

442. **Pricing tiers, and archiving unused data with Intelligent-Tiering.**
     (2026-10-15)
     - Asked: help think about pricing tiers (something like Blink's $9 a
       month), make sure user data archives with S3 Intelligent-Tiering,
       and estimate what to charge per tier from the existing data and
       frequency.
     - Answered:
       - Intelligent-Tiering is already on from day 0 (user-data.yaml).
         Data unread for 90 days moves by itself to Archive Instant Access
         ($0.004/GB). Objects expire at 90 days, so almost nothing reaches
         that tier. The opt-in Archive and Deep Archive tiers stay off: they
         need a restore before a read, which the app can't do.
       - Measured on prod (CloudWatch, 2026-10-08 to 10-14): the bucket
         grew about 2.3 GB and 1,059 objects in its busiest day, roughly
         1–2 clips an hour per device. Recognition's infer took 13.3 s on
         average (216 calls), the ingest Lambda 7 s (674 calls). The health
         Lambda ran 71k times in the week, far above the monitor's
         5-minute poll: to look into.
       - Modelled after the cost cuts (#377–#380): about $1 per device per
         month at 2 clips an hour, and about $3.5 at 10 an hour.
     - Changed: nothing. Spec: none changed.

443. **The All grid: the time under the device ID.** (2026-10-15)
     - Asked: in the All cameras view, put the time line below the device
       ID so the label isn't one very long line.
     - Changed: a grid cell's label is two lines: the device ID, then
       "live" (this device) or the picture's age ("31 min ago") in a
       muted color (`DeviceGridCell.detail`; the `cameraLiveLabel` string
       became `cameraLive`). Spec: [Camera](camera.md).

444. **Plans by devices: Free 10, Premium 25, Pro 50.** (2026-10-15)
     - Asked: tiers limited by devices only, for now: **Free** up to 10
       devices, **Premium** up to 25, and a new **Pro** up to 50 with
       everything Premium has (cloud sync to S3, cloud recognition,
       Raspberry Pi and Blink streamers); admins keep their behavior and
       get at least Pro's limit. Enforce the limit on the server (a device
       past it gets no credentials), make streamers Premium-only on the
       server, show Free, Premium or Pro in the account sheet, point
       premium users past their limit at Pro, and sell Pro only the
       data-driven way the payment links already work (no invented
       prices or product IDs).
     - Changed:
       - **Roles**: rbacr's new `pro` role (and `admin`) gives
         `presence_pro`, and `pro` also gives `presence_premium` and
         `presence_user` (`Roles` in the auth API, `presenceRoles` in the
         app); a linked account shares the owner's `presence_pro`. The app
         has `RolesService.isPro` and `plan` (Pro for pro or admin,
         Premium, Free).
       - **Limits**, one source per side: the auth API's
         `ProfileHandler.deviceLimit` (`FREE_DEVICES` 10,
         `PREMIUM_DEVICES` 25, `PRO_DEVICES` 50, `MAX_DEVICES` 50 listed),
         and the app's `Plan` / `DeviceSlots.freeLimit`, `premiumLimit`,
         `proLimit`.
       - **Enforced**: `POST /api/auth/credentials` and `POST
         /api/auth/stream/credentials` still list every device (up to 50),
         but only one within the plan's limit gets a token; otherwise 403
         `{"reason": "deviceLimit", "deviceLimit", "devices"}`. An empty
         body (an older app) gets credentials only while the profile has
         no more devices than its limit. The app's `CognitoException`
         carries those slots; cloud sync stops without retrying by itself
         and shows the device as past the limit. The past-limit texts now
         say such a device doesn't sync.
       - **Streamers Premium-only**: `POST /api/auth/profile/stream-key`
         needs `presence_premium` (403), and a free owner's profile's
         stream credentials get 403 instead of a free token.
       - **S3 for Pro**: Pro's credentials carry the same `tier=premium`
         tag (Pro always holds `presence_premium`), so identity.yaml's
         `aws:PrincipalTag/tier = premium` condition is unchanged: no new
         tag value or infra deploy, and only holders of rbacr's
         `premium`, `pro` or `admin` reach the bucket, as before.
       - **The plan box** says Free, Premium or Pro with each limit; the
         roles chip adds Pro Access; the health panel's RBACR card says
         Pro. On the web a premium member is told Pro has 50 devices,
         with **Pro monthly** and **Pro yearly** buttons once their links
         exist; the Monitoring card points a premium profile past 25 at
         Pro. The iOS and Android apps don't mention Pro.
       - **Payments API**: the links gain `proMonthly` and `proYearly`
         (stored, answered, saved by admins in the Admin tab's two new
         fields; optional in `PUT`, kept when left out; no deploy
         defaults; the `PUT` body limit is 4 KB).
       - Tests: auth API (`RolesTest`, `ProfileTest`: the plans' limits,
         Pro tagged premium, an admin's 50, a device past the limit
         refused and let in after an upgrade, the empty-body rule,
         streamers refused for free profiles and past the limit), payments
         API (`PaymentsTest`: Pro's links saved, kept by an older editor,
         Stripe's only), app (`device_slots_test`, `cloud_sync_test`,
         `payments_test`, `rbacr_client_test`, `roles_test`,
         `store_billing_test`). 126 auth API, 18 recognition and 51
         payments API tests pass; 1004 Flutter tests pass and `flutter
         analyze` is clean.
     - Outside the repo, still to do: create the **`pro` role** in
       rbacr's `presence` system, and a Stripe sync that grants it to Pro
       subscribers (rbacr grants one `subscriberRole` per system today, so
       Pro's links must not be saved before that); the Stripe product,
       prices and Payment Links for Pro; App Store and Google Play Pro
       products (none yet, so Pro isn't sold in the apps); and the
       presence-streamer's handling of the new 403 for a free profile.
     - Specs: [Plans](premium.md) (retitled "Plans: Free, Premium and
       Pro"), [Upgrade](upgrade.md#pro), [Payments API](payments-api.md),
       [Monitoring](monitoring.md), [Membership](membership.md),
       [Auth API](auth-api.md), [Profiles](profiles.md),
       [Cloud sync](cloud-sync.md), [Streamer](streamer.md), and the
       [index](README.md).

445. **Free costs almost nothing in AWS: a 15-minute live sync, a
     heartbeat, and the cloud's other free costs removed.** (2026-10-15)
     - Asked: free members must cost almost nothing on AWS: no S3 sync, no
       cloud recognition or other cloud processing, only their own
       devices' compute and storage (local events and the local pipeline
       are fine), while keeping a 15-minute live sync between their
       devices; a cheap heartbeat (every 5 min) for the presence dots,
       read only while someone looks; the once-a-minute auth API check
       much rarer, cached at the CDN; 30-day log retention for the
       Lambdas; and cloud recognition refusing a free caller before any
       write.
     - Changed:
       - **Free live sync** (`LiveConfig.free`, from
         `effective(isPremium: false)`): connects at start, at sign-in and
         every 15 min (30 or 60 as set; never faster, never Always); a new
         event never connects. Each connection publishes what waited
         (`LiveLink.onShare`): each new event once, when final (clip
         complete or failed), with a thumbnail of at most 12 KB. The Sync
         button may connect early, at most every 5 min. The broker keeps
         the persistent session's QoS 1 messages for 1 h (AWS IoT's
         default), so a 15-min gap fits. Settings offer free members
         Never or 15/30/60 min, with a note that Premium syncs instantly;
         the plan notice, store plans, connectivity and RBACR texts say
         free devices keep their events and share them every 15 minutes
         (en, es, pt).
       - **Heartbeat** (`LiveSync.beat`): a free device publishes a
         retained ~150-byte beat on `presence/<stage>/<identity>/beats/<device>`
         every 5 min, over a clean connection of its own (`-b`, nothing
         subscribed, closed at once); the All grid and devices list
         (`ping()`) watch `beats/+` on a clean `-w` connection while they
         show (75 s after the last ping), never on the persistent session.
         Free dots are green within 11 min of a beat. Retained costs one
         more unit per beat than plain (3 vs 2) but makes the dots right
         as soon as the view opens. `iot:RetainPublish` on the identity's
         own `beats/*` only, in the role and the IoT policy
         (identity.yaml).
       - **The auth API check** (`GET /api/auth/anonymous`): every 15 min
         (`apiCheckInterval`), on resume (`onResume`) and soon after a
         failure, on its own timer; rbacr's maintenance check stays every
         minute. The answer (the same for everyone) says `Cache-Control:
         public, max-age=60`, and the CDN has a cached
         `/api/auth/anonymous` behavior ahead of `/api/*`
         (Managed-CachingOptimized, nothing of the viewer's forwarded).
       - **Log retention**: each Lambda (auth, session, profile, the
         three recognition, payments, health, ingest) logs to a declared
         `/aws/lambda/<stack>-<Function>` group with 30-day retention
         (`LoggingConfig`); a new name, since the implicit groups exist
         and a same-name LogGroup would fail the deploy. The deploy roles
         get a `<prefix>-github-deploy-logs` policy for it.
       - **Cloud recognition** refuses a free caller after read-only
         lookups (`Profiles.existing`), before the sign-in write.
       - Not done: the server-side live-sync cut first asked for (detach
         the IoT policy, a tier condition) was dropped when free kept live
         sync; free limits are the app's, so a modified app could still
         publish more. No IoT budget or alarm: monitoring with its email
         lives in the central nu01-monitor stack (a follow-up there).
       - Cost: the audit estimated ~$0.64 a month for 2 free devices
         before. Now ≈ $0.05 per free device a month at 2 clips an hour
         (heartbeat ≈ $0.026, connections ≈ $0.012, events ≈ $0.012), so
         ≈ $0.10 for 2 devices; a 10-device free profile ≈ $1 (event
         deliveries grow with devices²).
       - Tests: `live_sync_test` (free schedule, sharing, Sync limit,
         heartbeat, watching), `free_sync_test` (queued until the next
         connection, once, final, 12 KB thumbnails), `config_test`,
         `roles_test` (split timers, resume, retry), `device_presence_test`,
         `system_health_test`, `device_slots_test`; `RolesTest`
         (`Cache-Control`), `RecognitionTest` (no write for a free
         caller). Flutter, auth API and recognition tests pass;
         `flutter analyze` is clean; cfn-lint passes on the changed
         templates.
       - Deploy: deploy the updated `presence-github-deploy` stack first
         (the logs policy), or the stacks' new log groups fail to create.
     - Specs: [Plans](premium.md#free-in-aws), [Live sync](live-sync.md#free),
       [Device presence](device-presence.md#free-devices-heartbeat),
       [Cloud sync](cloud-sync.md), [Auth API](auth-api.md),
       [Maintenance](maintenance.md), [Sign-in](sign-in.md),
       [Cloud recognition](cloud-recognition.md), [Deploy](deploy.md).

446. **Recognition's warm-ups in prod only, none for training, and a
     smaller health function.** (2026-10-15)
     - Asked: keep premium consumption from being excessive (premium cost
       audit). Measured: recognition's warm-ups cost some US$4.6 a month in
       fixed cost (three functions, infer, train and describe, times two
       stages, each loading the 1.2 GB model every 5 minutes, and
       instances still recycling about every 2 hours); training runs in
       the background, and the RC stage has little traffic. The health
       function was still sized (1024 MB) for Route 53's health checks,
       which were removed.
     - Changed:
       - The training function's `Warm` schedule is gone.
       - A `Stage` parameter (`prod`, `rc`) on the auth API template,
         passed by `scripts/deploy.sh` (`STAGE`), and a `WarmUp` condition
         (prod, not `LocalCloud`): identify's and describe's `Warm` rules
         are `ENABLED` in prod and `DISABLED` in the RC stage and the
         local stack.
       - `HealthFunction`: 512 MB (from 1024; nu01-monitor polls every
         5 minutes and waits 10 s), and its comments no longer mention
         Route 53.
       - Expected saving: about US$2.9 a month of fixed cost (measured).
     - Specs: [Cloud recognition](cloud-recognition.md#warm-up),
       [Health check](health-check.md).

447. **One device recognizes each synced clip.** (2026-10-15)
     - Asked: keep premium consumption from being excessive (premium cost
       audit): every device that can recognize (the web app, Android with
       2 GB or more) recognized every synced clip under a day old that
       nobody searched for subjects (a Pi or Blink streamer's, an older
       iPhone build's, a low-memory device's), each downloading the whole
       recording and calling cloud identify and breeds and coats, so with
       3 such devices the work and the egress were tripled.
     - Changed: [Recognition](recognition.md): one device is elected for
       each synced clip (`SubjectRecognizer.electionRank`). The candidates
       are the profile's devices that can recognize (their latest event's
       OS and memory) heard from within a day (an event, or live sync's
       `seenOf`); the clip's own device goes first if it can recognize,
       the rest in the order of SHA-1(event ID / device ID). Each waits
       its rank times 5 minutes (rank 0 at once), then leaves the clip if
       a `subjectSearch` arrived meanwhile, else downloads it and runs it:
       the next one takes over when one is off. A device's own new clips
       still run at once. [Cloud recognition](cloud-recognition.md) notes
       it. Tests in `recognition_test` (rank 0 runs at once and the other
       device is second; rank 1 waits and leaves the clip when a result
       arrives; takes over when none does; candidates and the recorder
       first).

448. **Premium live messages without the thumbnail.** (2026-10-15)
     - Asked: keep premium consumption from being excessive (premium cost
       audit): a premium clip's live message carried its sealed thumbnail
       as base64 (up to 48 KB, 7–13 billed 5 KB units), delivered to every
       device of the profile, the sender included, though premium devices
       take thumbnails from the bucket.
     - Changed:
       - A premium profile's live messages carry no `clip` (record nor
         thumbnail), on the upload's publish and on a republish
         (`CloudSync.profilePremium`); the clip isn't read from storage
         for them. Nothing on a premium receiver used it: `_onLive` takes
         the clip from the bucket, and the All grid, event cards and
         notifications show the stored (fetched) clip's thumbnail.
       - A premium account in a free owner's profile still sends it, for
         the owner's free devices: `RolesService.isProfilePremium` (the
         owner is premium: `shared` holds `presence_premium`, or this is
         the owner, from the auth API's `accounts`); unknown, the
         account's own tier. Free is unchanged (12 KB thumbnails, once).
       - The sender's own echo (MQTT 3.1.1 has no no-local) is dropped
         right after its envelope is read, before the event and clip are
         parsed or the thumbnail decoded. Its delivery is still billed.
       - Savings: a premium clip's completion bills `1 + N` units instead
         of about `9 × (1 + N)` (up to 13×): at 2 clips an hour per
         device, about $0.04 instead of $0.39 a month at N = 5, about
         $3.70 instead of $33 at N = 50.
       - Tests: `free_sync_test` (premium: no clip, upload and republish,
         under 5 KB; free owner: clip and thumbnail), `roles_test`
         (`ownerPremium` from `shared` and `accounts`;
         `isProfilePremium`). `flutter analyze` is clean; `flutter test`
         passes.
     - Specs: [Live sync](live-sync.md#message-sizes-and-cost),
       [Premium and free](premium.md).

449. **Fewer S3 LISTs for premium sync.** (2026-10-15)
     - Asked: keep premium consumption from being excessive (premium cost
       audit): S3 LISTs ($0.005 per 1000, 12 times a GET) were still the
       biggest S3 request cost, about 6 per own clip and 7 per received
       clip, from passes that a save or a live message started listing
       the day partitions again, and from each received clip's record
       and media being listed before being got.
     - Changed:
       - A pass started by a save here or a live message skips the day
         partitions' listing while the last listing is under 2 min old
         (`CloudSync._mustList`, `_lastListing`, against `liveInterval`);
         the timer's passes, the hourly full fetch, the Sync button,
         Retry, a sign-in and a failed pass's retry still list. Live
         events still come in the message, and their clips are wanted and
         fetched by key at that pass.
       - A clip's record, thumbnail and tagged frames are got by their
         known keys (`_Fetcher._getIfThere`), no longer listed (the exact
         record key, and `media/<clipId>` via `_Pass.mediaKeys`, removed);
         a 404 is "not there yet", keeping the 10-minute wanted-clip
         window. Should S3 answer AccessDenied for a missing key (the
         role's `ListBucket` has an `s3:prefix` condition), that key is
         listed to tell missing from refused, so the pass doesn't fail.
         A complete clip's recording is pending at the key its `mimeType`
         gives (only complete clips' recordings go up).
       - Cost: a clip adds no LIST any more (about $0.25 a month per
         device saved at 2 clips an hour each among 5 devices, about
         $1.20 for such a profile); listing stays at most one per 2 min
         per device (about $0.22 a month) plus the hourly full listing.
       - Tests: `cloud_sync_test` (a save's pass skips the listing, a
         retry lists, a save 2 min later lists), `live_sync_test` (a
         received clip by GETs alone, no LIST; a missing one looked for
         by GET for 10 min; AccessDenied for a missing key listed to tell,
         the pass going on); the fake S3 answers 404 (or 403) for a
         missing key. `flutter analyze` is clean, `flutter test` passes.
     - Specs: [Cloud sync](cloud-sync.md), [Live sync](live-sync.md).

450. **Cloud data: readable 67 days, then the coldest archive, erased
     after 365 days.** (2026-10-15)
     - Asked: how long Blink keeps clips (60 days in the US, CA, MX, AU and
       NZ; 30 in the EU and UK); keep ours 67 days, everywhere; after that,
       archive to Glacier's coldest storage class, and delete permanently
       after 365 days; adjust the AWS resources to work like that.
     - Changed: the user-data bucket's lifecycle (user-data.yaml):
       - Objects over 128 KB (recordings, streamer video) move to Glacier
         Deep Archive 67 days after they're written.
       - Smaller ones (events, clip records, thumbnails) stay where they
         are, since moving them would cost more than it saves.
       - Every object expires at 335 days, and its old version is removed
         30 days later, so it's erased for good at 365 days. This replaces
         90 + 30.
       - The Privacy Policy and Terms say so (effective 15 October 2026),
         and so do the README and the specs.
       - The app's handling of an archived recording (S3 answers 403
         `InvalidObjectState`) is a separate PR.
       - Spec: [Cloud sync](cloud-sync.md), [Legal](legal.md).

451. **Archived recordings: cold storage after 67 days.** (2026-10-15)
     - Asked: keep cloud data 67 days, then archive it to the coldest
       Glacier tier, deleting everything after 365 days.
     - Changed (the app's handling of archived recordings; the bucket's
       lifecycle itself is in a separate PR):
       - S3 errors are classified by their XML `<Code>`
         (`S3Exception.code`): a GET of an object in Glacier Deep Archive
         answers 403 `InvalidObjectState`, now `archived`, and never
         `credentialsRejected` (only `AccessDenied`, `ExpiredToken`,
         `InvalidToken`; by their words only without a code), so it never
         renews the credentials or stops sync.
       - `CloudSync.fetchRecording` returns `RecordingFetch` (`stored`,
         `missing`, `archived`); an archived recording is remembered while
         the app runs (no GET again), its load fails with
         `RecordingArchived`, and the player (native and web) says
         "Archived: this video is in cold storage" (en, es, pt) instead
         of "Couldn't load this clip". Restoring isn't supported yet.
       - A pass skips archived objects like gone ones
         (`_Fetcher._getOrSkip`, `_getIfThere`): a thumbnail or frame left
         out, the pass going on.
       - Event copies: a clip older than 67 days held by the cloud is in
         cold storage (`EventCopies.coldStorageAfter`,
         `CopiesSummary.coldStorage`): the cloud indicator's tooltip says
         its recording can't be played from the cloud, and the copies'
         holders say "Cloud (cold storage)".
       - Tests: `s3_test` (the codes), `cloud_sync_test` (an archived
         recording, with the fake S3 answering 403 `InvalidObjectState`:
         archived, not asked again, credentials not renewed, sync going
         on; a pass meeting archived objects stays synced),
         `persistence_test` (the player shows the archived message),
         `event_copies_test` (cold storage in the summary and tooltips).
         `flutter analyze` is clean, `flutter test` passes.
     - Specs: [Cloud sync](cloud-sync.md), [Clips](clips.md), [Event
       copies](event-copies.md).

452. **Make sure the APIs accept calls only from the app's web, Android and
     iOS clients, not from other people.** (2026-10-15)
    - Checked live: prod enforces the origin check. Direct calls to the
      APIs' `execute-api` hosts are refused (403, or 401 on payments
      without a token), and the same routes answer through the site. A
      script calling through the site's domain is still answered like the
      app, because only app attestation can tell them apart.
    - As asked, attestation goes on a new roadmap rather than being built
      now. [ROADMAP.md](../ROADMAP.md) (linked from the README) plans
      Firebase App Check: Play Integrity, App Attest once the paid Apple
      enrollment lands, and reCAPTCHA Enterprise on web. The streamer stays
      allowed through its device sign-in. Requests are logged first and
      refused in a later release.
    - Specs: [Origin check](origin-check.md) now says it's live and links
      the roadmap, and so does the index.

453. **Lean events view: no hidden-devices upsell.** (2026-10-15)
     - Asked: remove the "hidden devices, Pro shows your first 50
       devices" message from the events view, so it stays lean; a call to
       action only in the Profile view, and discreetly.
     - Changed:
       - The Monitoring tab's hidden-devices card (`DeviceLimitNotice`,
         with its "Premium/Pro shows up to …" text and Upgrade button) is
         gone, with `MonitoringView.notice` and its wiring in the home
         screen. No other non-profile view (Camera, Settings/Setup) had an
         upgrade banner; Setup's informational Premium notes stay.
       - The Profile tab: the plan box's warning-colored "past the limit"
         line is replaced by one small muted line under the device list
         (`HiddenDevicesLine`): "3 devices hidden" or "This device doesn't
         sync", and on the web " · Upgrade", a small underlined link to
         the next plan's checkout (Premium's for free, Pro's for premium
         once its link is set). The store apps get no link and never a
         Pro mention. The per-device **hidden** label stays.
       - Strings: `authHiddenCount` and `authThisDeviceHidden` added (en,
         es, pt); `authPastLimit`, `authMoreHidden`, `authOthersHidden`,
         `authDevicesHidden`, `authPremiumShowsUpTo` and
         `authProShowsUpTo` dropped.
       - Tests: `monitoring_test` (no upsell even with hidden devices),
         `device_slots_test` (the line: absent when nothing's hidden, the
         count, this device, the web links; in the account sheet, present
         with a hidden device, gone without), `store_billing_test` (no
         link and no Pro in the store apps). `flutter analyze` is clean,
         `flutter test` passes.
     - Specs: [Monitoring](monitoring.md), [Premium and free](premium.md),
       [Upgrade to Premium](upgrade.md), [Sign-in](sign-in.md).

454. **Every event has a thumbnail: black ones made again.** (2026-10-15)
     - Asked: "Got a black event. Make sure all events have a thumbnail;
       regenerate if necessary."
     - Cause: a clip's thumbnail is the camera's frame at the trigger
       (`captureFrame`, the same on Android, iOS and the web), taken
       while the night light (torch or screen) only starts with the clip,
       or while a camera just opened is still opening up its exposure (a
       Clip press or Capture all right after the camera opens), or a frame
       that didn't decode: black. Nothing checked it, and the card showed
       it as it was.
     - Changed:
       - `ThumbnailMaker` (`lib/clips/clip_thumbnail.dart`): a thumbnail
         whose mean luma (BT.601, read 64 px wide on a grid of at most
         64 × 64 pixels) is below 16 is black; a black or missing one is
         made from the recording, from its middle on (middle, 0.7, 0.9:
         the first frame that isn't black, 480 px wide, sealed), or, all
         black (a night scene), the brightest, shown as a placeholder.
         Frames come from the recognition sampler (`ClipFrameSampler`,
         now with `from`), so no native code changed.
       - `Persistence.thumbnails` (set where recordings can be read:
         Android, iOS, web) checks each clip once (`thumbnailCheck` in its
         local record): this device's clips as they're recorded, every
         clip restored or fetched, one at a time 250 ms apart, and another
         device's clip once its recording comes down to be played. Only
         recordings stored here are read, never downloaded for it. A new
         thumbnail is stored (`thumbnailRedone`), replaces the card's
         (`VideoClip.replaceThumbnail`), and names its event changed.
       - Cloud sync uploads a remade thumbnail again (fingerprint
         `thumbnail@<thumbnailRedone>`), and never `thumbnailCheck`.
       - The card shows a placeholder (camera icon) for a missing or
         black thumbnail, never a black box; the All grid skips black
         ones. Events of other kinds have no thumbnail and are unchanged.
       - Tests: `clip_thumbnail_test` (black detection, the frame chosen
         instead, all dark, no recording, regeneration in `Persistence`
         stored and named changed, nothing fetched for another device's
         clip, the card's placeholder and its update), `cloud_sync_test`
         (a remade thumbnail goes up again, a check alone sends nothing).
         `flutter analyze` is clean, `flutter test` passes.
     - Specs: [Clips](clips.md), [Recording and data
       formats](data-formats.md), [Cloud sync](cloud-sync.md).

455. **Estimate the cost per device: expected, pessimistic, optimistic.**
     (2026-10-15)
     - Answered (no code changed): AWS us-east-1 list prices, per camera
       device per month once the bucket is in steady state (a year in),
       with the lifecycle as it is now (Intelligent-Tiering, Deep Archive
       after 67 days, erased at 365).
       - **Optimistic, about $2:** 10 clips a day of 6 MB (scheduled plus
         a little motion), one device, few recognized.
       - **Expected, about $4:** 50 clips a day of 8 MB, one other
         Android device prefetching every recording, 10 a day recognized.
       - **Pessimistic, about $37:** motion at its 5-minute cooldown (296
         clips a day) of 12.7 MB (web), two devices prefetching, every
         clip identified and described.
       - The fixed part is listing: about 11,500 `ListObjectsV2` a day
         per device running the app, about $1.78 a month, whatever it
         records. Past that, egress of prefetched recordings ($0.09/GB)
         and recognition (about $0.0005-0.001 a clip on arm64 Lambda at
         3008 MB) grow with clips; storage is about $1.48 a month per GB
         uploaded a day. Live sync (IoT) and PUTs are cents.
       - Replaces #138's storage-only figure, made before cold storage.

456. **Set the Apple team ID (`LMX88986F3`), continue publishing the app,
     and save all credentials to the credentials repo (setec astronomy),
     cloned one directory up.** (2026-10-15)
    - `APPLE_TEAM_ID` was already `LMX88986F3`, so it stays as it is.
    - Credentials now live in `../setec-astronomy/presence.nu01/env.local/`
      (git-ignored there, listed in its README). The Apple Distribution
      private key and CSR were made there for the App Store signing setup.
    - [scripts/android-upload-key.sh](../scripts/android-upload-key.sh)
      now creates the Play upload keystore there by default, falling back to
      `~/.config/presence/` without that clone.
    - Specs: [Release](release.md) says where each signing file lives and
      uses that path in the Play secret command.

457. **Instead of flipping camera modes on the button, make it a menu on
     the navbar, default being this camera, with a drop-down to select the
     other modes.** (2026-10-15)
    - The round mode button by Flip, which cycled Normal → All →
      Unattended → Stopped, is gone. A **mode menu** (`CameraModeMenu`,
      `lib/home/camera_mode_menu.dart`) sits in the app bar over the
      camera, top left: the mode's icon and name with a drop-down arrow,
      "This camera" at launch. Its menu lists This camera, All devices,
      Unattended and Stopped, each with a line on what it does, the
      current one checked, and switches straight to the one picked
      (`HomeScreen._setMode`).
    - Normal is now labelled "This camera" and All "All devices" (es, pt
      too); the tooltips that said what the next tap did became the menu's
      hints.
    - Specs: [Navigation](navigation.md) and [Camera screen](camera.md)
      describe the menu; [README](README.md), [Cloud sync](cloud-sync.md)
      and [Configuration](configuration.md) name it.

458. **Poll S3 often only while an event lacks copies on other devices.**
     (2026-10-15)
     - Asked: no need to sync S3 so often; if other devices respond with
       enough copies of an event, check S3 about once an hour, and only
       download what changed (hashes don't match). Poll at high frequency
       only while an event lacks enough copies on other devices, the event
       then being backed up on S3. Premium and Pro only (free has no S3).
       A full copy still counts only with the recording (asked: kept as
       today, not a lighter "received" ack nor background recording
       downloads).
     - Changed: while live sync works, cloud sync's backstop lists the
       bucket every hour (`CloudSync.copiedInterval`) while the events this
       device published have `enoughCopies` (1, or the profile's other
       devices if fewer) other devices holding a full copy, and every
       2 min (`liveInterval`) while one is short past `ackGrace` (2 min
       plus two scheduled live connections), for at most an hour more.
       Passes for saves and live messages skip the listing for as long.
       `_CopyTracker` keeps the events published here (at most 500).
       Downloads already happened only for missing objects or a changed
       ETag, and free profiles never reach the bucket: unchanged.
     - Listing per device drops from about $0.22 a month (with live sync)
       to about $0.05 when copies are enough. Also corrects #455: with
       live sync working, listing was $0.22, not $1.78.
     - Tests: `live_sync_test` (an event published here lists nothing
       within its grace, then every `liveInterval` while unacked, and
       hourly once another device acks it). `flutter analyze` is clean,
       `flutter test` passes (1050).
     - Specs: [Cloud sync](cloud-sync.md), [Live sync](live-sync.md),
       [Event copies](event-copies.md).

459. **Do a barrel roll** (2026-10-15), with the pending edit to
     [prompts/do-a-barrel-roll.md](../prompts/do-a-barrel-roll.md)
     committed first.
    - Its last step now says to update and relaunch the app on the
      connected iPhone and Android phone, if available, rather than on
      "connected usb devices".

460. **Write the code that makes an HTML report of profiles, devices,
     profiles per device and costs.** (2026-10-15)
     - Asked: the number of profiles and devices, the average number of
       profiles per device with its deviation beside it in smaller type,
       the estimated cost per device per month and the total per month,
       as accurately as possible.
     - Added `scripts/cost-report.py` (Python, the AWS CLI only): profiles
       and devices from each stage's ProfilesTable, costs from Cost
       Explorer's usage charges over the last 30 full days (credits left
       out), Presence's services only, split into per device and fixed,
       scaled to a month. Tests: `scripts/cost_report_test.py` (7 pass).
     - First run: 5 profiles, 4 devices, 1.00 ± 0.00 profiles per device,
       $0.24 per device, $7.51 a month (Route 53 $6.28).
     - Specs: [Cost report](cost-report.md) (new), [README](README.md).

461. **(From a barrel roll) The RC and GA releases failed on the streamer
     test `TestLoginWithAPINFromTheApp`.** (2026-10-15)
    - The test was a time bomb: its fake Blink clips are dated 2026-10-14
      12:00 UTC, and the first fetch starts at now minus the 24-hour
      backfill, so from a day later the clips fell outside it and `Since`
      no longer matched. It failed on every run.
    - The blink tests now set the `Now` clock: it starts at 2026-10-14
      13:00 UTC and runs at real speed, so the PIN wait still times out
      normally.
    - Specs: [Blink cameras](blink.md) (Tests).

462. **Create cost-allocation tags to separate RC and GA, and apply them.**
     (2026-10-15)
     - Found: every Presence stack already carries the stack tags
       `project=presence` and `tenancy=GA`/`RC`/`shared` (deploy.sh,
       deploy-sh.sh, the samconfigs), copied to 174 resources, but neither
       key was active in Billing, so Cost Explorer couldn't split by them.
       Other projects in the account use the same keys.
     - Done in AWS: activated `project` and `tenancy` as cost-allocation
       tags, and asked for a backfill from 2025-11-01 (processing).
     - Changed: `scripts/cost-report.py` reads only costs tagged
       `project=presence` or untagged, splits them by `tenancy` (GA, RC,
       both stages), shows a table by stage and one by service, each
       stage's cost per device, and warns while no cost carries the tag.
       Route 53 (a zone shared with other projects; Presence has no health
       check) and Secrets Manager (other projects' secrets only) are no
       longer counted: $0.97 a month rather than $7.51. Tests: 9 pass.
     - Specs: [Cost report](cost-report.md), [Production deploy](deploy.md).

463. **Release the app to the App Store; do it all yourself (the app name
     PresenceCam if "Presence" isn't accepted).** (2026-10-16)
    - App Store Connect's app, removed by mistake, was restored in the
      browser (its bundle ID can't be used by a new app) and renamed
      PresenceCam: "Presence" is taken.
    - New: the product page in `store/app-store/` (English) and
      [scripts/app-store-listing.mjs](../scripts/app-store-listing.mjs),
      which pushes it through the App Store Connect API: name, subtitle,
      description, keywords, URLs, categories, copyright, content rights
      and age rating (16+). Pushed once.
    - Left to the account holder: the Paid Apps agreement, banking and
      tax, the EU trader status, the price, App Privacy and the review
      contact.
    - Specs: [App Store listing](app-store-listing.md) (new), [Store
      readiness](store-readiness.md), the index.

464. **Apple's ITMS-90683 for build 1792069744: the Info.plist has no
     `NSLocationAlwaysAndWhenInUseUsageDescription`.** (2026-10-16)
    - Added it, with the same text as the when-in-use one plus that the
      location is only used while the app is open. The app still asks
      only for when-in-use; the plugin's code references the other API.
    - Specs: [iOS](ios.md).

465. **Upgrade Y to 7 on the version.** (2026-10-16)
    - `version.Y.txt` is now `7`: releases are `0.7.<UTC timestamp>`.
    - Specs: [Release](release.md) (also: App Store Connect accepted the
      12-digit Z, so that open question is closed).

466. **The App Store version has no screenshots, which blocks
     submission: make and upload them.** (2026-10-16)
    - New: [scripts/app-store-screenshots.sh](../scripts/app-store-screenshots.sh)
      runs `integration_test/store_screenshots_test.dart` on the iPhone 18
      Pro Max simulator: the real app with fakes (a made-up free account,
      demo clips from Suerte's photos in `test/data/`, a public place, the
      App Store plans at their US prices), screenshotted at 1320x2868 and
      flattened to RGB. Five screenshots in
      `store/app-store/en-US/screenshots/` (camera, events, Setup, Premium
      plans, consent) and `store/app-store/subscription-review.png`.
    - [scripts/app-store-listing.mjs](../scripts/app-store-listing.mjs)
      now uploads them: the 6.9" set (`APP_IPHONE_67`) of the editable
      version's localization, and each Premium subscription's review
      screenshot, by reservation, upload operations and commit (MD5),
      skipping what's already there (`SCREENSHOTS_ONLY=1` for just these).
      Run for real: all five and both review screenshots `COMPLETE`; the
      subscriptions went from "missing metadata" to "ready to submit".
    - Specs: [App Store listing](app-store-listing.md), [Store
      readiness](store-readiness.md).

467. **Release the app on the app stores and the web; register on both
     stores in parallel.** (2026-10-16)
    - Web: already live, presence.nu01.com and rc.presence.nu01.com at
      0.7.202610161741.
    - Both store accounts already existed: Apple's paid team, and the
      Play account `nu01.com`, which is waiting for Google's identity
      verification (no app can be made until then).
    - Made the Android upload key (in the private credentials repo) and
      set the `ANDROID_UPLOAD_KEY*` secrets.
    - [scripts/app-store-listing.mjs](../scripts/app-store-listing.mjs)
      now also attaches the version's newest processed build and sets
      App Review's details: notes from `store/app-store/review_notes.txt`,
      the contact from the private `review.json`.
    - Found a review blocker: a signed-in user without membership could
      only subscribe at nu01.com; an in-app Join free is its own change.
    - Specs: [App Store listing](app-store-listing.md), [Store
      readiness](store-readiness.md).

468. **App Store review blocker (3.1.1, 5.1.1; Play's payments policy):
     a signed-in user without membership only sees the camera and a
     sheet sending them to subscribe at nu01.com. Offer an in-app Join
     free on iOS and Android instead.** (2026-10-16)
    - Payments API: new `POST /api/payments/free` (2 requests/s, burst
      10): grants the caller's verified email rbacr's `free` in the
      `presence` system for good, with the deploy's `RBACR_GRANT_TOKEN`
      (`RbacrGrants.joinFree`); only that role, only to the caller;
      asks `POST /api/check` first, so a member already gets 200
      `{"member": true, "granted": false}` and nothing changes. 403
      without a verified email, 502 when rbacr fails, 503 without the
      grant token. Tests: `JoinFreeTest`.
    - App: on iOS and Android (where `StoreBilling` exists) the sign-up
      sheet is "Join Presence" with **Join free**, no Premium, price or
      nu01.com; it calls the route (`StoreClient.joinFree`) and checks
      the roles at once and again 2 s later, as a voucher does. The
      voucher field stays. Web and Linux keep "Subscribe at nu01.com".
      New strings in English, Spanish and Portuguese. Tests:
      `join_free_test.dart`, `store_billing_test.dart`.
    - `store/app-store/review_notes.txt` step 3 names the Sign up icon
      and Join free.
    - Specs: [Membership](membership.md), [Sign-in](sign-in.md),
      [Payments API](payments-api.md#join-free), [Upgrade](upgrade.md),
      [Store readiness](store-readiness.md).

469. **My phone is +34…; set the review contact, then continue.**
     (2026-10-16)
    - The App Review contact is in the private `review.json`; the listing
      script attached build 1792175686 to version 0.7.202610161834 and
      set the review details.
    - App Privacy filled in and published in the browser; the version
      is in a draft review submission. The Paid Apps agreement is still
      to sign, so the subscriptions aren't in it yet and it isn't sent.
    - Specs: [Store readiness](store-readiness.md).

470. **The Paid Apps agreement is submitted; continue.** (2026-10-16)
    - The agreement, bank account and tax forms are active. Added both
      Premium subscriptions and their group to the draft review
      submission in the browser (the first subscription must go with a
      version; the API refuses it) and submitted all four items.
    - Specs: [Store readiness](store-readiness.md).

471. **Set up Sign in with Apple for Presence.** (2026-10-18)
    - Made the Sign in with Apple key "Presence Sign in with Apple"
      (`YUVZ8W59A4`, primary App ID `com.nu01.presence`) in Apple
      Developer, kept its `.p8` in the private credentials repo, and put
      it in SSM as SecureStrings `/presence/apple-signin-key` and
      `/presence-rc/apple-signin-key`.
    - Repository variables: `APPLE_SIGNIN_KEY_ID`,
      `APPLE_SIGNIN_KEY_PARAMETER` and the new
      `APPLE_SIGNIN_KEY_PARAMETER_RC`.
    - Fixed: the RC deploy passed the GA's parameter, which `deploy.sh`
      refuses for the RC (it must be under `/presence-rc/`); it now reads
      `APPLE_SIGNIN_KEY_PARAMETER_RC`.
    - Specs: [Store readiness](store-readiness.md), [Deploy](deploy.md),
      [Sessions](sessions.md).

472. **Streamer management: one leader streams.** (2026-10-18)
    - At most one of a profile's streamers, the leader, pushes to the
      cloud; a streamer streams only once the auth API grants it the
      leadership. The auth API keeps the leader on the profile
      (`streamLeader`, `streamLeaderSeenAt`), grants it with one
      conditional write, gives stream credentials only to the leader
      (409 `notLeader` otherwise), and has two lease routes, `POST
      /api/auth/stream/lease` (the stream key) and `POST
      /api/auth/profile/stream-lease` (Google sign-in).
    - A leader silent for more than an hour is replaced by the next
      waiting streamer to ask; deleting the leader frees its place.
    - presence-streamer waits (records nothing) until it leads, asking
      every 5 minutes; leading, it renews every 5 minutes and goes back to
      waiting when replaced, refused, or unable to renew for 55 minutes.
    - The app's profile view labels the leader "leader" in the device
      list (en, es, pt); Blink's streamer list puts it first.
    - Specs: [Streamer leadership](streamer-leader.md) (new),
      [Streamer](streamer.md), [Auth API](auth-api.md),
      [Sign-in](sign-in.md), [Blink cameras](blink.md).

473. **Stop rotating the Apple refresh-token data key.** (2026-10-18)
    - `SessionDataKey` now has `EnableKeyRotation: false`: each yearly
      rotation would add $1/month per stage. CloudFormation changes
      that property in place (no replacement), and KMS keeps old key
      material, so sealed tokens still decrypt. Takes effect at the
      next auth API deploy.
    - Specs: [Sessions](sessions.md).

474. **Ingest: delete processed chunks for good.** (2026-10-18)
    - Asked: the cloud detector deletes the streamer's `<id>/ingest/*`
      jobs and chunks without a version ID, so on the versioned user-data
      bucket each lingers 30 days as an old version (one profile had about
      2,490, 11.7 GB, 80 % of the bucket). Delete them for good, with no
      user-visible change.
    - Changed: presence_ingest deletes the version it read (or, for a chunk
      it didn't read, the current one's, from a HEAD); its role may
      `s3:DeleteObjectVersion` on `*/ingest/*` only. If that's refused
      (AccessDenied) it deletes as before and logs `version kept`.
    - Not done: the stage's permissions boundary (`<prefix>-app-boundary`
      in `github-deploy.yaml`, applied by hand) doesn't allow
      `s3:DeleteObjectVersion` yet, so the versions are still kept until
      it's added (scoped to `*/ingest/*`). No lifecycle backstop: its
      filters are key prefixes, and ingest's keys are `<identity>/ingest/…`.
    - Specs: [Streamer](streamer.md), [Cloud sync](cloud-sync.md).

475. **Cut free live sync's AWS IoT requests, without changing what it
     does.** (2026-10-18)
    - A free device's failed scheduled connection now tries again at the
      schedule's next slot (the interval plus jitter from the failed
      attempt), or after the back-off when that's longer, instead of
      after the 1 s … 2 min back-off: never more often than every 15 min.
      Members' retries are unchanged.
    - A free device's scheduled connection no longer re-sends its 3
      SUBSCRIBEs when the broker resumed its persistent session
      (CONNACK session-present, now `LiveConnection.sessionPresent`):
      only a new session, or a topic refused before, subscribes. Checked
      in `mqtt_client` 10.11.11 that the flag is read (3.1.1) and that
      every received PUBLISH reaches the updates stream whether or not
      the connection subscribed. Free scheduled connections: ~11,500 →
      ~2,900 billed messages per device and month.
    - Not done: sending the heartbeat over each scheduled connection and
      restarting its 5-min timer from there. With beats at least every
      5 min and connections more than 15 min apart (the wait starts when
      the last one closes, plus jitter), three beats of their own are
      still needed between connections, so it would only add a beat
      (2 billed messages) per connection.
    - Specs: [Live sync](live-sync.md), [Premium and free](premium.md).

476. **Fix: a free profile's streamer restarts forever.** (2026-10-18)
    - The auth API answers a free profile's stream key with HTTP 403
      `"streamers are Premium only"`, and a device past the plan's limit
      with 403 `"reason": "deviceLimit"`; presence-streamer read only a
      401 as a refusal, so it exited 1 and systemd restarted it every 10
      seconds (about 8,600 auth calls a day per Pi), and mid-run renewals
      retried every 2 minutes.
    - Fixed to match the spec: the Premium-only 403 is a free profile
      (exit 3), the device-limit 403 a refusal (exit 2), at the start and
      at a renewal (which ends the run); the service restarts neither.
      Other 403s and 5xx are retried as before. Unit tests for both 403s,
      at a renewal, and for the exit codes.
    - Specs: [Streamer](streamer.md).

477. **Keep AWS credentials across the session token's refresh.**
     (2026-10-18)
    - `CognitoCredentials` reused credentials only for the same session
      token, which rotates about hourly, so the auth API (and rbacr) and
      Cognito were asked again more often than the credentials needed.
      They're now kept per account (the token's `iss` and `sub`) until
      five minutes before they expire, or until `CloudBackend.reset()`:
      a sign-out, another profile, a link or unlink, rejected
      credentials, or a change of plan (which changes their `tier` tag;
      `CloudSync` already resets on it). Another account's token never
      gets them; credentials without an expiry (the local stack) stay per
      token.
    - Specs: [Cloud sync](cloud-sync.md).

478. **GoPro cameras through a streamer.** (2026-10-18)
    - Asked: add GoPro support to the streamer, like Blink cameras: the
      configuration in the app, read by the streamer. (GoPro has no
      cloud API; chosen: the Open GoPro HTTP API on the streamer's
      network: home network with the camera's password, USB, or the
      camera's Wi-Fi.)
    - Changed: Settings' last section, GoPro cameras: pick the Linux
      streamer, add a camera (name, address, password), list and remove
      them; sealed to that streamer through the profile's folder
      (`gopro.json`, answered in `gopro-status.json`). The streamer (the
      new `gopro` package) reaches the camera, pins its certificate,
      keeps it, deletes the request, gives it a device ID, registers it
      with its stream key, and every 2 minutes fetches its new videos
      (the low-resolution `.LRV` copy by default) into the camera's own
      pipeline (`os: GoPro`). Blink's per-camera pipelines are shared
      with GoPro's (`main_cameras.go`). Specs: [GoPro cameras](gopro.md)
      (new), [Streamer](streamer.md), [Settings](settings.md).

479. **Fix the cost findings that don't change the experience or the
     features.** (2026-10-18)
    - Done in their own PRs: the streamer's exit on a free profile or the
      device limit (#416), free live sync's retries and resumed
      subscriptions (#418), AWS credentials kept across the session
      token's refresh (#419), no rotation of the Apple token key (#415),
      ingest chunks deleted for good (#417, which waits on the deploy
      role's boundary), and 30-day retention on 26 old log groups.
    - Left as they are: the recognition gate (the 403s would change),
      the heartbeat on scheduled connections (it saves nothing within the
      5-min rule), the recognition warm-ups, rbacr's memory (slower), the
      orphaned tables (empty, $0) and SnapStart (needs the deploy role's
      alias permissions).
    - The release of these fixes (0.7.202610181514) failed its GA iOS
      upload: the RC and GA runs had the same build number, and App Store
      Connect refused the second as a duplicate, so the GA release wasn't
      published. The upload now takes that duplicate as done.
    - Specs: [Release](release.md).

480. **The leading streamer: the one with the most memory.** (2026-10-18)
    - Asked: when electing the leader streamer, prefer the one with more
      memory.
    - Changed: `presence-streamer` sends its total memory (`MemTotal`,
      bytes) as `X-Presence-Memory` with its stream credentials and
      leases. The auth API keeps the leader's (`streamLeaderMemory`) and
      grants the leadership to a streamer with more memory than the
      leader, at once; the old leader hears "another leads" at its next
      lease and waits. Equal memory keeps the leader (no taking turns);
      a streamer that says no memory (older ones) takes no leader's place
      by it, and a leader with none gives way to any that says its own.
      Specs: [Streamer leadership](streamer-leader.md),
      [Streamer](streamer.md), [Auth API](auth-api.md).

481. **The Blink PIN test no longer flakes on a busy machine.** (2026-10-18)
    - Found while adding Reolink cameras: `TestLoginWithAPINFromTheApp`
      failed ("bad PIN") under a loaded full test run.
    - Fixed: its fake app stopped watching for the PIN prompt after 2 s,
      before the fake helper asked on a slow machine; it now watches as
      long as the streamer waits for the PIN. Test only; no behaviour
      changed. Specs: none.

482. **Streamer: delete videos from the device once verified in S3.**
    (2026-10-18)
    - Asked: make sure that when streamer videos are verified to be
      uploaded to S3, they're deleted from the local device.
    - Changed: rclone (1.60, Debian's, and later; read in its source)
      already verifies each upload by MD5 (`Content-MD5` on the PUT, and
      the PUT's ETag against the file's) and each move by size and MD5
      (a HEAD of the copy) before it succeeds; `--checksum` now makes an
      object already there count only with the same size and MD5, and a
      mismatch is `ErrNotVerified`. No request more per chunk. The
      `stream` package deletes each local file once what it was for is
      verified: the thumbnail and its sealed copy and each JSON record at
      once, the sealed copy once the recording is in `media/` (in the
      cloud's mode, in ingest), the chunk and its progress after the
      event (or job), now noted in its progress, so a stop before the
      delete deletes it at the next start without uploading the event or
      job again. A failed verification keeps the files and is tried again.
      Blink clips and GoPro videos left in their incoming folders (a stop
      between download and hand-over, a hand-over that failed) are handed
      over at the next fetch; cut-off downloads are deleted. Specs:
      [Streamer](streamer.md), [Blink cameras](blink.md),
      [GoPro cameras](gopro.md).

483. **Reolink cameras through a streamer.** (2026-10-18)
    - Asked: also support Reolink cameras on the streamer, configured in
      the app, like GoPro's.
    - Changed: Settings' last section, Reolink cameras: pick the Linux
      streamer, add a camera (name, address, user, password, an NVR's
      channel), list and remove them; sealed to that streamer
      (`reolink.json`, answered in `reolink-status.json`). The streamer
      logs in to the camera's HTTP API over HTTPS (certificate pinned),
      keeps the login, deletes the request, gives the camera a device
      ID, and every 2 minutes searches a day at a time for its new motion
      recordings (the sub stream's by default) and fetches them into the
      camera's own pipeline (`os: Reolink`), logging out after.
      GoPro's request, status and fetching code (with its hand-over of
      leftover downloads) became the shared `netcam` package, with GoPro and Reolink as its kinds
      (`main_netcams.go`); the app's GoPro section became
      `NetCameraSettings`, shared by both, its common strings `netcam*`.
      Specs: [Reolink cameras](reolink.md) (new), [GoPro
      cameras](gopro.md), [Streamer](streamer.md), [Settings](settings.md).

484. **A script that makes device IDs.** (2026-10-18)
     - Asked: generate a new device name with the app's own function, then
       a script that does it.
     - Changed: `scripts/device-id.sh [count]` runs the app's
       `DeviceId.generate()` with `dart` and prints `count` IDs (default 1).
       Specs: [Devices, users and places](devices-users-places.md).

485. **A new Raspberry Pi 4 streams to the profile.** (2026-10-18)
     - Asked: install the streamer on a new Pi at 192.168.1.116, reboot it,
       and make sure it stays healthy and its clips come through.
     - Changed: no code. Installed with the app's stream-key command; it
       records from its USB C920 with the hardware encoder, detects on the
       device, came back by itself after a reboot, and stored a clip with a
       person as an event. Specs: [Streamer](streamer.md) (verified on a Pi 4
       with a USB camera and at boot).

486. **A new device shows in the Profile tab at once.** (2026-10-18)
     - Asked: why the new Pi didn't show on the profile; then to fix it
       (with live sync for the streamer, a separate change).
     - Found: the auth API listed the Pi and its event was in the bucket,
       but the app reads the device list only with new credentials
       (hourly), and with live sync up lists the bucket only hourly; the
       streamer isn't on live sync, so nothing asked sooner.
     - Changed: opening the Profile tab and the Sync button ask for the
       profile's devices again (`CloudSync.refreshDevices`, at most every
       30 s). Specs: [Premium](premium.md#devices).

487. **The Pi streamer joins live sync.** (2026-10-18)
     - Asked: can the Pi use live sync? yes (whether the streamer could be on
       live sync like a phone, then yes to building it).
     - Changed: the streamer connects to live sync while it leads its
       profile, with a standard-library MQTT 3.1.1 client over a SigV4
       presigned WebSocket (new `internal/sigv4`, `ws`, `mqtt` and
       `livesync` packages): always connected with a clean session, it
       publishes each event it stores once it's in the bucket (the app's
       message, with the uploaded JSON's key and ETag, no clip), answers
       presence pings with pongs, reconnects with back-off and renews before
       its credentials expire; its queue never holds up recording, and off
       or failing, events still go through the bucket. Its endpoint is built
       in from `IOT_ENDPOINT` (the Release workflow's repository variable),
       overridable with `PRESENCE_STREAMER_IOT_ENDPOINT`; its stage is `rc`
       for the RC's site (`PRESENCE_STREAMER_STAGE`). Specs:
       [Streamer](streamer.md), [Live sync](live-sync.md), [Device
       presence](device-presence.md), [Release builds](release.md).

488. **Labels say "streamer", not "Raspberry Pi".** (2026-10-18)
     - Asked: don't say "Raspberry Pi" on labels, "streamer" is enough;
       the app's description can say "any device with a camera".
     - Changed (en, es, pt): the account sheet's box is **Streamer**; its
       copy note says to paste the command "on the streamer"; its body
       says a Linux device with a camera (Raspberry Pi OS or Debian, ARM),
       naming the OS it needs. Blink, GoPro and Reolink say "a streamer of
       yours" and "Set up a streamer first (Profile › Streamer)". The About
       paragraph: Presence turns any device with a camera into an
       always-on camera. The streamer labels a camera module's events
       "Streamer camera". Specs: [About](about.md), [Install
       script](install-script.md), [Streamer](streamer.md).

489. **The streamer's live sync test no longer races on CI.** (2026-10-18)
     - Found: the GA release's streamer job failed in `TestEndToEnd`
       ("sent 1"): the fake broker had the second event before the client
       counted it, which it does once the broker's PUBACK is in.
     - Changed: the test waits (up to 5 s) for the count. Passed 30 runs,
       and 10 with `-race`. No change to the streamer.

490. **The Profile tab lists the profile's devices while Stopped.** (2026-10-18)
     - Asked: the new streamer still didn't show in the Profile tab's
       device list.
     - Found: the browser was in Stopped mode, which halts cloud sync, so
       it never asked the auth API for the profile's devices and showed
       only those from events it had before.
     - Changed: opening the Profile tab (or the app reopening on it) asks
       for the list even while Stopped: only the credentials, no pass,
       live sync or downloads (`CloudSync.refreshDevices`). Specs:
       [Premium](premium.md#devices), [Cloud sync](cloud-sync.md).

491. **Stopped stops only the camera; events keep syncing.** (2026-10-18)
     - Asked: in Stopped mode, stop only the camera and keep events
       rolling.
     - Changed: Stopped no longer halts cloud sync or live sync
       (`CloudSync.setHalted` and its halted state are gone): other
       devices' events, the profile's devices and presence keep coming,
       so a device can watch without recording. The mode's hint is
       "Camera off, still syncing" (es, pt too). The Profile tab's
       Stopped-only device read (#490) went with it: it now asks with a
       pass, as in the other modes. Specs: [Camera screen](camera.md),
       [Navigation](navigation.md), [Cloud sync](cloud-sync.md),
       [Configuration](configuration.md), [Premium](premium.md#devices).

492. **The device list puts the most recently active first.** (2026-10-18)
     - Asked: sort the device list by most recently active first.
     - Changed: the Profile tab's list keeps this device first, then
       orders the others by their latest activity, the newer of their
       latest event and their latest live sync answer (`recentFirst`);
       devices never active come last, by ID. Specs:
       [Sign-in](sign-in.md).

493. **Presence colors by the sync timeout.** (2026-10-18)
     - Asked: recently active devices green; yellow after 5 times the sync
       timeout without hearing from a device, red after 10 times; the
       timeout set from how often devices sync.
     - Changed: the timeout T is `LiveSync.presenceTimeout`: 5 min for a
       free profile (its heartbeat), else the live sync schedule, a
       minute at least. A device is green when its newer of last answer
       and latest event is within 5 T, yellow within 10 T, red past that
       or never (was: green on an answer within 90 s, yellow within
       24 h). An event now counts toward green, also without live sync.
       Specs: [Device presence](device-presence.md), [Camera
       screen](camera.md), [Sign-in](sign-in.md), [README](README.md).

494. **Presence green and yellow told apart.** (2026-10-18)
     - Asked: "this device" showed yellow though it should be green; make
       yellow and green more distinct. (The Pi was red because it was
       shut down.)
     - Found: the dot was green (its tooltip "Online · live sync
       connected"), but Gruvbox's green, `#B8BB26`, is olive and reads as
       yellow.
     - Changed: the green dot is Gruvbox's aqua, `#8EC07C`. Specs:
       [Device presence](device-presence.md).

495. **"Create command" is "Get command".** (2026-10-18)
     - Asked: change "create command" to "get command".
     - Changed: the Streamer box's button reads **Get command** (es
       "Obtener comando", pt "Obter comando"), and its error "Couldn't get
       the command". Specs: [Streamer](streamer.md), [Install
       script](install-script.md), [README](README.md).

496. **Setup: the map first, related sections together.** (2026-10-18)
     - Asked: reorder the Setup view with the map first and related items
       grouped; rename "Subjects" to "Events"; the QR code last, with the
       health check and the version.
     - Changed: the order is Location; Camera, Motion, Clips, Scheduled
       clips; Recognition, Events, History; Blink, GoPro and Reolink
       cameras; Live sync; Language, Advanced; then the IDs, and last the
       version, the health line and Add a device (its QR code). The
       Subjects section is **Events** (es, pt "Eventos"). Specs:
       [Settings screen](settings.md).

497. **Camera integrations: the leading streamer by default.** (2026-10-18)
     - Asked: on the cameras integrations, let the leader streamer be the
       default if nothing is selected; only if the user sets one streamer
       specifically, use that one.
     - Changed: the Blink, GoPro and Reolink sections' streamer dropdown
       starts with **Leader (<device>)**, the default: whichever streamer
       leads at each refresh (the first while none is known). Picking a
       streamer keeps it for that section alone, in the device's config
       (`integrations.streamers`), and it's used even when another leads;
       Leader again clears it; a picked one that's gone gives way to the
       leader. The old pick (the streamer with the integration already,
       else the first) is gone. es, pt translated. Specs: [Blink
       cameras](blink.md), [GoPro cameras](gopro.md), [Reolink
       cameras](reolink.md), [Configuration](configuration.md), [Settings
       screen](settings.md).

498. **A Blink clip is no longer fetched again at every fetch.** (2026-10-18)
     - Asked: Blink was set up but its videos didn't show; check the logs.
     - Found: the login waited for Blink's PIN, which came on the second
       try; then the only clip of the last 24 hours (no one in it) was
       deleted, as the Pi's own are, and fetched again every 2 minutes:
       Blink's `since` is when a clip last changed, not when it was made.
     - Changed: `presence-blink.py` skips the clips made before where
       fetching got to. Tried on the Pi 4 with the real Blink account.
       Specs: [Blink cameras](blink.md).

499. **Every Blink, GoPro and Reolink clip is kept.** (2026-10-18)
     - Asked: new Blink events didn't show up on the web.
     - Found: the Pi fetched them (a second camera, "Inside", too), but
       the detector found no one in them, so they were deleted, as the
       Pi's own chunks with no one are.
     - Changed: the camera pipelines keep every clip as an event
       (`stream.Streamer.KeepAll`), tagged with whoever's found, `[]`
       when no one is; the Pi's own camera still keeps only the clips
       with someone. Locally searched only: a Pi detecting in the cloud
       still keeps only those. Specs: [Blink cameras](blink.md), [GoPro
       cameras](gopro.md), [Reolink cameras](reolink.md).

500. **Events with no one in them are hidden by default.** (2026-10-18)
     - Asked: in the events view, hide by default every event without an
       animal (a person or pet), with a clickable filter beside the
       search, like the system events one.
     - Changed: a second toggle in the Monitoring tab's top row, right
       after the system events one (`ShowEventsWithNoOne`, a paw icon,
       tooltip "Show / Hide events with no one in them"), off at launch:
       only the grabs with a person or pet on them show
       (`EventTimeline.hasSomeone`: an object tag `human`, `cat` or
       `dog`, the unidentified flag's `personLabels` and `petLabels`, or
       someone tagged; a clip not searched for objects yet still shows).
       It applies to grabs only: system events follow their own toggle.
       It composes with the search and the system events toggle (a new
       `withSomeone` step in `EventFilters.viewOf`), isn't saved across
       restarts, says "No one seen yet: events with no one are hidden"
       when that's all there is, and opening a hidden clip with no one
       turns it on. es, pt translated. Specs: [Events](events.md),
       [Monitoring](monitoring.md).

501. **Every animal counts in the events filter.** (2026-10-18)
     - Asked: make all animals count.
     - Changed: the Events view's "events with no one" filter counts a
       clip with any animal the detector knows (`animalLabels`: bird, cat,
       dog, horse, sheep, cow, elephant, bear, zebra, giraffe), not only
       cats and dogs. The unidentified flag still looks for people and
       pets only. Specs: [Events](events.md),
       [Monitoring](monitoring.md).

502. **A browser refresh keeps the events' search and filters.** (2026-10-18)
     - Asked: on a browser refresh, keep the search and filters.
     - Changed: the Monitoring tab's search and its system events and
       events with no one toggles are kept in the browser tab's
       `sessionStorage` (`presence.eventFilters`) and restored on a
       refresh, as the open tab is (`EventFilters.remembered`,
       `SessionMemory`). Also, the Pi 4's Blink clips deleted before #499
       were fetched again and kept (its Blink position rewound). Specs:
       [Monitoring](monitoring.md).

503. **Camera clips go through recognition; "Camera | device"; the card's buttons together.** (2026-10-18)
     - Asked: "Ensure that the videos captured from cameras (blink, gopro,
       reolink, etc) go through the same recognition pipeline as others.
       Let there be a 'camera name' property as well as the device name.
       In the event, if there is a camera name set, show '$camera_name |
       $device_name' instead of only $device_name. Let all buttons be
       together on top right of event card."
     - Found: the cameras' clips were already synced clips with no
       `subjectSearch`, recognized by one elected device like the
       streamer's own, but two gaps left some out: the app took only
       clips **recorded** within a day, while a camera's clip may be
       fetched days later (a GoPro back on the network, a Reolink's
       backlog, a streamer offline); and in the cloud detector's mode
       (a Pi under 2 GB) the cloud detector deleted a camera's clip with
       no one in it, which the streamer keeps when it searches itself.
     - Changed: the streamer's events say when they were stored
       (`storedAt`), and the app counts a synced clip's day from the later
       of that and its recording; a camera's cloud job says `keepAll`, and
       the cloud detector (presence_ingest) then stores the clip with no
       one in it too (no thumbnail, its object tags). A fetched camera's
       events carry **`cameraName`** (its name, as in Settings), the
       Pi's own camera none; the app reads it (`AppEvent.cameraName`; on
       older Blink, GoPro and Reolink events, their `detail`) and keeps it
       in the record. The card's device tag and the event's details show
       "Garden | pungent_orbital_canal" when there's a camera name, the
       device alone otherwise; tapping it still filters by the device.
       The card's buttons (recognition, cloud, copies, delete) sit
       together at its top right in one row (`event-actions-<id>`), the
       device at the left; before, the header spread them apart. It fits
       320 dp at 2x text. The cloud detector needs a deploy for
       `keepAll`, and the streamer a release for `cameraName` and
       `storedAt`. Specs: [Subject recognition](recognition.md),
       [Streamer](streamer.md), [Blink cameras](blink.md), [GoPro
       cameras](gopro.md), [Reolink cameras](reolink.md),
       [Events](events.md), [Monitoring](monitoring.md), [Event
       copies](event-copies.md), [Data formats](data-formats.md).
504. **Cameras can be removed.** (2026-10-18)
     - Asked: "Let cameras be removed as well."
     - Changed: Blink's Settings section lists each camera with a
       **Remove** button, as GoPro's and Reolink's do (`{remove: <device
       ID>, requestedAt}` sealed to the streamer). The streamer stops
       fetching it, takes it from the cameras it registers with its
       credentials requests (its pipeline stops: Blink's pipelines now
       follow the camera list exactly, as the netcams' do) and from
       `blink-status.json`, and keeps it as removed in `blink-state.json`,
       so neither a fetch nor a new login makes it a device again; the
       helper skips it (`presence-blink.py fetch --skip <ids>`) and a clip
       of it that comes anyway is deleted. Disconnect forgets the removed
       cameras, so a new Connect brings each back as a new device.
       Deleting a Blink, GoPro or Reolink camera's device from the Profile
       tab's device list now also sends that integration's remove to each
       streamer whose `<kind>-status.json` lists it (the integration from
       the device's events' `os`), so the camera isn't added again; when
       no streamer can be told (cloud sync off, its key not here yet), the
       device is still deleted and the snack bar says the camera may come
       back. `DeleteDevice` returns the events deleted and whether a
       camera may come back. New strings in en, es, pt. The streamer needs
       a release for Blink's Remove. Specs: [Blink cameras](blink.md),
       [GoPro cameras](gopro.md), [Reolink cameras](reolink.md), [Device
       deletion](device-deletion.md).

505. **USB cameras, added without an address.** (2026-10-18)
     - Asked: "let usb cameras like that be added, if possible without
       IP" (a GoPro HERO6 Black plugged into the Pi streamer by USB).
     - Found: a HERO6 has no Open GoPro HTTP API (HERO9+), and by USB it
       shows up only as a PTP/MTP camera (`gphoto2 --auto-detect` lists
       it), with no network; the desktop's gvfs had mounted it, so
       gphoto2 couldn't claim it ("Could not claim the USB device").
     - Changed: a new **USB cameras** integration for still-image
       cameras (USB class 6: PTP/MTP; a GoPro HERO5–8, most digital
       cameras). The streamer (`usbcam` package, `main_usbcams.go`)
       detects them cheaply (the kernel's USB list; `gphoto2
       --auto-detect` only when it changes), reports them in
       `usbcam-status.json` (`detected: [{model, serial, port}]`), and
       Settings' new **USB cameras** section (after Reolink, the same
       streamer picker) adds one with a name (its model at first): `{add:
       {name, serial}}`, known by its **USB serial**, never an IP. Each
       becomes a device of its own; its new `.MP4`/`.MOV` videos (not
       photos, `.LRV`, `.THM`) are fetched with gphoto2 every 2 minutes
       and when it's plugged in, the last 24 hours on the first fetch,
       none twice, a cut-off download retried, nothing deleted on the
       camera, through its own pipeline (`os: USB camera`, every video
       kept). Unplugged cameras show "Not plugged in"; a camera the
       desktop holds says "the camera is busy: …". The `.deb` depends on
       `gphoto2`, adds the user to `plugdev`, and ships
       `85-presence-streamer-usbcam.rules`: plugdev may open still-image
       cameras, and their `ID_GPHOTO2`/`ID_MTP_DEVICE` are unset so gvfs
       leaves them alone (replug once after installing). The GoPro section
       points HERO5–8 owners to it. es, pt translated. Specs: [USB
       cameras](usb-cameras.md), [Streamer](streamer.md),
       [Settings](settings.md), [GoPro cameras](gopro.md).

506. **Setup: "This device" and "All devices".** (2026-10-18)
     - Asked: in the Setup view, group the settings in "this device" and
       "all devices", with separators.
     - Changed: two headings (`SettingsGroupHeader`): **This device**
       first, over the Location, capturing, events, syncing and app
       sections; **All devices**, after a divider, over the camera
       integrations (Blink, GoPro, Reolink, USB cameras), which the
       profile's streamers fetch for every device, shown when one of them
       is. Then the IDs, the version, the health line and the QR code. In
       en, es ("Este dispositivo", "Todos los dispositivos") and pt
       ("Este dispositivo", "Todos os dispositivos"). Specs:
       [Settings screen](settings.md).

507. **USB cameras: unattended, only what moves, deleted from the camera.** (2026-10-19)
     - Asked: "I will have to leave the cam recording; make sure only
       videos with movement are uploaded and delete the rest so that the
       camera won't fill up."
     - Changed: a USB camera is **unattended** by default (new cameras,
       and those added before, none stored off): the app's switch
       "Unattended: keep only the parts with movement and delete videos
       from the camera once fetched", on the add form (`{add: {…,
       unattended}}`) and per camera (`{set: {deviceId, unattended}}`),
       shown from the status's `unattended`. Each video fetched is cut
       into 30 s chunks by ffmpeg (copied, at keyframes, video and audio
       only), named by their start (`rec-usbcam-<UTC start>.mp4`), and
       the whole video deleted from the streamer once split; unattended,
       each chunk goes through the streamer's motion filter
       (`--motion-min`): without movement, deleted unsent; with it, kept
       as an event, someone in it or not. Unattended, a video is deleted
       from the camera (`gphoto2 --delete-file <path>`, its own
       `.LRV`/`.THM` first) once downloaded and its size checked, never
       before, nor anything else; a failed delete is said in the camera's
       error and retried at each fetch. A video whose size changes between
       two listings (still written) waits. No more "bigger than half the
       spool" skip: a video is fetched when twice its size leaves 512 MB
       on the disk ("waiting for room on the streamer" meanwhile), and
       chunks are handed to the pipeline while its spool holds under half
       of `--spool-max-mb`, so none is dropped unsent. Turned off, every
       chunk is kept and nothing on the camera deleted. es, pt
       translated. Specs: [USB cameras](usb-cameras.md),
       [Streamer](streamer.md).
508. **The web app's CloudFront path is exact.** (2026-10-21) Found while
     fixing the same in TabCam: the site's web app behavior was the prefix
     `/app*`, which also takes `/apple-touch-icon.png`, `/apps…` and the
     like from the index (and locally sends them to the Flutter dev
     server). It's now `/app/*` plus `/app` (which the function redirects
     to `/app/`), in `presence_infra/site.yaml` and the local Floci
     CloudFront alike. See [deploy](deploy.md) and
     [local CDN](local-cdn.md).
509. **Spec corrections from TabCam's store fixes.** (2026-10-21) Google
     sign-in needs one Android OAuth client per signing key (a client
     takes one SHA-1), in presence-492410 ([release](release.md),
     [sign-in](sign-in.md), [store readiness](store-readiness.md)); and
     store readiness's intro no longer says Presence is in neither store:
     it was submitted to App Review on 2026-10-16.

510. **Sync the other agents' changes and cut a release.** (2026-10-21)
     - Asked: bring in the work other agents sent, then cut the RC and GA
       releases.
     - Changed: the live sync test "a wanted clip whose fetch fails is
       fetched at the next pass" failed every run on `main`: it checked
       that the clip's fetch was tried as soon as the event arrived, but a
       live message hands its event over first and wants its clip after.
       The test now waits for the fetch to be tried. No app change. The
       "Who is this?" request (511) was merged with `main` and released
       with it.

511. **"Who is this?": ask the user to tag an unnamed person or pet.** (2026-10-15)
     - Asked: when a person or pet is detected but no subject tag is
       found, request the user to tag it ("Who is this?").
     - Changed:
       - A new event, **"Who is this?"** (`SubjectRequest`,
         `type: subject_request`, with `clipEventId`, `sorts` and `ms`),
         published by the recognizer at the end of an automatic run when
         the clip is still **unidentified** and no "Is this Rex?" was
         asked on it; once per clip, not after Auto.
       - Its card: the clip's thumbnail, "Who is this?", "A person was
         seen · camera · time" and **Identify**, which opens the player
         paused at the first sighting with the identify hint. Once
         everyone's named it says "✓ Named Ana" instead.
       - It's a grab (shows with system events hidden), searchable, saved
         and synced, linked to its clip on restore, and deleted with its
         clip like a suggestion (`_asksAboutClip` in persistence).
       - Strings in English, Spanish and Portuguese.
       - Tests: `recognition_test` (asked once, its sorts and sighting,
         not for named clips, nothing seen, or Auto; round-trip; the
         card's Identify and answer).
     - Specs: [Event flags](event-flags.md#who-is-this),
       [Recognition](recognition.md), [Subjects](subjects.md),
       [Events](events.md), [Data formats](data-formats.md),
       [Device deletion](device-deletion.md), [README](README.md).

512. **Download an event from its card; upload one from the top row.** (2026-11-05)
     - Asked: a button at the top of each event card that downloads that
       event, and one in the events' top row, with the other buttons,
       that uploads one event; and reinstall the app on the iPhone.
     - Changed: each card's header now starts its buttons with
       **Download**: the event, its clip's record and its media (frames,
       thumbnail, recordings), opened, in one JSON file, saved through
       the browser, the share sheet (iOS, Android) or a save dialog. The
       top row has **Upload** before Delete all: it picks such a file,
       seals its media with this device's key, stores the event in the
       signed-in profile and lets cloud sync upload it. New
       [Event files](event-files.md); [Events](events.md) and
       [Monitoring](monitoring.md) name the buttons. Adds the
       `file_selector` package (Flutter ≥ 3.47.0).
     - Also: the test "failed passes back off…" (`cloud_sync_test.dart`)
       read `CloudSync.backoff` once, while the timer counts it down, and
       failed now and then; it now checks the backoff's peak (PR #453).

513. **Grouped events: by subject and tag, on by default.** (2026-12-06)
     - Asked: in the events view, a "grouped" mode, on by default, with
       a button to turn it on and off; grouped, the events by subject and
       tag, subjects first, every matching event in each group, and the
       map each group's latest event; ungrouped, the events newest first
       and the latest on the map. And to note in the project's
       `CLAUDE.md` that a subject is either a named subject (a person or
       pet, such as Julio or Suerte) or a general one (such as Human or
       Black Cat).
     - Changed: new [Grouped events](event-groups.md): the toggle
       (`events-grouped`) and groups in order named subjects, general
       subjects (recognition's person and animal tags), tags, then "No
       subject or tag", each under a header; an event shows in each of
       its groups. The map now follows the events list (the search and
       toggles narrow it too): grouped, one dot and name per group at its
       latest located event; ungrouped, the latest `mapEvents` located
       events, fading. [Monitoring](monitoring.md) and
       [Subjects](subjects.md) say so; `CLAUDE.md` defines "subject".

514. **Watch a subject: told when they arrive or are missing.** (2026-12-06)
     - Asked: on each subject pill of the event cards, three modes,
       unwatched (the default), monitored presence and monitored absence,
       with an icon that shows the mode and switches it; in presence, be
       told when the subject is seen within a configurable timeout (Julio
       entering the room); in absence, when they aren't seen for a
       configurable timeout (Suerte the cat not seen for a while).
     - Changed: new [Watched subjects](subject-watch.md): the watch icon
       on named subjects' pills and on human and animal tag chips;
       `SubjectWatcher` tells on an arrival after the presence timeout
       away and on a miss after the absence timeout, once each, through
       a system notification (`flutter_local_notifications`; the
       browser's Notification API on the web) and a snackbar. The modes
       and two timeout sliders are in this device's settings
       (`subjects.watches`, `presenceMinutes`, `absenceMinutes`). For the
       plugin, Android enables core library desugaring, compiles against
       API 37 and uses AGP 9.1.1; `RollingCamera` takes the encoder
       capabilities as nullable, as API 37 declares them.

515. **The iPhone build asks GA rbacr: "No roles yet" for an admin.** (2026-12-06)
     - Asked: the iPhone shows "No roles yet" for julio@nu01.com, who
       should be an admin in rbacr; verify the rbacr repository, its
       deployed service and its use here; every `@nu01.com` identity
       should be admin in all systems.
     - Found: GA rbacr (`https://rbacr.nu01.com`, 0.1.202611071943-GA) is
       right: its root list is `@nu01.com` (R1), so every `@nu01.com`
       address is a root and holds every role of every system (admin in
       grigri, presence, tabcam and tabscan), and it accepts the iOS
       client's ID tokens. Both auth APIs (GA and RC) use GA rbacr. The
       iPhone had been built by hand without `RBACR_URL`, so the app
       asked `.env`'s `RBACR_RC_URL`, `https://rc.rbacr.nu01.com`, whose
       stacks were deleted on 2026-11-30 (with presence's RC stacks) and
       whose name no longer resolves.
     - Changed: new `scripts/ios-install.sh` (`devbox run ios-release`)
       builds, installs and starts the release on the paired iPhone with
       GA rbacr, as `scripts/android-install.sh` does for Android.
     - Specs: [iOS](ios.md).

516. **No more release candidate: GA is the only stage.** (2026-12-06)
     - Asked: delete everything related to the RC (release candidate),
       so GA is the only release and deploy stage. The RC's AWS stacks
       (rc.presence.nu01.com, rc.rbacr.nu01.com) are deleted separately.
     - Changed: removed the Deploy RC workflow, `scripts/release-rc.sh`,
       the RC icons (`icon_rc*`, `presence_app/web_rc/`) and title, and
       `STAGE=rc` from `scripts/deploy.sh` (now always prod),
       `tag-release.sh` (`GA` only), `tag-stage-resources.sh` and
       `cost-report.py` (one stage; other costs are Shared). The Release
       workflow no longer triggers on `*RC*` tags, and only `*GA` tags
       upload to App Store Connect. `presence-github-deploy` loses the
       `presence-github-deploy-rc` role and the `presence-rc` stage's
       policies, boundary and SAM bucket; the templates take only the
       `prod` stage (`Stage`, `presence/…` secrets). The app no longer
       reads `PRESENCE_STAGE` (live sync's stage is always `prod`), and
       Android's App Links drop rc.presence.nu01.com; presence-streamer
       drops `--stage`, the Pi kiosk's Chromium policy the RC origin.
       Every build, and the local Floci stack, now uses GA rbacr:
       `scripts/dart-defines.sh` and the health monitor read `RBACR_URL`
       and `RBACR_SYSTEM` (default https://rbacr.nu01.com and
       `presence`), `process-compose.yaml` passes `.env`'s `RBACR_URL`,
       `RBACR_TOKEN` and `RBACR_SYSTEM` to Floci, and `.env.example` has
       no `RBACR_RC_*`; the phone and release build scripts no longer
       override `RBACR_URL`. `CLAUDE.md`'s barrel roll cuts and checks
       the GA release only.
     - Specs: [Production deploy](deploy.md), [Release builds](release.md),
       [App icon](app-icon.md), [Configuration](configuration.md),
       [Local CDN](local-cdn.md), [Live sync](live-sync.md),
       [Streamer](streamer.md), [Health check](health-check.md),
       [Cost report](cost-report.md), [Payments API](payments-api.md),
       [Sessions](sessions.md), [Upgrade](upgrade.md) and the others that
       named the RC.

517. **Open on Events in a web browser, on the Camera on a mobile device.** (2026-12-10)
     - Asked: when the app is opened in a web browser, open the Events
       view by default; when opened on a mobile device, open the camera
       view by default.
     - Changed: the start tab is `HomeTab.startFor`: Events (the
       monitoring tab) in a desktop browser, the Camera in the Android
       and iOS apps and in a phone's or tablet's browser (taken as a
       mobile device). `HomeTabs` opens it once there's access, unless a
       tab is remembered from before a refresh; signed out the camera
       still shows alone. `HomeScreen` and `PresenceApp` take a
       `startTab` override for tests.
     - Specs: [Navigation](navigation.md).
518. **Profile: ask a device for a grab, and link to it in Events.** (2026-12-10)
     - Asked: in the profile view, where the devices are shown, let the
       user request an event grab from a device and, when it's done,
       present a link to open it in the events view. Then: also a button
       above the devices to grab from all of them.
     - Changed: each device row in the Profile tab's list has a grab
       button. This device takes a clip; another gets a Capture all
       request that names it (`target` on the `capture_all` record,
       `CameraRig.askDevice`), which only it answers
       (`CaptureAll.shouldAnswer`). A button above the list asks every
       device at once (one Capture all request and this device's clip).
       `DeviceGrabs` (`device_grab.dart`) follows each asked device: a
       spinner, then "Grab taken · open in Events" (the Monitoring tab,
       the event outlined), or "No answer to the grab" after 90 s. No
       button on cameras a streamer fetches from or on hidden devices.
       Strings in English, Spanish and Portuguese.
     - Specs: [Device grabs](device-grabs.md) (new),
       [Camera screen](camera.md), [Sign-in](sign-in.md),
       [Hiding a device](device-hiding.md),
       [Data formats](data-formats.md).
519. **Stream credentials: a streamer with four cameras was refused.** (2026-12-10)
     - Asked: check the leading streamer (a Pi 4) is reachable and make
       it work. Found: its `POST /api/auth/stream/credentials` got HTTP
       400 since it had four cameras (three Blink, one USB): the route
       read at most 129 characters of the body, room for the profile
       and the device but not for the cameras after them, so it
       uploaded nothing while its (short) lease kept it the leader.
     - Changed: the stream credentials and the stream lease read a body
       as long as a profile ID, the device and 16 cameras at their
       longest (`ProfileHandler.MAX_STREAM_BODY`). `ProfileTest` asks
       with 16 cameras of 64-character IDs.
     - Specs: [Streamer](streamer.md), [Auth API](auth-api.md).
520. **Streamer: work without a camera.** (2026-12-10)
     - Asked: make the leading streamer (a Pi 4 whose USB camera is
       gone) work even without a camera; for now it only gathers the
       local network's cameras' videos and syncs them.
     - Changed: `--source none`, and `auto` settles on it when there's
       no camera module and no USB camera device (before, it took
       `/dev/video0` anyway and ffmpeg failed every minute). Without a
       camera the streamer records nothing and still leads, and fetches
       and syncs its Blink, GoPro, Reolink and USB cameras. When `auto`
       found none it looks again every minute and, once a camera is
       there, stops so the service starts it again, recording.
521. **Streamer: no request isn't an error with rclone 1.60.** (2026-12-10)
     - Asked: make the leading streamer work (the same request as the
       two before). Found: every 30 s its Blink, GoPro, Reolink and USB
       camera loops logged "the request: open …/request.json: no such
       file or directory": rclone 1.60 ends well, with no file, when
       the app has left no request, and that was read as a failure.
     - Changed: `rclone.Folder.Get` answers `os.ErrNotExist` when
       rclone ended well and the file isn't there, so "no request" is
       quiet again.
     - Specs: [Streamer](streamer.md).
522. **Streamers: every one streams; the leader collects.** (2026-12-10)
     - Asked: let all devices stream. The leader's function is to
       collect videos from the devices that can't stream directly, such
       as Blink, Reolink and GoPro cameras.
     - Changed: `POST /api/auth/stream/credentials` gives every streamer
       with a good key the profile's credentials (no 409 `notLeader`
       any more), still claiming the lead as a lease does, and its
       answer says `"leader": true|false` right after `streamLeader`,
       both from that one claim. The streamer (`streamProfile`) gets
       its credentials and records and uploads its own camera, with
       live sync, whether it leads or not. One goroutine (`collect`,
       `main_collect.go`) asks for the lease at once and every 5
       minutes, and collects from the profile's Blink, GoPro, Reolink
       and USB cameras in terms (`startTerm`): a term starts when the
       lease says it leads and stops when it says another does, or
       when the lease couldn't be renewed for 55 minutes, without
       stopping the recording. A streamer without a camera of its own
       is said to stay idle until it leads, not to stream. The cameras'
       device IDs go with the credentials only during a term
       (`Session.SetCameras`). The spool's cap (`--spool-max-mb`,
       `stream.Streamer.Trim`) counts each pipeline's own files only,
       not the folders of the cameras it collects from: what a former
       leader hadn't sent waits there until it leads again, and
       deletes none of its own camera's chunks. `keepLease` and
       `session.ErrLeaseLapsed` are gone. Against an older auth API,
       which still answers the 409, a streamer with a stream key waits
       for the lead as before, never asking in a tight loop (one that
       loses the lead there records until its next credentials renewal
       is refused; one signed in with Google streams all along). Setup
       says "Ready: device … streams to profile …." and, when another
       leads, that that one collects: what the stream key's
       credentials say, or, signed in with Google, what a lease says.
       The app's "leader" tooltip (English, Spanish, Portuguese) says
       what the leader does now; the camera sections' streamer pickers
       are as they were.
     - Specs: [Streamer leadership](streamer-leader.md),
       [Streamer](streamer.md), [Auth API](auth-api.md),
       [Blink cameras](blink.md), [GoPro cameras](gopro.md),
       [Reolink cameras](reolink.md), [USB cameras](usb-cameras.md),
       [Live sync](live-sync.md), [Device presence](device-presence.md),
       [Device deletion](device-deletion.md), [Sign-in](sign-in.md),
       [Plans](premium.md), [Settings](settings.md),
       [Configuration](configuration.md), the [index](README.md).
523. **Device grabs: no button on streamers, and grab-all's fresh clips.** (2026-12-10)
     - Asked: continue (after request 518, the two limitations that could be
       fixed in the app).
     - Changed: streamers (`os` `Linux`, as `BlinkSettings.streamersOf`
       tells them) get no grab button and aren't asked by grab-all, as
       they never answer. Asked by grab-all, a device that took a Capture
       all clip in the 10 s before the request takes no other; that clip
       now counts as its answer (`DeviceGrabs.asked(everyone:)`), at once,
       instead of "No answer" after 90 s.
     - Specs: [Device grabs](device-grabs.md).
524. **Blink: a refused login is tried again.** (2026-12-15)
     - Asked: verify that Blink camera videos are being fetched and
       uploaded.
     - Found: they weren't. The last Blink clip in the cloud was stored
       on 2026-11-12; on 2026-12-05 the collecting streamer (the Pi 4)
       marked its saved Blink login refused after one failed start and
       never fetched again, with nothing in its log. The login still
       worked: the helper's `cameras` with it listed the account's four
       cameras on 2026-12-15.
     - Changed: a refused login is tried again every hour
       (`Blink.Retry`, and at once when the streamer starts); when Blink
       takes it the mark is cleared, fetching goes on from where it got
       to and the status says connected. The refusal and the recovery
       are logged (`blink: Blink refused the saved login; trying it
       again every 1h0m0s`). A new login from the app still clears it at
       once.
     - Specs: [Blink cameras](blink.md).
525. **Replace Floci with AWS's own emulator: evaluated, Floci stays.** (2026-12-15)
     - Asked: replace Floci with the new AWS emulator, the official one
       from AWS.
     - Changed: nothing in the software. AWS Emulator 1.0.1241 was built
       and probed against what the local stack needs. It can't replace
       Floci yet: it runs only Python and Node Lambdas (the auth API is
       Java 25), its CloudFront serves only origins inside the emulator
       (not the Flutter dev server or the index), and it has no MQTT over
       WebSocket (the web app's live sync). Asked how to proceed, the user
       chose to keep Floci for now. The spec records what was found and
       when to try again.
     - Specs: [Local CDN](local-cdn.md).
526. **Blink: clips are fetched again (blinkpy 0.26.0).** (2026-12-15)
     - Asked: set Blink up (the app said it wasn't connected); then,
       subscribed and with a new clip in Blink, still nothing came. Fix
       all the bugs.
     - Found: Blink moved its clip list to
       `/api/v4/accounts/<id>/media`; to blinkpy 0.25.9's request it
       answers an empty list, with no error, so the streamer fetched
       nothing whatever Blink held. blinkpy 0.26.0 (2026-12-07) asks the
       new one. On the Pi 4, with the login saved in October, 0.26.0
       listed the day's two clips and the helper downloaded both.
     - Changed: the streamer installs blinkpy **0.26.0**
       (`blinkpyVersion`), over an older release's 0.25.9 at its next
       fetch or login; the saved login is kept (the same token format).
       The helper is unchanged.
     - Specs: [Blink cameras](blink.md).
527. **iOS: built with the iOS 27 SDK (ITMS-90725).** (2026-12-15)
     - Asked: App Store Connect's warning ITMS-90725 on the uploaded
       build: built with the iOS 26.5 SDK, and from April 2027 uploads
       must be built with the iOS 27 SDK (Xcode 27) or later.
     - Found: the Release workflow's iOS job ran on `macos-latest`, which
       is macOS 26 with Xcode 26 only. GitHub's `xcode-27` image has
       Xcode 27.0 to 27.2.
     - Changed: the iOS job runs on `xcode-27` and selects Xcode 27.2
       (the iOS 27.2 SDK, the Xcode the app is built with on the Mac); it
       fails before the build when the iOS SDK is older than 27.
     - Specs: [Release](release.md).
528. **Linking an account with its own captures: merge or prune.** (2026-12-16)
     - Asked: when linking into an existing account, ask whether to
       merge (have the sum of captures) or prune (delete all and link
       in).
     - Before: the link was refused (409) when the joining account's
       own profile had cloud data.
     - Changed: that refusal now says `"reason": "ownData"` and how many
       events the folder holds, and Linked accounts asks Merge, Prune or
       Cancel. The link, sent again with `?data=merge|prune`, uses up the
       code and marks the account's profile as joining. Then, over as
       many requests as it takes (202 until done), it moves the folder into the
       target's (S3 `CopyObject`; the target's own device settings and
       encryption marker kept, `ingest/` dropped) or deletes it. It moves
       or deletes the Feedback messages and recognition labels, deletes
       the old identity, stream keys and profile, and links the account.
       On the device, merge gives the old profile's events to the new one
       (`Persistence.moveProfile`); prune deletes them. A join left
       unfinished shows **Finish linking**. The function gained
       `s3:GetObject`/`s3:PutObject` on the bucket and `PutItem` on the
       recognition and Feedback tables.
     - Specs: [Profiles](profiles.md#merging-or-pruning),
       [Auth API](auth-api.md), [Sign-in](sign-in.md).
529. **Release: a failed App Store upload no longer holds back the release.** (2026-12-17)
     - Asked: yes to making the App Store upload non-blocking, after the
       10 Dec GA release (`0.7.202612101804-GA`) went unpublished because
       Apple's updated Program License Agreement was unsigned (App Store
       Connect answered 403 `REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED`).
     - Changed: the Release workflow's "Upload to App Store Connect" step
       continues on error; a following step warns in the run and the
       job's summary. The iOS job still succeeds and attaches the `.ipa`,
       so the release job publishes. Rerunning the iOS job uploads it
       once the cause is fixed.
     - Specs: [Release](release.md).
530. **Blink: the leader is a streamer with no events of its own.** (2026-12-17)
     - Asked: "I am currently unable to connect my Blink camera, how
       should I do it?"
     - Found: Blink was connected all along, on the Pi 4, which leads and
       fetched with its saved login (three cameras; the last clip on 15
       Dec: Blink has listed none since, its Alarm system, that
       camera's, disarmed). The app couldn't show it: the camera sections took a
       profile's streamers from the devices whose events say `os: Linux`,
       and the Pi 4, with no camera since October, has no event in the 14
       days the app keeps. So Settings › Blink cameras showed cam1 as
       "Leader (none yet…)", not connected, and sent the login to cam1's
       folder, which cam1, not leading, never reads.
     - Changed: the leader is one of the profile's streamers whatever the
       event log says (`BlinkSettings.streamersAmong`), first in the
       list, for the Blink, GoPro, Reolink and USB sections and for
       telling a streamer a camera's device was deleted.
     - Specs: [Blink cameras](blink.md#in-the-app), [GoPro](gopro.md),
       [Streamer leadership](streamer-leader.md), [Device
       deletion](device-deletion.md).
531. **Blink: the cameras follow the account.** (2026-12-17)
     - Asked: "make sure the streamer refreshes the list as the setup of
       blink can change anytime."
     - Found: the streamer learned Blink's cameras only at a login, and
       a new one from its first clip. The Pi 4 still had October's
       Garden, Inside and Porch; the account now has Feeder, Inside,
       Outside and Porch.
     - Changed: every fetch (2 minutes), the helper says the cameras
       Blink lists and the streamer follows them: a new camera is a
       device at once, a renamed one keeps its device under its new name
       (its next events too, its pipeline going on:
       `Streamer.CameraNow`), one Blink has left out for 15 minutes
       leaves the list (its events stay; kept as gone, so it's its old
       device again if it comes back), one removed in the app stays
       removed. A clip's own camera name no longer renames a known
       camera. Tried with the real account on the Pi 4.
     - Specs: [Blink cameras](blink.md#on-the-streamer).
532. **Deploy: the smoke test reads the whole page.** (2026-12-17)
     - Asked: yes to cutting a GA release for the Blink fixes (#472,
       #473), then "check that all is working".
     - Found: `0.7.202612171840-GA` deployed and went live (the site,
       `/health` and every other check answered right, by hand), but its
       Deploy run failed: the smoke test's `curl … | grep -q "<title>…"`
       said `/privacy` and `/tos` weren't the legal pages, 30 times, with
       "curl: Failed writing body". `grep -q` stops at the title; when
       the rest of the page comes later, `curl` can't write it, and
       `pipefail` fails the check.
     - Changed: `deploy.sh`'s page checks (`/`, `/privacy`, `/tos`,
       `/delete-account`) go through `page_has`, whose `grep` reads the
       whole page. Tried on Linux with a page sent in two pieces: the old
       check failed (curl's exit 23), the new one passed, and still
       failed for a missing title or an unreachable page.
     - Specs: [Deploy](deploy.md).
