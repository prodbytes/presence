# Watched subjects

The user can watch a subject from an event card and be told when they
arrive or when they're missing
([lib/subject_watch.dart](../presence_app/lib/subject_watch.dart),
[lib/notify/](../presence_app/lib/notify/)). Test: `subject_watch_test.dart`.

A **subject** is a **named subject** (a person or pet someone named, such
as Julio or Suerte: `subject:<name>`) or a **general subject** (a person
or animal recognition saw, such as human or cat: `general:<label>`); see
[Grouped events](event-groups.md#subjects-and-tags).

## The three modes

Every subject pill on an event card has a small **watch icon**
(`SubjectWatchButton`, key `watch-<key>`, such as `watch-subject:julio`,
`watch-general:cat`), between the name and its **x**:

- on a named subject's pill ([Subjects](subjects.md#on-the-monitoring-tab));
- on a general subject's chip among the clip's tags: only `human` and the
  animals (`isPersonOrAnimal`), not things like a car.

Tapping it turns the subject to the next mode, for every card at once:

1. **Unwatched** (the default): a faint bell. Tooltip "Not watching
   Julio: tap to be told when they're seen".
2. **Monitored presence**: a walking person, in the theme's color. Told
   when the subject is **seen after the presence timeout without being
   seen**: they arrived (Julio entered the room).
3. **Monitored absence**: an hourglass, in the theme's color. Told when
   the subject **hasn't been seen for the absence timeout** (Suerte the cat
   not seen for a while).

Then unwatched again. Turning one on asks for permission to notify, from
the tap (as browsers require).

## When it tells

`SubjectWatcher` follows the event log (new and synced events, and tags
added later by recognition or a person) and the settings:

- **Presence:** a new sighting (a clip of the signed-in profile showing
  the subject) taken **since the watch started** (history loading and a
  restart don't count) whose **previous sighting is at least the presence
  timeout older**, or that has none. Once per arrival: more sightings soon
  after are the subject still being there.
- **Absence:** **the absence timeout after the last sighting** (or after
  the watch started, if never seen), checked on a timer. Once, until the
  subject is seen again.
- Only while the app runs on this device (no server push yet): a phone
  with the app closed isn't told.

## How it tells

- A **system notification**: `flutter_local_notifications` on Android
  (channel "Watched subjects", high importance; `POST_NOTIFICATIONS`),
  iOS (shown with the app open too: `AppDelegate` sets the notification
  center's delegate) and Linux; the browser's **Notification API** on the
  web, while the page is open (no service worker, so the app's own stays).
  One per subject: a newer one replaces it.
- A **snackbar** in the app too.
- Text, in the app's language: "Julio was seen" / "Living room · 14:32";
  "Suerte hasn't been seen" / "Not seen for 4 h, last at 2026-12-06
  10:02", or "Not seen in the 4 h since watching started".

## Settings

- The modes are kept in this device's settings (`subjects.watches`, by
  key: `{"subject:julio": "presence", "general:cat": "absence"}`), synced
  with them ([Settings](settings.md)): they apply on the device they were
  set on.
- **Settings → Events** has two sliders: **Watched presence: seen after**
  (`subjects.presenceMinutes`, default 30 min) and **Watched absence: not
  seen for** (`subjects.absenceMinutes`, default 4 h), each 5 min, 10 min,
  15 min, 30 min, 1 h, 2 h, 4 h, 8 h, 12 h or 24 h, and a note on how
  watching works.
