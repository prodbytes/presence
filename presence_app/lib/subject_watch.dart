import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'clips.dart';
import 'config.dart';
import 'events.dart';
import 'l10n/l10n.dart';
import 'notify/notifier.dart';
import 'settings.dart' show formatEvery;
import 'subjects.dart';
import 'time_format.dart';

/// Watches the subjects the user asked to ([SubjectsConfig.watches]) and
/// notifies them ([Notifier], and [onAlert] in the app):
///
/// - **presence** ([SubjectWatch.presence]): when the subject is seen after
///   [SubjectsConfig.presenceTimeout] without being seen (Julio entered the
///   room); once per arrival, and only for clips taken since the watching
///   started (not history loading or a restart);
/// - **absence** ([SubjectWatch.absence]): when the subject hasn't been seen
///   for [SubjectsConfig.absenceTimeout] (since they were last seen, or since
///   the watching started if never); once, until they're seen again.
///
/// A subject is a named one (`subject:julio`: the name tagged on a clip) or
/// a general one (`general:cat`: a person or animal recognition saw). Only
/// [profileOf]'s events count. Runs while the app does.
class SubjectWatcher {
  SubjectWatcher({
    required this.log,
    required this.config,
    required this.notifier,
    required this.l10n,
    this.profileOf,
    this.onAlert,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    log.addListener(_check);
    log.annotations.addListener(_check);
    config.addListener(_check);
    _check();
  }

  final EventLog log;
  final ConfigController config;
  final Notifier notifier;

  /// The app's language, for the notifications' text.
  final AppLocalizations Function() l10n;

  /// The signed-in profile: only its events count (null: signed out).
  final String? Function()? profileOf;

  /// Also tells the app ([title] and [body]: a snackbar).
  final void Function(String title, String body)? onAlert;

  final DateTime Function() _now;

  /// When each watched subject started being watched (here, this run).
  final _since = <String, DateTime>{};

  /// The sighting each subject's last arrival was notified for.
  final _arrived = <String, DateTime>{};

  /// The last sighting (or watch start) each absence was notified for.
  final _missed = <String, DateTime>{};

  Timer? _timer;

  /// The language to notify in: [locale], or the device's, or English.
  static AppLocalizations l10nFor(Locale? locale) {
    for (final l in [?locale, PlatformDispatcher.instance.locale]) {
      try {
        return lookupAppLocalizations(Locale(l.languageCode));
      } catch (_) {
        // Not one the app speaks: the next.
      }
    }
    return lookupAppLocalizations(const Locale('en'));
  }

  /// Turns [key]'s watch to the next mode (unwatched, presence, absence,
  /// unwatched…), asking to notify first when it starts watching.
  Future<SubjectWatch> cycle(String key) async {
    final next = config.subjects.watchOf(key).next;
    if (next != SubjectWatch.unwatched) {
      // Asked from the tap, as browsers require.
      unawaited(notifier.requestPermission());
    }
    config.update((c) => c.copyWith(subjects: c.subjects.withWatch(key, next)));
    return next;
  }

  /// Whether [event] shows the subject [key].
  static bool shows(AppEvent event, String key) {
    if (event is! ClipRequested) return false;
    final annotations = event.annotations;
    if (key.startsWith('subject:')) {
      final id = key.substring('subject:'.length);
      return annotations.tags.any((t) => Subject.idOf(t.name) == id);
    }
    if (key.startsWith('general:')) {
      final label = key.substring('general:'.length);
      return (annotations.objects ?? const []).any(
        (o) => o.label.trim().toLowerCase() == label,
      );
    }
    return false;
  }

  /// [key]'s two latest sightings, newest first.
  List<ClipRequested> _sightings(String key) {
    final found = <ClipRequested>[];
    for (final e in log.eventsOf(profileOf?.call())) {
      if (shows(e, key)) found.add(e as ClipRequested);
      if (found.length == 2) break;
    }
    return found;
  }

  /// The name to notify with: as written on [event].
  static String _nameOf(String key, ClipRequested? event) {
    final id = key.substring(key.indexOf(':') + 1);
    if (event == null) return id;
    if (key.startsWith('subject:')) {
      for (final t in event.annotations.tags) {
        if (Subject.idOf(t.name) == id) return t.name.trim();
      }
    }
    return id;
  }

  void _check() {
    final now = _now();
    final subjects = config.subjects;
    final watches = subjects.watches;
    for (final map in [_since, _arrived, _missed]) {
      map.removeWhere((key, _) => !watches.containsKey(key));
    }
    DateTime? next;
    for (final MapEntry(:key, value: watch) in watches.entries) {
      final since = _since.putIfAbsent(key, () => now);
      final sightings = _sightings(key);
      final latest = sightings.firstOrNull;
      switch (watch) {
        case SubjectWatch.presence:
          if (latest == null || !latest.time.isAfter(since)) break;
          if (_arrived[key] == latest.time) break;
          final previous = sightings.elementAtOrNull(1)?.time;
          final arrived =
              previous == null ||
              latest.time.difference(previous) >= subjects.presenceTimeout;
          // A sighting soon after the last one: still there.
          _arrived[key] = latest.time;
          if (arrived) _notifySeen(key, latest);
        case SubjectWatch.absence:
          final from = latest?.time ?? since;
          final due = from.add(subjects.absenceTimeout);
          if (now.isBefore(due)) {
            if (next == null || due.isBefore(next)) next = due;
          } else if (_missed[key] != from) {
            _missed[key] = from;
            _notifyMissing(key, latest, subjects.absenceTimeout);
          }
        case SubjectWatch.unwatched:
          break;
      }
    }
    _timer?.cancel();
    _timer = next == null
        ? null
        : Timer(next.difference(now) + const Duration(seconds: 1), _check);
  }

  void _notifySeen(String key, ClipRequested event) {
    final l = l10n();
    _notify(
      key,
      l.watchSeenTitle(_nameOf(key, event)),
      l.watchSeenBody(event.clip.cameraLabel, formatHourMinute(event.time)),
    );
  }

  void _notifyMissing(String key, ClipRequested? last, Duration timeout) {
    final l = l10n();
    _notify(
      key,
      l.watchMissingTitle(_nameOf(key, last)),
      last == null
          ? l.watchMissingNever(formatEvery(timeout))
          : l.watchMissingBody(
              formatEvery(timeout),
              formatEventTime(last.time),
            ),
    );
  }

  void _notify(String key, String title, String body) {
    debugPrint('Presence: watch $key: $title. $body');
    unawaited(notifier.show(id: _idOf(key), title: title, body: body));
    onAlert?.call(title, body);
  }

  /// A notification ID for [key], the same on every run.
  static int _idOf(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) % 1000003;
    }
    return hash;
  }

  void dispose() {
    _timer?.cancel();
    log.removeListener(_check);
    log.annotations.removeListener(_check);
    config.removeListener(_check);
  }
}

/// Makes the [SubjectWatcher] reachable from the event cards' subject
/// pills ([SubjectWatchButton]); cards without it have no watch button.
class SubjectWatchScope extends InheritedWidget {
  const SubjectWatchScope({
    super.key,
    required this.watcher,
    required super.child,
  });

  final SubjectWatcher watcher;

  static SubjectWatcher? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SubjectWatchScope>()?.watcher;

  @override
  bool updateShouldNotify(SubjectWatchScope old) => watcher != old.watcher;
}

/// On a subject's pill on an event card: shows how the subject is watched
/// ([SubjectWatch]) and, tapped, turns it to the next mode: unwatched (a
/// faint bell), monitored presence (a person arriving), monitored absence
/// (an hourglass), unwatched again. Nothing without a [SubjectWatchScope].
class SubjectWatchButton extends StatelessWidget {
  const SubjectWatchButton({
    super.key,
    required this.watchKey,
    required this.name,
  });

  /// [SubjectsConfig.subjectKey] or [SubjectsConfig.generalKey].
  final String watchKey;

  /// As shown on the pill, for the tooltip.
  final String name;

  static IconData iconOf(SubjectWatch watch) => switch (watch) {
    SubjectWatch.unwatched => Icons.notifications_none,
    SubjectWatch.presence => Icons.directions_walk,
    SubjectWatch.absence => Icons.hourglass_bottom,
  };

  @override
  Widget build(BuildContext context) {
    final watcher = SubjectWatchScope.maybeOf(context);
    if (watcher == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: watcher.config,
      builder: (context, _) {
        final l = context.l10n;
        final subjects = watcher.config.subjects;
        final watch = subjects.watchOf(watchKey);
        final scheme = Theme.of(context).colorScheme;
        return Tooltip(
          message: switch (watch) {
            SubjectWatch.unwatched => l.watchOffTooltip(name),
            SubjectWatch.presence => l.watchPresenceTooltip(
              name,
              formatEvery(subjects.presenceTimeout),
            ),
            SubjectWatch.absence => l.watchAbsenceTooltip(
              name,
              formatEvery(subjects.absenceTimeout),
            ),
          },
          child: Semantics(
            button: true,
            child: InkWell(
              key: Key('watch-$watchKey'),
              customBorder: const CircleBorder(),
              onTap: () => watcher.cycle(watchKey),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(
                  iconOf(watch),
                  size: 14,
                  color: watch == SubjectWatch.unwatched
                      ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
                      : scheme.primary,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
