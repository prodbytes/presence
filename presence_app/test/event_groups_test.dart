import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:presence_app/config.dart';
import 'package:presence_app/event_groups.dart';
import 'package:presence_app/events.dart';
import 'package:presence_app/monitoring.dart';

import 'label_remove_test.dart' show clipOf;

void main() {
  group('groupEvents', () {
    test('named subjects, then general ones, then tags, then the rest; '
        'an event in each of its groups', () {
      final events = [
        clipOf(['Julio'], minute: 5, objects: ['human', 'bottle']),
        clipOf(['Suerte'], minute: 4, objects: ['cat']),
        clipOf([' julio '], minute: 3),
        clipOf([], minute: 2, objects: ['car']),
        clipOf([], minute: 1),
        AppEvent(
          icon: Icons.circle,
          title: 'Started',
          id: 'started',
          time: DateTime(2026, 10, 1, 12),
        ),
      ];
      final groups = groupEvents(events);
      expect(groups.map((g) => g.key), [
        'subject:julio',
        'subject:suerte',
        'general:human',
        'general:cat',
        'tag:bottle',
        'tag:car',
        'other',
      ]);
      Iterable<String> ids(String key) =>
          groups.firstWhere((g) => g.key == key).events.map((e) => e.id);
      // Newest first; same name ignoring case and spaces; as written last.
      expect(ids('subject:julio'), ['event-5', 'event-3']);
      expect(groups.first.name, 'Julio');
      expect(ids('general:human'), ['event-5']);
      expect(ids('tag:bottle'), ['event-5']);
      expect(ids('other'), ['event-1', 'started']);
      expect(groups.last.color, isNull);
      expect(groups.first.latestLocated?.id, 'event-5');
    });

    test('no events, no groups', () => expect(groupEvents(const []), isEmpty));
  });

  group('grouped mode', () {
    late StreamController<AppEvent> bus;
    late EventLog log;
    late EventFilters filters;

    setUp(() {
      bus = StreamController<AppEvent>.broadcast();
      log = EventLog(bus.stream)
        ..addHistory([
          clipOf(['Julio'], minute: 3, objects: ['human']),
          clipOf(['Suerte'], minute: 2, objects: ['cat']),
          clipOf([], minute: 1, objects: ['car']),
        ]);
      filters = EventFilters();
    });

    tearDown(() {
      filters.dispose();
      bus.close();
    });

    Future<void> show(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1500, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MonitoringView(
              log: log,
              config: ConfigController(),
              tiles: const SizedBox(),
              filters: filters,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<String> headers(WidgetTester tester) => [
      for (final e
          in find
              .byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.startsWith(
                      'event-group-',
                    ),
              )
              .evaluate())
        (e.widget.key! as ValueKey<String>).value,
    ];

    testWidgets('on by default: a header per group, and on the map each '
        "group's latest event with its name; off: one list and the latest "
        'events', (tester) async {
      await show(tester);
      final toggle = find.byKey(const Key('events-grouped'));
      expect(
        find.descendant(
          of: find.byKey(const Key('monitoring-filters')),
          matching: toggle,
        ),
        findsOneWidget,
      );
      expect(tester.widget<IconButton>(toggle).isSelected, isTrue);
      expect(
        find.byTooltip('Show events ungrouped, newest first'),
        findsOneWidget,
      );
      expect(headers(tester), [
        'event-group-subject:julio',
        'event-group-subject:suerte',
        'event-group-general:human',
        'event-group-general:cat',
        'event-group-tag:car',
      ]);
      expect(find.text('1 event'), findsNWidgets(5));
      expect(
        find.byKey(const Key('subjects-dot-julio-event-3')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('general-dot-cat-event-2')), findsOneWidget);
      expect(find.byKey(const Key('tags-label-car')), findsOneWidget);
      expect(find.byKey(const Key('events-dot-event-1')), findsNothing);

      // A tag's name on the map filters the events by it.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('tags-label-car')),
          matching: find.text('car'),
        ),
      );
      await tester.pumpAndSettle();
      expect(filters.search.value, 'car');
      expect(headers(tester), ['event-group-tag:car']);
      filters.search.value = '';
      await tester.pumpAndSettle();

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(filters.grouped.value, isFalse);
      expect(headers(tester), isEmpty);
      expect(find.byKey(const Key('subjects-label-julio')), findsNothing);
      for (final id in ['event-1', 'event-2', 'event-3']) {
        expect(find.byKey(Key('events-dot-$id')), findsOneWidget);
      }
    });

    testWidgets('a tag removed regroups the list and the map', (tester) async {
      await show(tester);
      expect(headers(tester), contains('event-group-tag:car'));
      (log.events.firstWhere((e) => e.id == 'event-1') as dynamic).annotations
          .removeObject('car');
      await tester.pumpAndSettle();
      expect(headers(tester), isNot(contains('event-group-tag:car')));
      expect(headers(tester), contains('event-group-other'));
      expect(find.text('No subject or tag'), findsOneWidget);
      expect(find.byKey(const Key('tags-label-car')), findsNothing);
    });
  });
}
