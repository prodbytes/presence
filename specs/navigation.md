# Navigation

The app is a Flutter app ([presence_app/](../presence_app)). The same UI
runs on Android and web. Its layout follows the common phone pattern (Strava
was the reference): a **bottom navigation bar** flips between full screens,
and a compact **app bar** on top names the open screen and holds the
account.

- **Bottom navigation bar** (`HomeNavigationBar`,
  `lib/home/home_navigation_bar.dart`, a Material `NavigationBar`): one
  destination per tab, each an **icon over its label**, in order
  **Cams** (the camera tab; "Cáms", "Câms"; short, to fit the bar),
  **Events** (the monitoring tab: map, subjects and events)
  and **Setup** (the settings); for admins
  (`presence_admin`, so everyone in DEV, where the anonymous user is a
  root) a **Log** tab, when Settings' **Show the Log tab** switch is
  on: on by default in DEV, off otherwise (see [Log](log.md)); for
  signed-in admins (not DEV: there are no accounts) an **Admin** tab
  (see [Membership](membership.md#the-admin-tab)); and, signed in (not
  DEV), **Profile** last, as phone apps put "You".
  - **Profile** (`HomeTab.profile`): its icon is **your Google avatar**
    (24 dp; your initial without a photo), ringed in the accent color
    while open, with the tooltip "Signed in as <name> · <email>". It opens
    like the other tabs: a page of the tabs (the same slide, no back
    button, the app bar naming it "Profile", remembered across a browser
    refresh), showing the [account sheet's](sign-in.md) content up to
    560 dp wide (key `account-page`). It used to be an app-bar button
    opening a bottom sheet.
  - **The open tab is marked by color only**: its icon filled and its
    label bold, both in the accent color (Gruvbox yellow); the others
    outlined, in the secondary text color. No pill behind the icon.
  - Flat and compact: 64 dp tall, the page's background, with a hairline
    (`outlineVariant`) above it; every label always shown (a label too
    long for its slot is cut short with an ellipsis). Its look is the
    theme's `navigationBarTheme` ([Theme](theme.md)).
  - Each destination's tooltip and screen-reader label is the tab's name
    (Profile's says who's signed in), with at least a 48 dp touch target:
    an admin's six tabs fit a 320 dp phone (labels are kept short for
    that: "Cams", not "Camera"; "Events", not "Monitoring"; "Setup", not
    "Settings"; and Help is a button, not a tab).
  - **Signed out**, or signed in without access, there's no navigation
    bar: the camera shows alone (see [Sign-in](sign-in.md)).
  - The Log, Admin and Profile tabs come and go as sign-in, the
    roles or the switch change
    (the tab controller is rebuilt, staying on the open tab, or on the
    nearest tab before it if that one goes: Settings for the Log). A tab's
    controller index is its place among the shown tabs (`indexOf`), not
    its `HomeTab.index`: with the Log hidden, the Admin tab is the fourth
    (after Setup).
    (The Device tab is gone: its map is a section of Settings, and the
    battery shows over the camera.)
- **App bar** (`HomeAppBar`, `lib/home/home_app_bar.dart`):
  - **On the left, the open screen's name** (`HomeTab.title`), bold
    (22 sp, weight 700), left-aligned ("Events", "Setup",
    "Log", "Admin", "Profile"): the tab's label. **No name
    over the camera:** with access, the **mode menu** is there instead
    (below). In DEV the "dev" label follows it (see
    [Execution mode](execution-mode.md)).
  - **On the right, on Setup and Profile:** a **?** button that opens
    [Feedback and Help](feedback.md) as its own page (members, not DEV).
  - **On the right, only without access:** signed out, **Sign in**;
    signed in without a role, sign-up and the **account button** (your
    avatar), which opens the [account sheet](sign-in.md) as a bottom
    sheet. With access, the account is the navigation bar's Profile tab.
  - Flat, the page's color; transparent over the camera, with a dark
    gradient scrim keeping its buttons readable.
  - There's **no About button**: what Presence is, with a link to its
    code, is a paragraph at the end of the account page (see
    [About](about.md)).
- **Flipping:** only a **tap** on the navigation bar moves between screens
  (`TabBarView` with swiping off, driven by the bar's `TabController`), as
  in most phone apps: a sideways drag stays on the page, so it moves a map
  or a list instead. The Camera screen is kept alive while other tabs are
  shown, so its live video isn't torn down.
- **Every view change looks the same:** a sideways slide, 300 ms, eased
  (`Curves.ease`, the tabs' own). The role-gated tabs (Log, Admin) are
  tabs like the others: they only need the role to show, and flip in the
  same way, and so does Help. A screen pushed over the tabs (a [subject's](subjects.md))
  slides in from the right as the tabs slide out to the left, and back on
  return (`TabSlidePageTransitionsBuilder` in `lib/theme.dart`, the
  theme's page transition on every platform), instead of the platform's
  own zoom or fade. Sheets (the account sheet) and dialogs (the clip
  player) aren't view changes: they still rise over the screen.
  Test: `theme_test.dart`.
- **A browser refresh stays on the open tab** (Camera, Monitoring,
  Settings, Help, Log or Admin; Help, the Log and Admin only if the user
  still has them), remembered by name: each switch is remembered in the browser tab's
  `sessionStorage` (`presence.tab`, `lib/tab_memory.dart`), and the app
  opens on it again once the tabs can show (access is known only after the
  roles load; signed out, it stays on the camera and keeps the memory for
  later). A new browser tab, or blocked storage, opens on the start tab
  (below). The Android and iOS apps don't refresh, so they always open on
  their start tab, the Camera.
- **The start tab depends on where the app runs**
  (`HomeTab.startFor`, `lib/home_tabs.dart`): what opens with access and
  no tab remembered.
  - **In a desktop browser: Events** (the monitoring tab), as a computer
    is mostly used to watch.
  - **On a mobile device: the Camera**, as a phone is mostly a camera:
    the Android and iOS apps, and the web app in a phone's or tablet's
    browser (Flutter's target platform is Android or iOS there).
  - Signed out, or without access, there are no tabs, so the camera
    shows; Events opens once access is known (after the roles load),
    like a remembered tab. A tab remembered from before a refresh wins,
    the Camera too.
  - The camera page is still built first and kept alive behind Events,
    so capture starts as before.
  - Test: `widget_test.dart` ("the start tab…", "with nothing
    remembered, it opens on the start tab").
  Which tabs show, the open one and the remembered one are kept by
  `HomeTabs` ([lib/home_tabs.dart](../presence_app/lib/home_tabs.dart));
  the home screen (`HomeScreen`) is in
  [lib/home/home_screen.dart](../presence_app/lib/home/home_screen.dart),
  with its app bar (`HomeAppBar`, `lib/home/home_app_bar.dart`), its
  navigation bar (`HomeNavigationBar`,
  `lib/home/home_navigation_bar.dart`), the
  Camera tab's buttons (`CameraButtons`, `lib/home/camera_buttons.dart`)
  and the "dev" label (`DevModeLabel`, `lib/home/dev_mode_label.dart`) as
  widgets of their own in `lib/home/`; `lib/main.dart` keeps `main()` and
  the app's wiring (`PresenceApp`).
- **Camera** (the start tab on mobile devices): **one camera at a time** fills the
  **screen above the navigation bar**, edge to edge and under the app bar,
  which is transparent over the camera, with a dark gradient scrim to keep
  its buttons readable (signed out, with no navigation bar, the whole
  screen). There are **no overlays** on the video: no camera name, and no
  list of other cameras (except in the **All** grid, below).
  - It opens **the camera last picked with Flip**, so an unattended
    phone that restarts (a crash, the watchdog, a reinstall) comes back
    to the same view. Flip keeps the choice in this device's settings
    (`camera.chosen` in [Configuration](configuration.md): the camera's
    ID from the platform, on Android the camera ID and on web the
    browser's device ID, with its label and facing). At launch the camera
    is found by its ID, else by its label and facing (an ID that
    changed), else by its facing where known (another front camera for a
    lost front one). The cameras wait for the saved settings to load (at
    most 5 s; if they come later, or from the cloud, the rig switches to
    the remembered camera then).
  - With no camera remembered, or none of these matching, it opens the
    **default camera**: the first back camera, or else the first camera
    (on web, the one the browser picks by default).
  - The **Clip** trigger is an extended floating action button (bottom
    right), shown on the Camera tab with access (`ClipButton`,
    `lib/home/clip_button.dart`). It's also the **readiness indicator**:
    its label's color says whether a clip can be taken (below), and it's
    **disabled**, not hidden, when none can, so the reason is in its
    tooltip. With the **All** grid showing, it's **Capture all**: this camera takes
    a clip, and every press asks every other device of the profile for one
    too (unless a request went out in the last 5 s; see
    [Camera screen](camera.md#capture-all)); otherwise only this camera.
  - **The mode menu** (`CameraModeMenu`,
    `lib/home/camera_mode_menu.dart`) sits in the app bar, top left,
    where other tabs show their name, shown with access whether or not a
    camera is open. It shows the mode's icon and name, in white over the
    scrim, with a drop-down arrow ("This camera ▾" at launch; tooltip
    "Camera mode"). A tap drops a menu of the four modes, each with its
    icon, name and what it does, the current one checked; picking one
    switches straight to it (see [Camera screen](camera.md)). It used to
    be a round button by Flip that cycled through the modes. There's no
    Screen off button: it's the Unattended mode.
    - **This camera** (Normal; a square; "Full screen"): this camera, full
      screen. It's the mode at launch, unless the device was left Stopped.
    - **All devices** (a grid; "Every device in a grid"): this device's
      camera in the top-left cell and every other device of the profile
      with its latest image (see [Camera screen](camera.md#all-devices))
      and a [presence dot](device-presence.md) on each. Opening it asks
      every device for a fresh grab (at most once a minute; see [Camera
      screen](camera.md#capture-all)).
    - **Unattended** (a moon; "Screen off, still capturing"): the screen
      dark, capturing and syncing on; the menu is reached once woken,
      after a tap on the dark screen.
    - **Stopped** (a stop sign; "Camera off, still syncing"): no
      capturing; events still sync.
  - **Flip camera** (the camera-switch icon) sits just left of Clip, as a
    quieter secondary button. It's shown only when the device has more than
    one camera. It switches back ↔ front where the camera's facing is known
    (skipping extra back lenses), and otherwise goes to the next camera.
    The old camera is fully closed before the next one opens, because most
    phones allow only one open camera. The new camera starts its rolling
    recording from scratch, so a clip right after a flip has less "before"
    history. The camera it switches to is remembered for this device and
    reopened at the next launch (above).
  - **Status pills, top left**, just under the app bar, so they never
    sit over Flip or Clip at the bottom, and under the mode menu
    (`CameraStatus` in `lib/home/camera_status.dart`): a **health
    warning** while a health check fails, the **battery**, its
    **temperature** (Android) and, after them for 4 s, the latest
    **message**, all in one pill style (`StatusPill`), 16 px from the
    sides and 8 px under the app bar. (There's no separate readiness pill
    any more: the Clip button carries it.) They're **one row that wraps**
    onto the next line where they don't fit, on every screen; only a
    message wider than the whole row is cut short with an ellipsis. (They
    used to sit bottom left, stacked above the buttons on phones.) The
    app bar's height is already in the body's top padding (the body runs
    behind the app bar), so it's counted once. See
    [Device location and battery](device-location.md) for the battery.
  - **Screen readers** read each pill's full label. Only the **message**
    and the **health warning** are live regions, read out when they show
    or change; the battery changes all the time, so it isn't announced,
    and neither is the Clip button's countdown (it isn't a live region;
    screen readers read its label and status when they reach it). A pill that does something when tapped (the message
    opening Monitoring, the health warning) is a **button** to screen
    readers too (`StatusPill.liveRegion`, `StatusPill.onTap`).
  - **Health warning** (`HealthWarningPill` in
    [lib/system_health.dart](../presence_app/lib/system_health.dart)):
    only an icon (`warning_amber_rounded`, in the error color), no label,
    first among the pills, shown with access while one of the
    [health checks](settings.md) fails (❌, or ⚠️ set on one side only),
    as they stand now (the auth API's start check and its retries, the
    Log tab's checks, the cloud sync). Its tooltip and screen-reader label
    say "Health check failed" and each failed check's explanation.
    **Tapping it** opens the Log tab's health panel when the Log tab is
    shown, Settings' health line otherwise. Gone once every check passes.
  - **Clip readiness (the Clip button's text color)** (`ClipButtonStatus` and
    `ClipButtonColors` in `lib/home/clip_button.dart`, from
    `CameraRig.readiness`): the Clip button shows whether an automatic
    clip (motion, the schedule) can be taken now. The label stays short;
    the tooltip and screen-reader label spell the state out:
    - **Ready** (green; label "Clip"; tooltip "Ready"): shown as soon as
      a camera is open, including right after a page reload or a flip,
      when no cooldown is running. A clip in the first seconds after
      opening simply has less *before* history.
    - **Cooldown** (amber; label "Clip · 4:59"; tooltip "Next automatic
      clip in 4:28") after **any clip**, whatever took it (the Clip
      button, motion, the schedule, the startup clip, Capture all or a
      remote capture request): the countdown of Settings' cooldown (5
      minutes by default), starting when the clip is grabbed. Below a
      minute it shows "45 s". Where "Clip · 4:59" doesn't fit (a 320 dp
      phone with Flip, large text) the label is the time alone ("4:59"),
      and where not even that fits, the button is the icon alone (the
      tooltip still has it all). The countdown and the automatic triggers
      use the same end time (`CameraRig.cooldownEnds`,
      [lib/camera/camera_rig.dart](../presence_app/lib/camera/camera_rig.dart)):
      - **motion** is ignored until it reaches zero;
      - a **scheduled (or startup) clip** due during it is taken the
        moment it ends (a one-shot timer wakes the schedule then), ahead
        of a motion clip, so steady motion can't hold it back; the next
        one counts from then;
      - the **Clip button is never blocked**: a press during the cooldown
        takes the clip and restarts the countdown from the press.
      It applies with motion clips turned off too, as long as scheduled
      clips are on. With **both motion and scheduled clips off** there's
      no automatic clip to wait for: no cooldown and no countdown.
      A clip time later than now (a clock set back, or a stored time from
      a clock ahead) counts as now, so the cooldown never runs longer
      than its length.
    - **Saving** (red; label "Clip", or "Clip · 4:59" with the cooldown;
      tooltip "Clip saving…", followed by "Next automatic clip in 4:59"
      with the cooldown) while the latest clip's *after* part is still
      being recorded, with automatic clips on or off. It **can still be
      pressed**, as before: a press takes another clip (its own *before*
      and *after* parts) and restarts the cooldown; `requestClips` has
      never held a press back.
    - **Disabled** (grey, flat, not pressable) when no clip can be
      taken, with the reason as its tooltip: "Camera off" (the mode
      button's Stopped), "No camera", "Camera starting…" (opening, or a
      flip), "Camera unavailable" (failed to open, or lost and being
      retried), else "Camera not ready".

    Colors: **discreet**, except while recording. The tone is only the
    **label's and icon's color**; the background is the same quiet
    neutral for ready, cooldown and disabled
    (`ClipButtonColors.background`), so the button doesn't shout. On the
    dark theme the app uses, Gruvbox `bg1` (`#3C3836`, a step darker than
    Flip's) with Gruvbox Material's muted green `#A9B665`, amber
    `#D8A657`, and a warm grey `#B0A08A` when disabled. A light theme gets
    Gruvbox's palest background `#F9F5D7` with `#5F6A28`, `#8F5902` and
    `#6F6359`. **While a clip is being taken** (its "after" seconds,
    `ClipTone.recording`) the **whole button is red**, Gruvbox `#CC241D`
    (`#9D0006` on a light theme) with the pale `#FBF1C7` label and icon
    (`ClipButtonColors.recording`), so recording can't be missed. Every pair is at
    least 4.5:1 (tested), and the dark theme's are muted (saturation
    under 0.65, tested). The button refreshes twice a
    second, rebuilding only when what it shows changes.

    - **The cooldown survives restarts and page reloads.** On launch, it's
      restored from this device's latest clip of any trigger in the stored
      events (clips other devices took, fetched from the cloud, don't
      count), so the countdown continues exactly where it was and nothing
      automatic re-fires early just because the app restarted. If a clip
      was taken since launch, the later of the two wins. A stored time
      later than now counts as now.
  - **Messages on the Camera tab are a pill** (`CameraMessage`,
    `CameraMessagePill`, kept for 4 s by `CameraMessages`, all in
    `lib/home/camera_messages.dart`), never a snackbar: top left, after
    the battery pills, for 4 s, so nothing over the camera moves (a
    snackbar pushed Flip and Clip up) or is covered. A newer message
    replaces it and restarts the 4 s. A label too long for the room is cut
    short; its tooltip has it all. Signed out, it's the only pill (no
    battery, and no buttons), top left. The messages:
    - **a clip starts** (the Clip button, motion, the schedule or the
      start), with the clip's icon: "Clip started · saving the next 10 s",
      "Motion detected · …", "Scheduled clip · …" or "Startup clip · …".
      **Tapping it** opens Monitoring, where the clip's event is (with
      access). On the other tabs it doesn't show. After any clip, the
      Clip button carries the cooldown;
    - **a sign-in fails**: "Sign-in failed: <reason>", with the icon in
      the error color. On another tab it's still a snackbar.
- **Monitoring:** the map of every subject's events, with their names,
  beside the event stream (above it on phones), a compact search and
  count and a small system events toggle at the top, each event's device
  (tap it to see only that device) (see
  [Monitoring](monitoring.md)).
- **A device's name leads to its events, from anywhere.** Tapping a
  device's ID or name (an event card's device, the device in an event's
  details, the account sheet's device list, an All grid cell's label)
  closes whatever is open over the tabs (the clip player, the account
  sheet, a subject's screen), switches to **Monitoring** and sets its
  events search to the device's ID, so the field shows open with it and
  only that device's events show (see [Events](events.md)). The names
  are buttons with the tooltip "Show this device's events", in the accent
  color; selectable IDs stay selectable (a long press or a drag selects,
  a tap goes). Without access (no Monitoring tab) they're plain text and
  do nothing.
  - One app-level scope, `ShowDeviceEvents`
    ([lib/device_events.dart](../presence_app/lib/device_events.dart)),
    put by the home screen around its tabs: its `onShow` pops back to the
    tabs, `HomeTabs.animateTo(monitoring)` and
    `EventFilters.showDevice`. Dialogs and sheets are routes outside the
    home screen, so what opens them passes it on
    (`ShowDeviceEvents.capture`: the clip player, the account sheet, a
    subject's screen). Each name is a `DeviceEventsLink`.
  - Test: `device_events_test.dart`: at 320 dp, tapping the device ID in
    the account sheet, an All grid label, the device in an event's details
    and an event card's device each end on Monitoring with the search
    set to the device's ID and only its events (the count too), the sheet
    or player closed and nothing overflowing; signed in without access the
    IDs aren't tappable; the link is a button with the tooltip, and plain
    selectable text outside a scope.
- **Settings:** the settings as a normal screen (no longer a drawer),
  **full width**, opening on this device's location map, and ending
  with this device's and profile's IDs (one line each) (see
  [Settings screen](settings.md)).
- **Log** (admins only, when turned on): the app's latest log messages
  (see [Log](log.md)).
- **Admin** (signed-in admins only): members' feedback, and a link to
  rbacr, where voucher codes and maintenance mode are managed; a page of
  the tabs like Settings, reached with the same slide;
  no back button (see
  [Membership](membership.md#the-admin-tab)). It used to be an app-bar
  button opening a separate screen.
- Nothing in the app bar or the navigation bar links out: on a full-screen camera, an accidental
  tap would open a browser. The source code link is at the end of the
  account sheet ([About](about.md)).
- The Flutter demo UI was removed entirely.
