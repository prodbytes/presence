import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:presence_app/auth/profile_client.dart';
import 'package:presence_app/auth/roles_service.dart';
import 'package:presence_app/battery.dart';
import 'package:presence_app/config.dart';
import 'package:presence_app/events.dart';
import 'package:presence_app/main.dart';
import 'package:presence_app/storage/event_store.dart';
import 'package:presence_app/storage/media_store.dart';
import 'package:presence_app/storage/persistence.dart';

import 'fakes.dart';

const _profile = 'automatic_paranoid_axolotl';
const _joined = 'huge_wavy_darter';

/// No battery and no platform channels behind it.
class _NoBattery implements BatteryReader {
  @override
  Future<BatteryReading?> read() async => null;

  @override
  Stream<void> get changes => const Stream.empty();
}

void main() {
  group('HttpProfileClient', () {
    test('a link refused for the account\'s own data says how many events '
        'it has; other refusals stay plain', () async {
      var reason = 'ownData';
      final client = HttpProfileClient(
        Uri.parse('https://presence.example'),
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'error': 'no',
              'reason': reason,
              'events': 40,
              'more': false,
            }),
            409,
          ),
        ),
      );

      final refusal = await client
          .link('tok', 'ABCD-EFGH')
          .then<Object?>((_) => null, onError: (Object e) => e);
      expect(refusal, isA<LinkHasOwnData>());
      expect((refusal! as LinkHasOwnData).events, 40);
      expect((refusal as LinkHasOwnData).statusCode, 409);

      reason = 'linked';
      final plain = await client
          .link('tok', 'ABCD-EFGH')
          .then<Object?>((_) => null, onError: (Object e) => e);
      expect(plain, isA<RolesException>());
      expect(plain, isNot(isA<LinkHasOwnData>()));
    });

    test('join says what becomes of the data, and asks again until the '
        'API is done', () async {
      final requests = <http.Request>[];
      final client = HttpProfileClient(
        Uri.parse('https://presence.example'),
        client: MockClient((request) async {
          requests.add(request);
          return requests.length < 3
              ? http.Response(
                  jsonEncode({
                    'joining': _joined,
                    'data': 'merge',
                    'objects': 1000,
                    'complete': false,
                  }),
                  202,
                )
              : http.Response(
                  jsonEncode({
                    'profile': _joined,
                    'shared': [],
                    'accounts': [
                      {
                        'email': 'ana@nu01.com',
                        'owner': true,
                        'current': false,
                      },
                      {
                        'email': 'ana@example.com',
                        'owner': false,
                        'current': true,
                      },
                    ],
                  }),
                  200,
                );
        }),
      );

      final result = await client.join('tok', 'ABCD-EFGH', LinkData.merge);

      expect(result.complete, isTrue);
      expect(result.profile, _joined);
      expect(result.accounts.map((a) => a.email), [
        'ana@nu01.com',
        'ana@example.com',
      ]);
      expect(requests, hasLength(3));
      expect(requests.first.url.path, '/api/auth/profile/link');
      expect(requests.first.url.queryParameters, {'data': 'merge'});
      expect(requests.first.body, 'ABCD-EFGH');
    });

    test('join gives up after its rounds, not complete', () async {
      final client = HttpProfileClient(
        Uri.parse('https://presence.example'),
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({'joining': _joined, 'complete': false}),
            202,
          ),
        ),
      );

      final result = await client.join(
        'tok',
        'ABCD-EFGH',
        LinkData.prune,
        rounds: 2,
      );

      expect(result.complete, isFalse);
      expect(result.profile, isNull);
    });

    test('the listing says when a join isn\'t finished', () async {
      final client = HttpProfileClient(
        Uri.parse('https://presence.example'),
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({
              'profile': _profile,
              'joining': {'profile': _joined, 'data': 'prune'},
              'shared': [],
              'accounts': [
                {'email': 'ana@example.com', 'owner': true, 'current': true},
              ],
            }),
            200,
          ),
        ),
      );

      final listing = await client.listing('tok');

      expect(listing.profile, _profile);
      expect(listing.accounts.single.email, 'ana@example.com');
      expect(listing.joining?.profile, _joined);
      expect(listing.joining?.data, LinkData.prune);
    });
  });

  group('Persistence.moveProfile', () {
    test('gives the profile joined every event of the merged one, whoever '
        'recorded it, and nothing else', () async {
      final bus = AppEventBus();
      final persistence = Persistence(
        factory: Future.value(newIdbFactoryMemory()),
        bus: bus,
        config: ConfigController(),
        mediaStore: IdbMediaStore.new,
      );
      addTearDown(() {
        persistence.dispose();
        bus.close();
      });
      final store = await persistence.store;
      for (final (id, profile, device) in [
        ('mine', _profile, 'calm_quiet_otter'),
        ('theirs', _profile, 'brave_phone'),
        ('signed-out', null, 'calm_quiet_otter'),
        ('other', 'other_profile_here', 'calm_quiet_otter'),
      ]) {
        await store.putEvent({
          'id': id,
          'type': AppEvent.genericType,
          'title': 'Door $id',
          'time': 1000,
          'deviceId': device,
          'profileId': ?profile,
        });
      }

      final moved = await persistence.moveProfile(_profile, _joined);

      expect(moved, 2);
      final profiles = {
        for (final r in await store.allEvents()) r['id']: r['profileId'],
      };
      expect(profiles, {
        'mine': _joined,
        'theirs': _joined,
        'signed-out': null,
        'other': 'other_profile_here',
      });
    });
  });

  group('in the app', () {
    /// The app with this profile's event from another device, and another
    /// profile's; the account has cloud data of its own.
    Future<(FakeProfileClient, IdbFactory)> launch(
      WidgetTester tester, {
      PendingJoin? joining,
    }) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final storage = newIdbFactoryMemory();
      final seed = await tester.runAsync(() => EventStore.open(storage));
      for (final (id, profile) in [
        ('theirs', _profile),
        ('other', 'other_profile_here'),
      ]) {
        await tester.runAsync(
          () => seed!.putEvent({
            'id': id,
            'type': AppEvent.genericType,
            'title': 'Door $id',
            'time': DateTime.now().millisecondsSinceEpoch,
            'deviceId': 'brave_phone',
            'userId': '1',
            'profileId': profile,
          }),
        );
      }
      seed!.close();
      final profiles = FakeProfileClient()
        ..ownData = 40
        ..joining = joining;
      await tester.pumpWidget(
        PresenceApp(
          consentGiven: true,
          cameras: openFakes(const []),
          storage: storage,
          mediaIo: fakeMediaIo,
          auth: FakeAuthService.signedIn(),
          rolesClient: FakeRolesClient([userRole]),
          rbacrClient: FakeRbacrClient(),
          profileClient: profiles,
          mapTiles: const SizedBox(),
          locator: NoLocation(),
          battery: _NoBattery(),
          links: const Stream.empty(),
        ),
      );
      await tester.pumpAndSettle();
      await settleStorage(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('linked-accounts')));
      await tester.pumpAndSettle();
      return (profiles, storage);
    }

    Future<void> enterCode(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const Key('link-code-field')),
        'ABCD-EFGH',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('use-link-code')));
      await tester.pumpAndSettle();
    }

    /// This device's events, by ID, with their profiles.
    Future<Map<Object?, Object?>> events(
      WidgetTester tester,
      IdbFactory storage,
    ) async {
      await tester.pumpWidget(const SizedBox());
      await settleStorage(tester);
      return (await tester.runAsync(() async {
        final store = await EventStore.open(storage);
        final events = {
          for (final r in await store.allEvents()) r['id']: r['profileId'],
        };
        store.close();
        return events;
      }))!;
    }

    testWidgets('an account with its own data is asked, and merging brings '
        'its events along', (tester) async {
      final (profiles, storage) = await launch(tester);

      await enterCode(tester);

      expect(find.byKey(const Key('own-data-dialog')), findsOneWidget);
      expect(
        find.text('40 events are in this account\'s cloud.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('own-data-merge')));
      await tester.pump();
      await settleStorage(tester);
      await tester.pumpAndSettle();

      expect(profiles.joined, [('ABCD-EFGH', LinkData.merge)]);
      expect(find.text('Linked to ana@nu01.com.'), findsOneWidget);
      expect(find.byKey(const Key('linked-ana@nu01.com')), findsOneWidget);
      final ids = await events(tester, storage);
      expect(ids['theirs'], _joined);
      expect(ids['other'], 'other_profile_here');
    });

    testWidgets('pruning deletes the account\'s events before it links', (
      tester,
    ) async {
      final (profiles, storage) = await launch(tester);

      await enterCode(tester);
      await tester.tap(find.byKey(const Key('own-data-prune')));
      await tester.pump();
      await settleStorage(tester);
      await tester.pumpAndSettle();

      expect(profiles.joined, [('ABCD-EFGH', LinkData.prune)]);
      expect(find.text('Linked to ana@nu01.com.'), findsOneWidget);
      final ids = await events(tester, storage);
      expect(ids.containsKey('theirs'), isFalse);
      expect(ids['other'], 'other_profile_here');
    });

    testWidgets('cancelling links nothing', (tester) async {
      final (profiles, storage) = await launch(tester);

      await enterCode(tester);
      await tester.tap(find.byKey(const Key('own-data-cancel')));
      await tester.pumpAndSettle();

      expect(profiles.joined, isEmpty);
      expect(find.byKey(const Key('linked-done')), findsNothing);
      expect(find.byKey(const Key('linked-error')), findsNothing);
      final ids = await events(tester, storage);
      expect(ids['theirs'], _profile);
    });

    testWidgets('a join not finished is offered to finish', (tester) async {
      final (profiles, _) = await launch(tester);
      // A big folder: the first request doesn't finish it.
      profiles.joinRoundsLeft = 1;
      await enterCode(tester);
      await tester.tap(find.byKey(const Key('own-data-merge')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('join-pending')), findsOneWidget);
      expect(find.byKey(const Key('make-link-code')), findsNothing);

      await tester.tap(find.byKey(const Key('finish-join')));
      await tester.pump();
      await settleStorage(tester);
      await tester.pumpAndSettle();

      expect(profiles.joined, [
        ('ABCD-EFGH', LinkData.merge),
        ('', LinkData.merge),
      ]);
      expect(find.byKey(const Key('join-pending')), findsNothing);
      expect(find.text('Linked to ana@nu01.com.'), findsOneWidget);
    });

    testWidgets('a join left unfinished shows when the sheet opens', (
      tester,
    ) async {
      final (profiles, _) = await launch(
        tester,
        joining: const PendingJoin(profile: _joined, data: LinkData.prune),
      );

      expect(find.byKey(const Key('join-pending')), findsOneWidget);
      await tester.tap(find.byKey(const Key('finish-join')));
      await tester.pump();
      await settleStorage(tester);
      await tester.pumpAndSettle();
      expect(profiles.joined, [('', LinkData.prune)]);
      expect(find.byKey(const Key('join-pending')), findsNothing);
    });
  });
}
