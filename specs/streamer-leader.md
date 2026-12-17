# Streamer leadership

A profile can have several [streamers](streamer.md) (Raspberry Pis running
`presence-streamer`). **Every one of them streams**: it records its own
camera and uploads, whether it leads or not. **One of them leads**, the
one with the most memory, and the leader is the one that **collects** the
videos of the cameras that can't stream by themselves: the profile's
[Blink](blink.md), [GoPro](gopro.md), [Reolink](reolink.md) and
[USB](usb-cameras.md) cameras. When the leader dies (offline for more than
an hour) or is deleted, another streamer takes its place and collects in
its stead.

## Who leads

The auth API decides, and keeps the leader on the profile's item in the
profiles table (`streamLeader`, the device ID, `streamLeaderSeenAt`,
when it was last heard from, epoch ms, and `streamLeaderMemory`, its
memory in bytes, 0 unknown):

- **A streamer is granted the leadership** when it asks (its stream
  credentials, or a lease, below) and the profile has **no leader**, it
  **leads already**, the leader has been **silent for more than an hour**
  (`ProfileHandler.LEADER_SILENCE`), or the leader has **less memory**
  than it. Asking while it leads renews it (seen now, its memory as it
  says now). Asking while another leads changes nothing: the leader isn't
  renewed by it. The grant is one conditional write
  (`Profiles.Store.claimLeader`), so two streamers taking over a silent or
  smaller leader at once can't both win.
- **The most memory leads.** Each streamer says its total memory
  (`MemTotal` in `/proc/meminfo`, in bytes) in the header
  **`X-Presence-Memory`** of its stream credentials and leases
  (`Http.memory`; missing, not a number, or over 1 PiB counts as
  unknown). A streamer with more memory than the leader takes its place
  as soon as it asks; the old leader hears it at its next lease (within 5
  minutes), stops collecting, and goes on streaming its own camera.
  **Equal memory keeps the leader**, so two alike never take turns. A
  streamer of unknown memory (older versions, or `/proc/meminfo`
  unreadable) takes no leader's place by its memory, and a leader of
  unknown memory gives way to any streamer that says its own.
- **Only a device of the profile within the plan's device limit** can lead
  ([Plans](premium.md#devices)): a streamer past it gets the same 403 as
  its credentials, so one that gets no credentials can't hold the place.
- **Deleting the leader** in the app (`POST
  /api/auth/profile/devices/remove`) drops its leadership with its stream
  key: the next streamer to ask leads at once. Deleting the profile drops
  it with the profile.
- **Phones and other apps never lead**: `POST /api/auth/credentials` reads
  the leader but never claims it. A streamer signed in with Google gets
  its credentials there too, so it claims the lead with its lease only.

## The routes

- **`POST /api/auth/stream/credentials`** (the stream key): **every
  streamer whose key checks out gets the profile's credentials** (200),
  leader or not. What's checked first is the same for all of them (a
  wrong key 401, a free profile or a device past the plan's limit 403:
  [Streamer](streamer.md#the-stream-key)), and the streamer, with each
  camera its body names, joins the profile's devices. Asking claims the
  leadership as a lease does, once, and the answer says how that went in
  two fields that come from that one claim, so they can't disagree:
  `"streamLeader": {"device", "seenAt"}`, who leads after it, and right
  after it (before `userId`) **`"leader": true|false`**, whether that's
  this streamer. With no leader after the claim (the leader that kept
  this streamer out was deleted before the answer), `streamLeader` is left
  out and `leader` is false; the streamer's next lease claims the place.
- **`POST /api/auth/stream/lease`** (the stream key, no authorizer; the
  body `<profile ID> <device ID>`, as the credentials'; cameras after
  them are ignored): asks for or renews the leadership. What's checked
  first is the same as the credentials' (a wrong key **401**, a free
  profile or a device past the plan's limit **403**); past that, always
  200: `{"leader": true|false, "streamLeader": {"device", "seenAt"},
  "silenceMs": 3600000}`. Throttled to 2 requests/s (burst 10).
- **`POST /api/auth/profile/stream-lease`** (a session token; the body the
  device ID): the same for a streamer signed in with Google. The caller
  must be premium, or pro (403 otherwise, as for a device that isn't one
  of the profile's within the plan's limit).
- **`streamLeader`** is also in `POST /api/auth/credentials`' answer (the
  phones', and a Google-signed-in streamer's) and in `devices/remove`'s,
  next to `devices`, so the app knows the leader. It's left out when the
  profile has none. Those answers have no `leader` field: only the stream
  credentials and the leases say whether the caller leads.

## On the streamer

- **Every streamer streams.** After setup checks its key (or Google
  sign-in), `streamProfile` gets the profile's credentials and runs
  `streamCamera` with them, without asking for the lease first. The
  recorder, its own upload pipeline, its settings upload, [live
  sync](streamer.md#live-sync) and, when `auto` found no camera, the look
  for one all start, and none of them stops or starts again when the lead
  changes hands.
- **It asks for the lease all along** (`collect`, `main_collect.go`: one
  goroutine, with `Session.Lease`): at once, then **every 5 minutes**
  (`leaseEvery`). The lease, not the credentials answer, is what it goes
  by:
  - **It leads, and isn't collecting:** it says "leading the profile's
    streamers: collecting from its Blink, GoPro, Reolink and USB cameras"
    and starts a **term** of collecting (below).
  - **Another leads, and it's collecting:** it says "brave_little_lamp
    leads the profile's streamers now and collects from its Blink, GoPro,
    Reolink and USB cameras: stopped collecting here; this one keeps
    streaming its own camera", and stops the term.
  - **Another leads, and it isn't collecting:** it says so once for each
    leader, not at every ask ("brave_little_lamp leads the profile's
    streamers and collects from its Blink, GoPro, Reolink and USB cameras;
    this one streams its own camera").
  - **The ask failed** (the network): "asking for the lead: …; trying
    again in 5s", after 5 s, doubling to 5 minutes. A term under way goes
    on, until the lease couldn't be renewed for **55 minutes** (the
    answer's `silenceMs` less one ask): another streamer may be granted
    the lead at the hour, and two must not collect at once, so it stops
    the term ("the lead couldn't be renewed for …, and another streamer
    may lead by now: stopped collecting from the profile's Blink, GoPro,
    Reolink and USB cameras; this one keeps streaming its own camera"). A
    later lease that says it leads starts a new term.
  - **The ask was refused for good** (the key, a free profile, a device
    past the plan's limit, another profile, a revoked sign-in:
    `session.Fatal`): the whole streamer stops, with the exit code that
    refusal has ([Streamer](streamer.md#starting-it)).

  Losing the lead, or a lease that lapses, never stops the recording.
- **A term of collecting** (`startTerm`) starts every kind of camera its
  flags leave on (`collectors`: Blink, GoPro, Reolink, USB), each with
  managers and per-camera pipelines made anew, on a context and a
  `WaitGroup` of the term's own. Stopping it cancels that context and
  waits for everything it started; a search under way isn't cut short,
  since the detector is the streamer's own pipeline's too. The next term
  starts only after that, so two pipelines never run on one camera's
  spool, nor two managers on one state file. A clip that arrives after
  its term ended isn't taken (`cameraPipelines.clip`): it stays where it
  was fetched (`<kind>-incoming`) and the next term hands it over. A
  fatal error in a term (a refused key, a free profile) stops the whole
  streamer, as one of its own does.
- **The cameras' device IDs** go with its credentials requests only while
  a term runs (`Session.SetCameras`, set when the term starts and cleared
  when it has stopped), so a streamer that doesn't lead registers none.
- **Without a camera** (`--source none`, or `auto` that found none) and
  not leading, the streamer stays up and idle: it keeps its credentials,
  live sync and the ask for the lease, so it starts collecting when the
  place is its own, and `auto` keeps looking for a camera. It records
  nothing, so the three lines above that end with what it does with its
  own camera don't say it streams (`collect`'s `camera`, false). While
  another leads: "brave_little_lamp leads the profile's streamers and
  collects from its Blink, GoPro, Reolink and USB cameras; this one has
  no camera of its own and stays idle until it leads". When it loses the
  lead, or its lease lapses, the line ends with "this one has no camera
  of its own and stays idle until it leads again" in place of "this one
  keeps streaming its own camera".
- **Setup** says, at the end, "Ready: device … streams to profile ….",
  and, when another streamer leads, "Another streamer, …, leads the
  profile's streamers: that one collects the profile's Blink, GoPro,
  Reolink and USB cameras." With a stream key, who leads is what the
  credentials say (`otherLeader`: their `leader` and `streamLeader`,
  after the claim that request made). The service then starts and
  streams.
- **Restarts** (an upgrade, a reboot) keep the leadership: the leader asks
  again within the hour and is still the leader.
- Signed in with Google, the streamer leases the same way (`POST
  /api/auth/profile/stream-lease`). Its credentials are the phones', with
  no `leader` field, and their `streamLeader` is only the leader on
  record, whose place this streamer may take at its first lease (that
  one silent for an hour, or with less memory). So **setup asks the
  lease** to know who leads, which claims the lead as a stream key's
  credentials do, and names another streamer only when the lease says
  one leads. When the lease says this one leads, names no leader, or
  can't be asked, setup ends with the plain "Ready: device … streams to
  profile …." line.
- **Against an older auth API**, which let only the leader stream and
  answered another's stream-key credentials with **409** (`"reason":
  "notLeader"`, no token; `presence.NotLeaderError`, `session.Standby`),
  and only there, **a streamer with a stream key** does as every streamer
  did before: refused its credentials, it records nothing and waits
  (`waitToLead`, a lease every 5 minutes, "waiting: brave_little_lamp
  leads this profile's streamers, and this site's auth API lets only the
  leader stream; this one streams once it leads…"), then asks for its
  credentials again. It's the refused credentials that make it wait, not
  the lease:
  - **A leader that loses the lead there** stops collecting at its next
    lease, as anywhere, and **keeps recording and uploading** with the
    credentials it has, until its next renewal of them is refused (they
    last an hour and are renewed 5 minutes before, so up to 55 minutes).
    That 409 stops the recording ("…, and this site's auth API lets only
    the leader stream: recording stopped; waiting for the lead") and it
    waits the same way.
  - **A streamer signed in with Google** gets the phones' credentials
    (`POST /api/auth/credentials`), which were never refused for the
    lead: on an older auth API it streams whether it leads or not, and
    never waits.

  When the lease says it leads and the credentials still say another
  does, it pauses before asking again (`standbyPause`, 5 s, doubling to 5
  minutes: "waiting: …, though the lease said this one does; asking again
  in 5s"), so it never asks in a tight loop. Setup there ends with
  "Ready: device … of profile … waits: another streamer, …, leads this
  profile, and this site's auth API lets only the leading streamer
  stream. It streams once it leads (when that one is gone for an hour, or
  deleted in the app)." The auth API in this repository never answers
  that 409.

## In the app

The profile view's device list (the account sheet, [Sign-in](sign-in.md))
labels the leader **"leader"** (`profile-device-leader-<id>`, in the
accent color) under its ID, beside "this device" and "hidden", with a
tooltip (`authLeaderTooltip`): "The profile's leading streamer: the one
that collects the videos of cameras that can't stream by themselves
(Blink, GoPro, Reolink and USB cameras). Every streamer streams its own
camera. Another takes its place when it's been offline for an hour." The
leader comes from the credentials answer (`DeviceSlots.leader`). English,
Spanish and Portuguese.

Each camera section in Settings ([Blink](blink.md), [GoPro](gopro.md),
[Reolink](reolink.md), [USB](usb-cameras.md)) has a streamer dropdown
whose default, **Leader**, follows whichever streamer leads; its help
says "Leader follows whichever streamer leads. Only the leading streamer
fetches, so one picked here fetches while it leads." The streamer list
(`BlinkSettings.streamersAmong`, the four sections') puts the leader
first, and counts it a streamer whatever the event log says: one with no
camera of its own has no events to say it runs Linux.

## Tests

- Auth API (`ProfileTest`):
  - `everyStreamerGetsCredentialsAndOnlyOneLeads`: the first streamer to
    ask leads (`"leader":true`); the second gets 200 with the whole
    answer (a token, `"leader":false`, `streamLeader` naming the first),
    live sync allowed, and is a device of the profile, the first still
    leading; the lease says the same to each; the phones' credentials
    name the leader, have no `leader` field and never take the lead; a
    lease needs the device's own key (401).
  - `aStreamerThatDoesntLeadGetsCredentialsAndThePhonesAnswerHasNoLeaderField`:
    ten minutes later, a streamer that doesn't lead gets a token and the
    leader with its own `seenAt` (not renewed, not replaced), and the
    camera in its body joins the devices; the phones' answer ends with
    `streamLeader`, and names no leader at all once the leader is deleted.
  - `aLeaderSilentForAnHourIsReplaced`: silent for exactly an hour it
    still leads (the other's credentials say `"leader":false`); one
    second more and the other's lease and credentials say it leads, and
    the old one, back, gets a token and `"leader":false`.
    `aSilentLeadersPlaceIsTakenByTheCredentialsRequestToo`: the
    credentials request alone takes a silent leader's place.
  - `theStreamerWithMoreMemoryLeads`: a streamer saying its memory takes
    over from one that says none, one with more memory takes over (the
    smaller one's lease and credentials say `"leader":false`, with a
    token), one with as much, none or junk (`X-Presence-Memory` empty,
    not a number, past 1 PiB) doesn't, a Google-signed-in streamer with
    more takes over too.
  - `aDeletedLeaderLeavesItsPlace`: deleting a streamer that doesn't lead
    leaves the leader; deleting the leader frees the place at once, and
    its key gets 401.
    `aDeletedLeadersPlaceIsTakenByTheCredentialsRequestToo`: the next
    credentials request takes it.
  - `aStreamerSignedInWithGoogleLeasesWithItsSession`: with its session
    (not before it's a device of the profile, not when free); a keyed
    streamer then gets a token and `"leader":false`.
- Streamer (`go test ./...` and `go test -race ./...` in
  `presence_streamer/`):
  - the API and the session: `TestMemorySentWithTheLease`
    (`X-Presence-Memory` sent when the memory is known, and not
    otherwise); `TestStreamCredentialsSayWhoLeads` (`leader` and
    `streamLeader` read, none, an older answer without `leader`, and the
    older 409 read as `NotLeaderError` with the leader);
    `TestCamerasSentOnlyWhileSet` (the cameras sent only while set, also
    set and cleared while it renews); `TestAnotherLeaderIsStandbyNotTheEnd`
    (only the older 409 is standby); `TestLeaseSignedInWithGoogle`.
  - streaming: `TestStreamsWithoutLeading` (led by another or by itself,
    one credentials request, the camera run once, the lease not asked
    first); `TestReadyText` (setup's three endings, from the credentials
    a stream key gets).
  - collecting, with a fake lease and fake terms (`main_collect_test.go`):
    `TestCollectsOnlyWhileItLeads` (no term and no stop while another
    leads, who leads said once; one term however often the lease is
    renewed; stopped when another takes the lead, the streamer not; a
    second term after the first ended; with a term's stop held up and
    the lead given back meanwhile, no term starts until that stop has
    ended; the term stopped and waited for when the streamer stops);
    `TestStopsCollectingWhenTheLeaseLapses` (on a clock the test moves,
    `now`: asks failing for a millisecond less than the hour less one
    ask leave the term running, a millisecond more stops it, the
    streamer not; collecting again once the lease is back; and the next
    term waits for a held stop here too);
    `TestAsksForTheLeadAtOnce` (with the real 5 minutes between asks, a
    leader's term starts right away);
    `TestAStreamerWithoutACameraIsntSaidToStream` (while another leads,
    when the lead is lost and when the lease lapses, the lines say it
    has no camera and stays idle, never "its own camera");
    `TestKeepsCollectingThroughFailedAsks`;
    `TestAFatalLeaseStopsTheStreamer` (a refused key, a free profile and
    a device past the limit, collecting or not; an older API's "another
    leads" doesn't); `TestATermStopsAllItStarted` (`startTerm`: a context
    and a `WaitGroup` of its own, the cameras set and cleared, each term's
    collectors made anew); `TestTheNextTermSendsWhatTheLastLeft` (with
    real camera pipelines on an in-memory bucket: a clip left in a
    camera's spool when a term ended goes up in the next, once).
  - `TestAClipAfterTheTermEndedStays` (`main_cameras_test.go`): a clip
    that comes after the term ended stays where it was fetched, and
    starts no pipeline.
  - `TestTrimLeavesTheCamerasSpoolsOut` (`internal/stream`): a camera's
    clip bigger than the cap, in its folder in the streamer's spool,
    deletes none of the streamer's own chunks; its own files past the
    cap still do, and never the camera's clip.
  - the older auth API: `TestWaitsToLeadWithAnOlderAuthAPI` (`waitToLead`
    asks until the leader's gone, saying who leads and why it waits once,
    and stops with its context); `TestWaitsThenStreamsWithAnOlderAuthAPI`
    (refused, it waits, then streams; a renewal refused while it streams,
    another leading by then, it asks the lease again until that leader's
    gone and the credentials once more, says why it waits a second time,
    then streams again); `TestTheFallbackNeverSpins`.
- App (`stream_leader_test.dart`): the leader read from the answer (and
  none from a missing or malformed one); the device list labels it, with
  a tooltip that starts "The profile's leading streamer"; Blink's
  streamers, the leader first, with no events of its own too (nor among
  the devices listed), and not twice when its events say Linux.
- **Not yet:** two real streamers on one profile and a real change of
  lead. Setup signed in with Google, and the lease it asks, has no test
  (it needs a Google sign-in). A term with the real Blink, GoPro, Reolink
  and USB managers (`collectors`) is compiled and not run:
  `main_e2e_test.go`, skipped by default, needs rclone and wasn't run for
  this. `ProfileTest` uses the in-memory store: DynamoDB's conditional
  write has no test of its own.

## Known limitations

- **A dead leader's cameras go uncollected for up to 65 minutes**: an
  hour of silence, then the other streamers' next ask (every 5 minutes).
  Deleting the dead leader in the app frees its place within 5 minutes.
  Every streamer's own camera is recorded all along.
- **The app's label can be an hour old**: the leader comes with the
  credentials, which the app renews hourly (and when a device is deleted).
- **No way to pick the leader** in the app; the streamer with the most
  memory leads, and among equals the first to ask. Deleting the leader
  makes way for the others.
- **A streamer with every collector off** (`--blink off`, `--gopro off`,
  `--reolink off`, `--usbcam off`) still asks for the lead and can hold
  it, collecting nothing.
- **A bigger streamer's takeover overlaps for up to 5 minutes**: the old
  leader collects until its next lease says another leads.
- **Memory only**: not the CPU, the free memory or the network; and two
  Pis of the same model can report slightly different `MemTotal` (the
  GPU's share, the kernel), so the one with a little more leads.
- **What a streamer collects with stays on it**: Blink's login, the
  cameras added to it (GoPro, Reolink, USB) and what it has fetched from
  each. When another streamer takes the lead, connect Blink and add the
  cameras again there.
- **A camera only one streamer can reach** is collected only while that
  streamer leads: a USB camera plugged into another streamer isn't
  fetched (and, unattended, its card isn't emptied), nor is a GoPro
  reached by USB or on its own Wi-Fi from another Pi, nor a camera on a
  network the leader isn't on.
- **A former leader keeps what it hadn't uploaded**: clips it fetched but
  hadn't sent stay in their cameras' folders (`spool/<kind>/<device>/`)
  until it leads again, and go up then. They don't count toward its own
  camera's `--spool-max-mb` meanwhile: each camera's folder has a cap of
  its own ([Streamer](streamer.md#each-chunk)), so they take none of the
  room its own unsent chunks have. They do take disk: up to
  `--spool-max-mb` for each camera, beside the streamer's own.
- **A former leader's statuses go stale**: its `blink-status.json` (and
  GoPro's, Reolink's, USB's) stay as they were when it stopped collecting,
  and a request the app sends it (a streamer picked by hand) isn't read
  until it leads again.
- **Stopping a term waits for what's under way** (a search isn't cut
  short), and the lease isn't asked meanwhile.
- **An older streamer still waits**: a `presence-streamer` built before
  this rule (2026-12-10) asks for the lease first, and records nothing
  while another streamer leads. It streams all along once it's upgraded.
- **A streamer with a stream key on an older auth API waits too** (the
  fallback above): it streams only while it leads, except that one that
  loses the lead keeps streaming until its next credentials renewal is
  refused (up to 55 minutes). One signed in with Google streams all along
  there, leading or not.
