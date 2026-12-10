# Presence — software specification

The current specification of the product, one file per feature. Update the
feature files a request changes, and add a file when a request adds a
feature. [requests.md](requests.md) holds the history of requests that shaped
it.

## Product

Presence is a surveillance app. It shows live camera feeds and a stream of
events detected from them. The cameras are always recording, video and
audio, so a clip can include the moments before someone pressed Clip.

**Data belongs to profiles, not logins.** A [profile](profiles.md)
(`automatic_paranoid_axolotl`) exists only once someone signs in: the
first sign-in of an account makes it, and every later one, on any device,
loads the same profile. Signed out there's no profile, and nothing syncs.
At sign-in, the events recorded on the device without a profile become
the profile's. The profile owns the events, the cloud folder and roles,
and several Google accounts can be linked to it with a one-time code. So
users can change emails, add accounts or switch providers without losing
their data.

## Features

**App**

- [Navigation](navigation.md): bottom navigation bar (Help for signed-in members, Log for admins who turn it on, Admin for signed-in admins), app bar with the screen's name and the account, and the full-screen Camera tab
  with its mode menu in the app bar (This camera / All devices / Unattended / Stopped), Flip and Clip buttons (Clip's color is its readiness).
- [About](about.md): what Presence is, in a short paragraph with a link
  to its source code, at the end of the account sheet.
- [Theme](theme.md): the Gruvbox dark palette.
- [Camera screen](camera.md): opening cameras, audio capture and states;
  the mode menu (This camera / All devices / Unattended / Stopped: this camera, the
  All grid, the screen off while capturing, or no capturing or syncing); the All grid: this camera top left, then every device in the
  profile with its latest image; Clip there is Capture all, a clip on
  every device, asked through cloud sync.
- [Monitoring](monitoring.md): one tab with the subjects' map, the
  subjects and the events.
- [Events](events.md): the event timeline and the app-wide event bus;
  searching "do a barrel roll" spins the screen.
- [Grouped events](event-groups.md): on by default, a toggle in the
  events' top row; the list grouped by named subject, then general
  subject (human, cat), then tag, and the map each group's latest event;
  off, one list newest first and the latest events on the map.
- [Watched subjects](subject-watch.md): a watch icon on each subject's
  pill cycles unwatched, monitored presence (told when they arrive) and
  monitored absence (told when not seen for a while); timeouts in
  Settings; system notifications and a snackbar.
- [Event files](event-files.md): Download on each event card saves the
  event, its clip and recording as one JSON file (opened, readable
  anywhere); Upload in the events' top row takes such a file in, into the
  signed-in profile.
- [Event flags](event-flags.md): flags on an event's card, worked out from
  its data; a yellow **unidentified** flag on a clip showing a person or
  pet (cat, dog) nobody's named, with **Identify** to name them, and a
  **"Who is this?"** event asking for it once recognition gives up.
- [Recording consent](consent.md): asked once per device, before anything
  shows or records: the right to record, and faces as biometric data under
  the GDPR, in plain terms, with a verification hash.
- [Device deletion](device-deletion.md): delete another device of the
  profile from the device list, keeping its videos (it only leaves the
  list) or not (its events move to a deleted state, `deletedAt`, synced,
  and are hidden on every device); this device can't be, and a device
  that records again reappears; a camera's device is removed from the
  streamer that fetches it too. One event is deleted from the end of its
  details (the clip player).
- [Blink cameras](blink.md): a Linux streamer the Settings pick logs in
  to a Blink account (blinkpy; the login sealed to it, the 2FA PIN from
  the app) and fetches its cameras' clips, each camera a device of its own
  through the streamer's pipeline; a camera can be removed.
- [GoPro cameras](gopro.md): a Linux streamer the Settings pick reaches
  GoPro cameras on its network (the Open GoPro HTTP API; the address and
  password sealed to it) and fetches their new videos, each camera a
  device of its own through the streamer's pipeline.
- [Reolink cameras](reolink.md): a Linux streamer the Settings pick logs
  in to Reolink cameras or an NVR's channels on its network (their HTTP
  API over HTTPS; the login sealed to it) and fetches their motion
  recordings, each camera a device of its own; shares GoPro's `netcam`
  code.
- [USB cameras](usb-cameras.md): cameras plugged into a Linux streamer by
  USB (PTP/MTP: a GoPro HERO5–8, most digital cameras), with no address:
  the streamer detects them (gphoto2), the Settings add one by name (known
  by its USB serial), and it fetches their new videos, each camera a
  device of its own; a udev rule keeps the desktop from mounting them.
- [Device grabs](device-grabs.md): the Profile tab's device list asks a
  device for a fresh clip (a grab button on each row; a Capture all
  request naming the device, `target`), or every device at once (a button
  above the list), and links to each clip in the events view once it's
  here; "No answer" after 90 s.
- [Hiding a device](device-hiding.md): the Profile tab's device list's
  eye button hides or shows a device's events, on this device only,
  remembered across restarts.
- [Devices, users and places](devices-users-places.md): the device ID
  (`automatic_paranoid_gadget`) and user ID on every event, and a sign-in
  taking over the events recorded signed out; places (device groups) are
  defined, not built.
- [Clips](clips.md): before + after clips, always-on recording on web, and
  tagging people and pets by clicking them on the video, or with Auto;
  the details end with the event's map, its device and Delete event.
- [Motion clips](motion-clips.md): automatic clips when the picture moves.
- [Night mode](night-mode.md) (off by default; a Settings switch): the
  camera tells night by its own picture;
  then it's as bright as it goes, motion follows the dark, and a clip
  recording lights the scene (the torch, or the screen facing it).
- [Scheduled clips](scheduled-clips.md): a clip at start, then one every
  3 hours (30 min to a day, in Settings, with a countdown).
- [Profiles](profiles.md): **the owner of a user's data and events.**
  None signed out; an account's first sign-in makes it and later ones, on
  any device, load it (by the provider's subject, `<iss>#<sub>`); IDs like
  `automatic_paranoid_axolotl`, never repeated.
- [Sign-in](sign-in.md): Google sign-in, and Sign in with Apple on iOS
  beside it; the session kept (secure storage, or `localStorage` on web)
  and refreshed; the role-gated UI (roles from rbacr's `GET /api/me` and
  the auth API's `GET /api/auth/profile`, asked at once with the session
  token), the account sheet (the profile ID and its devices, from events
  and the auth API's list) and the OAuth clients.
- [Sessions](sessions.md): Presence's own session tokens. A Google or
  Apple ID token is traded at `POST /api/auth/session` for a KMS-signed
  JWT (1 hour, issuer `https://<site>`, audience `presence`,
  the provider's identity in `idp`/`idp_sub`) and a rotating refresh
  token (60 days, reuse revokes the session); every API's authorizer and
  rbacr trust only it. Sign in with Apple's tokens are revoked at account
  deletion.
- [Account deletion](account-deletion.md): the account sheet's **Delete
  account** (after a confirmation that says what goes and that Premium
  isn't cancelled): the profile's owner deletes the whole profile (its
  cloud folder, identity, feedback, recognition, stream keys and every
  linked account's link), a linked account only leaves it; the deleted
  accounts' sessions end and Apple's tokens are revoked; this device
  forgets the profile and signs out. `POST /api/auth/account/delete`,
  idempotent; without the app, `/delete-account` says how by email.
- [Plans: Free, Premium and Pro](premium.md): three tiers, by devices
  for now: **Free** syncs the profile's first **10** devices, **Premium**
  25, **Pro** 50 (admins are Pro). rbacr says who is on which (its
  `premium`, `pro` or `admin` role; `pro` must be created there): premium
  and pro profiles sync with the cloud (S3, enforced by a `tier=premium`
  tag on their credentials, which Pro shares), and only they may stream;
  free ones' devices sync with each other over live sync only, clips'
  thumbnails in the messages. The auth API gives no credentials to a
  device past the plan's limit (403); its events are hidden, with a
  prompt to upgrade. The account sheet says Free, Premium or Pro.
- [Upgrade to Premium and Pro](upgrade.md): on the web, a free member's
  **Premium monthly** (US$20 a month, the first week free) and **Premium
  yearly** buttons open the plan's Stripe checkout (rbacr's Stripe sync
  grants `premium`); on iOS and Android, App Store and Google Play
  subscriptions (`in_app_purchase`) with the store's prices, Restore
  purchases and Manage subscription, verified by the payments API, and
  never a mention of Stripe; elsewhere no purchase buttons. A premium
  member's **Pro monthly** and **Pro yearly** buttons (web only) show
  once an admin saves Pro's Stripe links; Pro isn't in the stores yet.
- [Membership](membership.md): users without access subscribe at
  nu01.com or redeem a voucher code with rbacr on the Sign up sheet;
  vouchers are managed in rbacr, which the Admin tab (feedback) links to.
- [Feedback and Help](feedback.md): the Help tab ("Feedback & Help"), where
  members write to the administrators and read their replies, one
  conversation each; admins answer on the Admin tab.
- [Maintenance mode](maintenance.md): rbacr's flag on its `presence`
  system, switched by rbacr's roots; while it's on, every signed-in user
  (admins and roots too) sees only a sorry message, and running apps
  follow within a minute.
- [Execution mode](execution-mode.md): DEV (no OIDC client: the anonymous
  user gets every role, a "dev" label shows) or RBAC (sign in for roles),
  asked of the auth API before the app shows anything.
- [Configuration](configuration.md): `PresenceConfig` and how it's
  stored, and the build's rbacr (`RBACR_URL`, `RBACR_SYSTEM`).
- [Subjects](subjects.md): the people and pets tagged on clips, each with
  its latest frame, and a map of their latest events, fading with age.
- [Subject recognition](recognition.md): new clips (and any clip, with the
  player's Auto) searched in two segments (TensorFlow Lite models,
  TensorFlow.js on web): subjects, the people and pets tagged before
  (tagged when sure, "Is this Rex?" when unsure), and object tags (human,
  cat, bicycle, bottle…) for search.
- [Cloud recognition](cloud-recognition.md): premium profiles' subjects
  also recognized by DINOv2-L in two Lambda APIs (training and
  inference): labels timed (`labeledAt`), a training check at start and
  every 24 h (5 new labels, or 7 days), and each subject's confidence the
  higher of the device's and the cloud's; and their cats' and dogs'
  breeds and coats ("Persian cat", "black cat", "sable ferret") named by
  SigLIP2 in a third,
  beside the subjects' request, added to the clip's object tags.
- [Device location and battery](device-location.md): the Settings location map, the battery over the camera, setting
  the location by moving it, pinning it, and the location on every event.
- [Languages](i18n.md): English, Spanish and Portuguese, picked in
  Settings (Language) or the device's; ARB bundles per area, merged by
  `scripts/l10n-merge.py`; stored data stays English, event titles shown
  translated.
- [Settings screen](settings.md): the motion, camera, clip, schedule,
  subject, recognition and history settings.
- [Add a device](add-device.md): a QR code, the link and a Share button,
  shown at the end of Settings, that open Presence on another device as a new device of the
  same user, after a sign-in checked against the link.
- [Storage](storage.md): IndexedDB stores and how clips are saved.
- [Event retention](event-retention.md): events older than the History
  setting (two weeks; 1 day to 3 months) deleted from the device, with
  their clips, at load and every 3 hours.
- [Local cloud](local-cloud.md): on the local stack, cloud and live sync
  run against Floci (its bucket, its MQTT broker), the local auth API
  standing in for Cognito Identity with made-up identities and
  credentials; nothing reaches AWS.
- [Cloud sync](cloud-sync.md): signed-in users' clips and events upload to
  S3, and each device's settings per profile (restored at sign-in), with
  credentials for their profile (the auth API, then a Cognito identity
  pool).
- [Media encryption](encryption.md): every image and recording sealed
  with its device's key (AES-256-GCM), made with the device ID, before
  it's stored or sent; the profile's devices share their keys through
  their settings in the cloud (and live sync); what was stored
  unencrypted is deleted, on the device and in the cloud. Event metadata
  isn't encrypted.
- [Live sync](live-sync.md): new and changed events reach the profile's
  other devices within a second over MQTT (AWS IoT Core, WebSockets signed
  with the profile's credentials), metadata only; S3 keeps everything, and
  clips and thumbnails still come from it.
- [Device presence](device-presence.md): devices ping each other over
  live sync; a green (active within 5 sync timeouts), yellow (within
  10) or red dot by each device in the All grid and the
  account sheet's devices list.
- [Event copies](event-copies.md): each event card and the event's
  details count the copies of the event (this device, the cloud, other
  devices) with the holders in a tooltip; devices ack copies over live
  sync (`copied` on `acks`).
- [Recording and data formats](data-formats.md): the video codecs and
  containers per platform, the JSON records, and the S3 layout (JSON and
  media in separate trees, partitioned by day) for querying with Athena.
- [Log](log.md): the admins' Log tab, shown by default only in DEV and
  otherwise turned on in Settings: a health panel (a
  card per check, API, AWS, OIDC, Live, checked every 15 s in DEV and 60 s in RBAC, a card with the
  devices in the events, and a scrolling timeline of the runs with their
  times), then the app's latest 500 log messages and errors, such as why
  the AWS sync failed.
- [App icon](app-icon.md): the icon masters and generated icons, and the
  app's name, Presence, wherever it's shown.

**Platforms**

- [Platforms](platforms.md): camera layers and feature parity.
- [Android](android.md): the native Camera2 recording layer, keep-alive
  (watchdog, crash and boot restart) and log files on the phone
  (`devbox run android-pull`).
- [iOS](ios.md): the native AVFoundation recording layer.
- [Raspberry Pi camera](raspberry-pi.md): the `.deb` that runs Presence
  full screen from boot (cage on tty1, the web app in Chromium, since the
  native Linux app has no camera layer or Google sign-in yet).
- [Streamer](streamer.md): `presence-streamer`, a CLI (Go) for Raspberry
  Pis, 32- and 64-bit, with no screen. The app's **Get command** gives
  one command with the profile, a new device ID and its stream key, so
  the Pi needs no Google sign-in (a profile ID and a Google device
  sign-in still work); only premium profiles (a free one ends it). It
  records continuously (hardware H.264), uploads sealed chunks to the
  profile's `ingest/` with rclone, and keeps those with a person or an
  animal (YOLOv4-tiny) as motion-clip events, deleting the rest. A `.deb`
  with a service on at every boot, in every release, installed with
  `curl -fsSL https://sh.presence.nu01.com/streamer | sh -s -- --profile …
  --device-id … --key …` (the account sheet makes it to copy). Chunks without motion (5 % or
  less, the app's score) are deleted on the Pi before any upload; a Pi
  under 2 GB of memory has the cloud search its chunks (presence_ingest, a
  Python Lambda the bucket notifies). It's on live sync, as an
  always-connected device.
- [Streamer leadership](streamer-leader.md): every streamer of a profile
  streams its own camera; one of them, the leader (the auth API grants
  it, to the one with the most memory, by a lease every 5 minutes), also
  collects the videos of the cameras that can't stream by themselves
  (Blink, GoPro, Reolink and USB cameras). A leader offline for more than
  an hour, or deleted, is replaced by another, which collects in its
  stead. The profile view labels the leader.

**Backend**

- [Auth API](auth-api.md): slim; `GET /api/auth/anonymous` (the
  execution mode and which settings are set, no token) and the
  [profile](profiles.md) routes: `GET /api/auth/profile` (the signed-in
  user's profile, made at the first sign-in, and the membership a linked
  account shares), credentials and linking, and the
  [session](sessions.md) routes (SAM, Java 25; a JWT authorizer for
  Presence's session tokens). Roles (`presence_user`, `presence_premium`,
  `presence_admin`, `presence_root`), maintenance mode and vouchers are
  rbacr's, which the app asks directly.
- [Payments API](payments-api.md): `presence_api_payments` (Lambda,
  DynamoDB, its own HTTP API under `/api/payments/*`): the plans' Stripe
  Payment Links, the deploy's until an admin saves others in
  the Admin tab's Payments (`PUT`, rbacr admins only); and store
  purchases: App Store signed transactions (Apple's certificate chain)
  and Google Play tokens (the Android Publisher API) verified, bound to
  the buyer's email and granted as `premium` in rbacr, plus App Store
  Server Notifications.
- [Origin check](origin-check.md): the APIs (auth, payments, health)
  answer only through the site's CloudFront, which adds a secret header
  (`x-presence-origin-verify`); direct calls to their `execute-api` hosts
  get 403. Enforced from the deploy after the site starts sending it
  (live in prod). App attestation is on the [roadmap](../ROADMAP.md).
- [Local CDN](local-cdn.md): Floci as the local CloudFront in front of the
  index, the app and the API.
- [Site index](site-index.md): the `presence_index` root page, which
  redirects to `/app/`.
- [Privacy policy and terms of service](legal.md): static pages of
  `presence_index` at `/privacy` and `/tos`, and how to delete an account
  at `/delete-account`.

**Project**

- [Development environment](dev-environment.md): devbox, the dev container,
  and the Android and iOS toolchains.
- [Cost report](cost-report.md): `scripts/cost-report.py`'s HTML page
  of profiles, devices, profiles per device and AWS costs per device and
  in all.
- [Test data](test-data.md): real photos and clips (Suerte the cat, other
  cats) in `presence_app/test/data/`, cleaned for a public repo and
  labelled in `labels.csv`, with `import.sh` to add more.
- [Install script](install-script.md): `curl … | sh` downloads, verifies
  and runs the latest release's native Linux bundle (x64 or arm64), or
  opens the web app when there isn't one or it can't run.
- [Install URL](install-url.md): https://sh.presence.nu01.com serves the
  install script (`presence_sh/`: certificate, bucket, CloudFront, DNS),
  deployed on `*GA` tags.
- [Release builds](release.md): the GitHub Actions workflow that builds the
  binaries and publishes a release for `*QA` / `*GA` tags and manual runs.
- [Store readiness](store-readiness.md): what the App Store and Google
  Play require that Presence meets, and what it doesn't yet (the
  stores' subscription setup, Sign in with Apple, release signing).
- [App Store listing](app-store-listing.md): the App Store product page
  kept in `store/app-store/`, and the script that pushes it.
- [Production deploy](deploy.md): `*GA` tags deploy to
  https://presence.nu01.com (CloudFront, S3, API Gateway), the only
  stage.
- [Health check](health-check.md): `GET /health`, its own module and
  stack (`presence_health`, `presence-health`), checks the auth API's
  settings, tables, the user-data bucket, identity pool, Google's keys and
  rbacr; the central nu01-monitor (nu01 repo) polls it every 5 minutes
  and emails julio+health@nu01.com when it fails.

## Workflow

- Every new feature or bug fix starts on a new branch from `main`, with its
  own pull request. Nothing is pushed directly to `main`. PRs are always
  merged once ready, without asking; conflicts are resolved on the branch
  first. See [CLAUDE.md](../CLAUDE.md).
- Every request updates the affected feature specs and the
  [request log](requests.md) in the same PR.
- Each feature file ends with its own **Known limitations**, where it has
  any.
