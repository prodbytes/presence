import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;

import 'clips.dart';
import 'event_flags.dart';
import 'events.dart';
import 'subjects.dart';

/// What an [EventGroup] gathers. An event's subject is a named subject
/// (a person or pet someone named, such as Julio or Suerte) or a general
/// one (what recognition saw: a human, a cat); anything else recognition
/// saw is a tag.
enum EventGroupKind {
  /// The events a named subject (a person or pet) is tagged on.
  subject,

  /// The events recognition saw a person or an animal on (an object tag
  /// that [isPersonOrAnimal]: `human`, `cat`, `dog`…).
  generalSubject,

  /// The events recognition saw another thing on (an object tag: `car`,
  /// `bottle`).
  tag,

  /// The events in no other group: no subject or tag on them.
  other,
}

/// Events that share a subject or a tag, in grouped mode
/// ([EventFilters.grouped]): the events list shows each group under its
/// header, and the map each group's latest event with a location.
@immutable
class EventGroup {
  const EventGroup({
    required this.kind,
    required this.id,
    required this.name,
    required this.events,
  });

  final EventGroupKind kind;

  /// The subject's or tag's name in lower case, trimmed ([Subject.idOf]);
  /// empty for [EventGroupKind.other].
  final String id;

  /// As written on the group's latest event; empty for
  /// [EventGroupKind.other].
  final String name;

  /// Newest first; never empty.
  final List<AppEvent> events;

  AppEvent get latest => events.first;

  /// Unique among the groups of one list: `subject:rex`, `general:cat`,
  /// `tag:car`, `other`.
  String get key => switch (kind) {
    EventGroupKind.subject => 'subject:$id',
    EventGroupKind.generalSubject => 'general:$id',
    EventGroupKind.tag => 'tag:$id',
    EventGroupKind.other => 'other',
  };

  /// The group's color: a named subject's own ([Subject.colorOf]), so its
  /// header, its dot and its cards' squares match; a general subject's or
  /// tag's from its name the same way. Null for [EventGroupKind.other],
  /// which has no dot.
  Color? get color => kind == EventGroupKind.other ? null : Subject.colorOf(id);

  /// The newest of [events] with a location, however old; null if none
  /// has one.
  AppEvent? get latestLocated {
    for (final e in events) {
      if (e.location != null) return e;
    }
    return null;
  }
}

/// [events] (newest first, as the list shows them) grouped: the subjects
/// first, every named subject tagged on them and then every general one
/// (a person or animal recognition saw), then every other tag, each group
/// newest first and the groups of each kind ordered by their latest
/// event, newest first; last, the events in none
/// ([EventGroupKind.other]). An event shows in each of its groups. Names
/// that are the same ignoring case and the spaces around them are one
/// group, named as on its latest event.
List<EventGroup> groupEvents(List<AppEvent> events) {
  final subjects = <String, ({String name, List<AppEvent> events})>{};
  final general = <String, ({String name, List<AppEvent> events})>{};
  final tags = <String, ({String name, List<AppEvent> events})>{};
  final other = <AppEvent>[];
  void add(
    Map<String, ({String name, List<AppEvent> events})> groups,
    String name,
    AppEvent event,
    Set<String> seen,
  ) {
    final id = Subject.idOf(name);
    // Tagged twice on one clip is still one event.
    if (id.isEmpty || !seen.add(id)) return;
    (groups[id] ??= (name: name.trim(), events: [])).events.add(event);
  }

  final sorted = [...events]..sort((a, b) => b.time.compareTo(a.time));
  for (final event in sorted) {
    if (event is! ClipRequested) {
      other.add(event);
      continue;
    }
    final annotations = event.annotations;
    final seenSubjects = <String>{};
    for (final tag in annotations.tags) {
      add(subjects, tag.name, event, seenSubjects);
    }
    final seenObjects = <String>{};
    for (final object in annotations.objects ?? const []) {
      final kind = isPersonOrAnimal(object.label) ? general : tags;
      add(kind, object.label, event, seenObjects);
    }
    if (seenSubjects.isEmpty && seenObjects.isEmpty) other.add(event);
  }
  List<EventGroup> of(
    EventGroupKind kind,
    Map<String, ({String name, List<AppEvent> events})> groups,
  ) => [
    for (final MapEntry(:key, :value) in groups.entries)
      EventGroup(kind: kind, id: key, name: value.name, events: value.events),
  ]..sort((a, b) => b.latest.time.compareTo(a.latest.time));

  return [
    ...of(EventGroupKind.subject, subjects),
    ...of(EventGroupKind.generalSubject, general),
    ...of(EventGroupKind.tag, tags),
    if (other.isNotEmpty)
      EventGroup(kind: EventGroupKind.other, id: '', name: '', events: other),
  ];
}
