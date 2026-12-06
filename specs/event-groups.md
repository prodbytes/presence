# Grouped events

The Monitoring tab's events can show **grouped** by subject and tag, or
**ungrouped**, newest first
([lib/event_groups.dart](../presence_app/lib/event_groups.dart),
`EventFilters.grouped`). Test: `event_groups_test.dart`.

## Subjects and tags

An event's **subject** is either:

- a **named subject**: a person or pet someone named, such as Julio or
  Suerte (a name tagged on the clip; see [Subjects](subjects.md)); or
- a **general subject**: a person or animal recognition saw on it, such
  as human or cat (an object tag that `isPersonOrAnimal`: `human`,
  `cat`, `dog`, `bird`…; see [Recognition](recognition.md)).

Anything else recognition saw (a car, a bottle) is a **tag**.

## The toggle

- **Grouped** is a mode of its own, **on by default**, turned on and off
  by an icon in the events' top row after the other toggles (`GroupEvents`,
  key `events-grouped`, a "workspaces" icon, highlighted when on; tooltip
  "Show events ungrouped, newest first" while on, "Group events by
  subject and tag" while off). See [Monitoring](monitoring.md).
- It's kept with the other filters across a browser refresh
  (`presence.eventFilters`, `grouped`).

## Grouped

- **The list** (`EventTimeline`) shows the events the filters show (the
  search, the system events and the events with no one toggles,
  [Events](events.md)), in groups (`groupEvents`), in this order:
  1. every **named subject**, then
  2. every **general subject**, then
  3. every **tag**, and last
  4. **"No subject or tag"**: the events in no other group (system
     events, clips with nothing on them), when there are any.
  Within each kind, the groups are ordered by their latest event, newest
  first. Each group has a **header** (`EventGroupHeader`, key
  `event-group-<kind>:<name>`, such as `event-group-subject:julio`,
  `event-group-general:cat`, `event-group-tag:car`, `event-group-other`):
  a square in the group's color (its dot on the map; a named subject's
  own, [Subjects](subjects.md)), an icon (a person for a named subject,
  an eye for a general one, a label for a tag), the name as written on
  its latest event and the count ("3 events"). Under it, **every event of
  the group**, newest first, as the usual cards.
- **An event shows in each of its groups** (Julio's clip with a cat and
  a bottle shows under Julio, cat and bottle). Names that are the same
  ignoring case and the spaces around them are one group.
- Tags changed on a clip (added, removed, renamed, here or on another
  device) regroup the list and the map at once.
- Opening an event (a dot tapped on the map, `EventFilters.focus`)
  scrolls to its first card.
- **The map** ([Subjects](subjects.md#on-the-monitoring-tab)) shows **one
  dot per group at its latest event with a location**, in the group's
  color, with its name beside it: tapping a named subject's name opens
  the subject's screen; a general subject's or tag's filters the events
  by it (the search). "No subject or tag" has no dot.

## Ungrouped

- **The list** shows the events once each, **newest first**.
- **The map** shows **the latest events with a location**: the newest
  `mapEvents` of them (Settings, 100 by default; 10 to 500), the newest
  solid and older ones fading, each in its first named subject's color
  or the theme's (keys `events-dot-<event id>`); no names.
