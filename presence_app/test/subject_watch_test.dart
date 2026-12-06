import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:presence_app/annotations.dart';
import 'package:presence_app/clips.dart';
import 'package:presence_app/config.dart';
import 'package:presence_app/events.dart';
import 'package:presence_app/notify/notifier.dart';
import 'package:presence_app/subject_watch.dart';
import 'package:presence_app/subjects.dart';

import 'fakes.dart';
import 'sealed.dart';

class FakeNotifier implements Notifier {
  final shown = <({int id, String title, String body})>[];
  int asked = 0;

  @override
  Future<bool> requestPermission() async {
    asked++;
    return true;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async => shown.add((id: id, title: title, body: body));
}

int _serial = 0;

/// A clip at [time] with [names] tagged and [objects] seen on it.
ClipRequested clipAt(
  DateTime time, {
  List<String> names = const [],
  List<String> objects = const [],
}) {
  final annotations = ClipAnnotations(const [], const {}, [
    for (final o in objects) ObjectTag(label: o, ms: 1000, score: 0.8),
  ]);
  final frame = testFrame(onePixelPng, 1200);
  for (final name in names) {
    annotations.add(name, 0.5, 0.5, frame: frame);
  }
  final n = _serial++;
  return ClipRequested(
    VideoClip.restored(
      id: 'clip-$n',
      cameraId: 'cam',
      cameraLabel: 'Living room',
      before: const Duration(seconds: 15),
      after: const Duration(seconds: 15),
      past: null,
      full: null,
    ),
    annotations: annotations,
    time: time,
    id: 'event-$n',
  );
}

void main() {
  group('SubjectsConfig watches', () {
    test('cycle unwatched, presence, absence; saved and read back', () {
      expect(SubjectWatch.unwatched.next, SubjectWatch.presence);
      expect(SubjectWatch.presence.next, SubjectWatch.absence);
      expect(SubjectWatch.absence.next, SubjectWatch.unwatched);

      final config = const SubjectsConfig()
          .withWatch(
            SubjectsConfig.subjectKey(' Julio '),
            SubjectWatch.presence,
          )
          .withWatch(SubjectsConfig.generalKey('Cat'), SubjectWatch.absence)
          .copyWith(
            presenceTimeout: const Duration(minutes: 10),
            absenceTimeout: const Duration(days: 3),
          );
      expect(config.watches, {
        'subject:julio': SubjectWatch.presence,
        'general:cat': SubjectWatch.absence,
      });
      // Kept within the choices.
      expect(config.absenceTimeout, const Duration(hours: 24));
      final read = SubjectsConfig.fromJson(config.toJson());
      expect(read, config);
      expect(read.withWatch('subject:julio', SubjectWatch.unwatched).watches, {
        'general:cat': SubjectWatch.absence,
      });
      expect(
        SubjectsConfig.fromJson({
          'watches': {'subject:a': 'sometimes', 'subject:b': 'absence', 3: 1},
        }).watches,
        {'subject:b': SubjectWatch.absence},
      );
      expect(
        const SubjectsConfig().watchOf('subject:x'),
        SubjectWatch.unwatched,
      );
    });
  });

  group('SubjectWatcher', () {
    late StreamController<AppEvent> bus;
    late EventLog log;
    late ConfigController config;
    late FakeNotifier notifier;
    late DateTime clock;
    late List<String> alerts;
    SubjectWatcher? watcher;

    setUp(() {
      bus = StreamController<AppEvent>.broadcast();
      log = EventLog(bus.stream);
      config = ConfigController();
      notifier = FakeNotifier();
      clock = DateTime(2026, 12, 6, 12);
      alerts = [];
    });

    tearDown(() {
      watcher?.dispose();
      log.dispose();
      bus.close();
    });

    SubjectWatcher start() => watcher = SubjectWatcher(
      log: log,
      config: config,
      notifier: notifier,
      l10n: () => SubjectWatcher.l10nFor(const Locale('en')),
      now: () => clock,
      onAlert: (title, body) => alerts.add(title),
    );

    void watch(String key, SubjectWatch mode) => config.update(
      (c) => c.copyWith(subjects: c.subjects.withWatch(key, mode)),
    );

    test('presence: told when Julio is seen after the timeout away, not for '
        'history or a sighting soon after the last', () {
      log.addHistory([
        clipAt(clock.subtract(const Duration(hours: 2)), names: ['Julio']),
      ]);
      start();
      watch('subject:julio', SubjectWatch.presence);
      expect(notifier.shown, isEmpty, reason: 'history is no arrival');

      clock = clock.add(const Duration(minutes: 1));
      log.addHistory([
        clipAt(clock, names: ['Julio']),
      ]);
      expect(notifier.shown.map((n) => n.title), ['Julio was seen']);
      expect(notifier.shown.single.body, startsWith('Living room · '));
      expect(alerts, ['Julio was seen']);

      // Still there: no news.
      clock = clock.add(const Duration(minutes: 5));
      log.addHistory([
        clipAt(clock, names: ['julio']),
      ]);
      expect(notifier.shown, hasLength(1));

      // Back after the 30 min default.
      clock = clock.add(const Duration(minutes: 31));
      log.addHistory([
        clipAt(clock, names: ['Julio']),
      ]);
      expect(notifier.shown, hasLength(2));

      // Someone else, or Julio's watch turned off: nothing.
      clock = clock.add(const Duration(hours: 1));
      log.addHistory([
        clipAt(clock, names: ['Ana']),
      ]);
      watch('subject:julio', SubjectWatch.unwatched);
      clock = clock.add(const Duration(hours: 1));
      log.addHistory([
        clipAt(clock, names: ['Julio']),
      ]);
      expect(notifier.shown, hasLength(2));
    });

    test('presence of a general subject: a person seen', () {
      start();
      watch('general:human', SubjectWatch.presence);
      clock = clock.add(const Duration(minutes: 1));
      log.addHistory([
        clipAt(clock, objects: ['car']),
      ]);
      expect(notifier.shown, isEmpty);
      final clip = clipAt(clock, objects: ['car']);
      log.addHistory([clip]);
      // Recognition tags it later.
      clip.annotations.setObjects([
        const ObjectTag(label: 'human', ms: 0, score: 0.9),
      ]);
      expect(notifier.shown.map((n) => n.title), ['human was seen']);
    });

    testWidgets('absence: told once when Suerte is not seen for the timeout, '
        'and again only after she was seen', (tester) async {
      log.addHistory([
        clipAt(clock.subtract(const Duration(hours: 1)), names: ['Suerte']),
      ]);
      start();
      watch('subject:suerte', SubjectWatch.absence);
      expect(notifier.shown, isEmpty);

      // 4 h (the default) after she was last seen: 3 h from now.
      clock = clock.add(const Duration(hours: 3, seconds: 5));
      await tester.pump(const Duration(hours: 3, seconds: 5));
      expect(notifier.shown.map((n) => n.title), ["Suerte hasn't been seen"]);
      expect(notifier.shown.single.body, startsWith('Not seen for 4 h'));

      clock = clock.add(const Duration(hours: 5));
      await tester.pump(const Duration(hours: 5));
      expect(notifier.shown, hasLength(1), reason: 'once per absence');

      log.addHistory([
        clipAt(clock, names: ['Suerte']),
      ]);
      clock = clock.add(const Duration(hours: 4, seconds: 5));
      await tester.pump(const Duration(hours: 4, seconds: 5));
      expect(notifier.shown, hasLength(2));
      watcher!.dispose();
      watcher = null;
    });

    testWidgets('absence of a subject never seen counts from the watch', (
      tester,
    ) async {
      start();
      watch('general:cat', SubjectWatch.absence);
      config.update(
        (c) => c.copyWith(
          subjects: c.subjects.copyWith(
            absenceTimeout: const Duration(minutes: 10),
          ),
        ),
      );
      clock = clock.add(const Duration(minutes: 11));
      await tester.pump(const Duration(minutes: 11));
      expect(
        notifier.shown.single.body,
        'Not seen in the 10 min since watching started',
      );
      watcher!.dispose();
      watcher = null;
    });
  });

  group('the watch button on a subject pill', () {
    testWidgets('cycles the modes, asking to notify', (tester) async {
      final bus = StreamController<AppEvent>.broadcast();
      addTearDown(bus.close);
      final log = EventLog(bus.stream);
      addTearDown(log.dispose);
      final config = ConfigController();
      final notifier = FakeNotifier();
      final watcher = SubjectWatcher(
        log: log,
        config: config,
        notifier: notifier,
        l10n: () => SubjectWatcher.l10nFor(const Locale('en')),
      );
      addTearDown(watcher.dispose);
      final clip = clipAt(
        DateTime(2026, 12, 6),
        names: ['Julio'],
        objects: ['cat', 'car'],
      );
      await tester.pumpWidget(
        SubjectWatchScope(
          watcher: watcher,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  EventSubjects(event: clip),
                  Builder(builder: (context) => clip.buildCard(context)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final julio = find.byKey(const Key('watch-subject:julio')).first;
      expect(find.byKey(const Key('watch-general:cat')), findsWidgets);
      // A car isn't a subject.
      expect(find.byKey(const Key('watch-general:car')), findsNothing);
      expect(
        find.byTooltip("Not watching Julio: tap to be told when they're seen"),
        findsWidgets,
      );

      await tester.tap(julio);
      await tester.pumpAndSettle();
      expect(config.subjects.watchOf('subject:julio'), SubjectWatch.presence);
      expect(notifier.asked, 1);
      expect(find.byIcon(Icons.directions_walk), findsWidgets);

      await tester.tap(julio);
      await tester.pumpAndSettle();
      expect(config.subjects.watchOf('subject:julio'), SubjectWatch.absence);
      expect(find.byIcon(Icons.hourglass_bottom), findsWidgets);

      await tester.tap(julio);
      await tester.pumpAndSettle();
      expect(config.subjects.watches, isEmpty);
      expect(notifier.asked, 2, reason: 'not when turned off');

      await tester.tap(find.byKey(const Key('watch-general:cat')).first);
      await tester.pumpAndSettle();
      expect(config.subjects.watchOf('general:cat'), SubjectWatch.presence);
    });

    testWidgets('no button without a watcher', (tester) async {
      final clip = clipAt(DateTime(2026, 12, 6), names: ['Julio']);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: EventSubjects(event: clip)),
        ),
      );
      expect(find.byKey(const Key('watch-subject:julio')), findsNothing);
      expect(find.byKey(const Key('event-subject-julio')), findsOneWidget);
    });
  });
}
