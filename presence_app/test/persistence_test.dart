import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_shim.dart';

import 'package:presence_app/annotations.dart';
import 'package:presence_app/cameras/cameras.dart';
import 'package:presence_app/clips.dart';
import 'package:presence_app/config.dart';
import 'package:presence_app/cloud/cloud_sync.dart';
import 'package:presence_app/cloud/live_sync.dart';
import 'package:presence_app/events.dart';
import 'package:presence_app/identity/device_id.dart';
import 'package:presence_app/identity/device_os.dart';
import 'package:presence_app/location/device_location.dart';
import 'package:presence_app/main.dart';
import 'package:presence_app/auth/roles_service.dart';
import 'package:presence_app/settings.dart';
import 'package:presence_app/system_health.dart';
import 'package:presence_app/recognition/suggestion.dart';
import 'package:presence_app/storage/event_store.dart';

import 'fakes.dart';
import 'live_sync_test.dart' show FakeBroker, eventsTopic, messageOf;
import 'motion_test.dart' show frame;

import 'sealed.dart';

void main() {
  late IdbFactory storage;

  setUp(() => storage = newIdbFactoryMemory());

  // The clock the app sees; tests may move it.
  late DateTime clock;
  setUp(() => clock = DateTime(2026, 9, 25, 12));

  Future<void> launch(
    WidgetTester tester, {
    List<FakeCameraSource> cameras = const [],
    CloudBackend? cloud,
    LiveSync? live,
    FakeAuthService? auth,
    String profile = 'automatic_paranoid_axolotl',
    FakeRolesClient? roles,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PresenceApp(
        consentGiven: true,
        // A new key forces a fresh app, like a page reload.
        key: UniqueKey(),
        cameras: openFakes(cameras),
        storage: storage,
        mediaIo: fakeMediaIo,
        now: () => clock,
        auth: auth ?? FakeAuthService.signedIn(),
        rolesClient: (roles ?? FakeRolesClient())..profile = profile,
        cloud: cloud,
        live: live,
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pumpAndSettle();
  }

  /// Closes the app and opens it again on the same storage.
  Future<void> refresh(
    WidgetTester tester, {
    List<FakeCameraSource> cameras = const [],
  }) async {
    await tester.pumpWidget(const SizedBox());
    await settleStorage(tester);
    await launch(tester, cameras: cameras);
  }

  /// Runs a storage call to completion under fake time.
  Future<T> run<T>(WidgetTester tester, Future<T> future) async {
    var done = false;
    late T result;
    Object? error;
    future.then(
      (v) {
        result = v;
        done = true;
      },
      onError: (Object e) {
        error = e;
        done = true;
      },
    );
    for (var i = 0; i < 50 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (error != null) throw error!;
    expect(done, isTrue, reason: 'storage call timed out');
    return result;
  }

  Finder inEvents(Finder f) =>
      find.descendant(of: find.byKey(const Key('events-page')), matching: f);

  Future<void> pressClip(WidgetTester tester) => clipAndShowEvents(tester);

  // Grouped, a clip's card shows once per subject and tag on it.
  ClipRequested clipEvent(WidgetTester tester) =>
      tester.widget<ClipEventCard>(find.byType(ClipEventCard).first).event;

  // Fresh for each test: saving one lets go of its live URL.
  late ClipMedia past;
  late ClipMedia full;
  setUp(() {
    past = ClipMedia(
      url: 'blob:past',
      start: Duration(seconds: 2),
      end: Duration(seconds: 17),
    );
    full = ClipMedia(
      url: 'blob:full',
      start: Duration(seconds: 10),
      end: Duration(seconds: 40),
    );
  });

  testWidgets('events survive a refresh, newest first', (tester) async {
    await launch(tester);
    AppEventBusScope.of(tester.element(find.byType(Scaffold)))
        .publish(AppEvent(icon: Icons.circle, title: 'Door opened'));
    await tester.pumpAndSettle();
    await settleStorage(tester);

    await refresh(tester);
    await showEvents(tester);
    await revealSystemEvents(tester);

    expect(inEvents(find.text('Application started')), findsNWidgets(2));
    expect(inEvents(find.text('Door opened')), findsOneWidget);
    // The new launch's startup event is on top, above the restored history.
    final tops = [
      for (final e in find.byType(Text).evaluate())
        if (e.widget case Text(data: 'Application started' || 'Door opened'))
          (e.widget as Text).data,
    ];
    expect(tops, ['Application started', 'Door opened', 'Application started']);
  });

  testWidgets('events older than the History setting are deleted at launch '
      'and every 3 h', (tester) async {
    await launch(tester);
    final bus = AppEventBusScope.of(tester.element(find.byType(Scaffold)));
    for (final (title, age) in [
      ('Three weeks ago', const Duration(days: 21)),
      ('Ten days ago', const Duration(days: 10)),
    ]) {
      bus.publish(
        AppEvent(icon: Icons.circle, title: title, time: clock.subtract(age)),
      );
    }
    await tester.pumpAndSettle();
    await settleStorage(tester);

    // Kept two weeks by default: the three-week-old event goes at launch,
    // from storage too.
    await refresh(tester);
    await showEvents(tester);
    await revealSystemEvents(tester);
    expect(inEvents(find.text('Three weeks ago')), findsNothing);
    expect(inEvents(find.text('Ten days ago')), findsOneWidget);
    final store = await run(tester, EventStore.open(storage));
    final titles = [
      for (final e in await run(tester, store.allEvents())) e['title'],
    ];
    expect(titles, isNot(contains('Three weeks ago')));
    expect(titles, contains('Ten days ago'));
    // Not closed: in memory, it's the app's own database.

    // Five days on, the ten-day-old event is 15 days old: the next run, 3 h
    // after launch, deletes it while the app runs.
    clock = clock.add(const Duration(days: 5));
    await tester.pump(const Duration(hours: 3));
    await settleStorage(tester);
    await tester.pumpAndSettle();
    expect(inEvents(find.text('Ten days ago')), findsNothing);
  });

  testWidgets('a finished clip survives a refresh, with its video', (
    tester,
  ) async {
    final camera = FakeCameraSource('Front door');
    await launch(tester, cameras: [camera]);
    await pressClip(tester);
    camera.pastCompleters.single.complete(past);
    await settleStorage(tester);
    camera.fullCompleters.single.complete(full);
    await settleStorage(tester);

    await refresh(tester, cameras: [camera]);
    await showEvents(tester);

    expect(inEvents(find.text('Clip requested')), findsOneWidget);
    expect(inEvents(find.text('Front door')), findsOneWidget);
    expect(inEvents(find.text('15 s clip ready')), findsOneWidget);
    expect(inEvents(find.byKey(const Key('clip-thumbnail'))), findsOneWidget);

    final clip = clipEvent(tester).clip;
    expect(clip.full!.start, full.start);
    expect(clip.full!.end, full.end);
    // Stored recordings are loaded from IndexedDB when played.
    expect(await run(tester, clip.full!.resolveUrl()), 'restored:blob:full');
  });

  testWidgets('signed in, a finished clip and its events upload to the cloud', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    final camera = FakeCameraSource('Front door');
    await launch(tester, cameras: [camera], cloud: cloud);
    await pressClip(tester);
    camera.pastCompleters.single.complete(past);
    await settleStorage(tester);
    camera.fullCompleters.single.complete(full);
    await settleStorage(tester);
    await settleStorage(tester);

    final clipId = clipEvent(tester).clip.id;
    final prefix = 'us-east-1:identity';
    expect(cloud.tokens, isNotEmpty);
    // The full recording (its stored bytes), thumbnail and details.
    final video = cloud.uploads['$prefix/media/$clipId.webm'];
    expect(video, isNotNull);
    expect(String.fromCharCodes(opened(video!.bytes)), 'blob:full');
    expect(cloud.uploads, contains('$prefix/media/$clipId.jpg'));
    // The record, alone with other JSON in its day partition.
    final record = cloud.uploads.keys.singleWhere(
      (k) => k.endsWith('/$clipId.json'),
    );
    expect(record, matches(RegExp('^$prefix/clips/year=\\d{4}/day=\\d{3}/')));
    // Every event, the clip's included.
    final events = cloud.uploads.keys.where(
      (k) => k.startsWith('$prefix/events/'),
    );
    expect(events.length, greaterThanOrEqualTo(2));
  });

  testWidgets('events recorded signed out become the user\'s at sign-in', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    final auth = FakeAuthService();
    await launch(tester, cloud: cloud, auth: auth);
    final bus = AppEventBusScope.of(tester.element(find.byType(HomeScreen)));
    void record(String title) =>
        bus.publish(AppEvent(icon: Icons.videocam, title: title));

    // Three before signing in, two after: the user gets all five.
    for (final n in [1, 2, 3]) {
      record('Grab $n');
    }
    await settleStorage(tester);
    expect(cloud.uploads, isEmpty, reason: 'signed out: nothing syncs');
    await auth.signIn();
    await settleStorage(tester);
    for (final n in [4, 5]) {
      record('Grab $n');
    }
    await settleStorage(tester);
    await settleStorage(tester);

    const prefix = 'us-east-1:identity';
    final uploaded = [
      for (final MapEntry(:key, :value) in cloud.uploads.entries)
        if (key.startsWith('$prefix/events/'))
          (jsonDecode(utf8.decode(value.bytes)) as Map).cast<String, Object?>(),
    ];
    final grabs = uploaded
        .where((e) => '${e['title']}'.startsWith('Grab '))
        .toList();
    expect(grabs.map((e) => e['title']).toSet(), {
      for (final n in [1, 2, 3, 4, 5]) 'Grab $n',
    });
    // Every event is the user's, has the profile the auth API answered
    // with (those recorded signed out too), and was recorded on this
    // device.
    expect(uploaded.map((e) => e['userId']).toSet(), {'1'});
    expect(uploaded.map((e) => e['profileId']).toSet(), {
      'automatic_paranoid_axolotl',
    });
    final devices = uploaded.map((e) => e['deviceId']).toSet();
    expect(devices, hasLength(1));
    expect(devices.single, matches(DeviceId.pattern));
    // So are the stored ones, and the ones in the timeline.
    final store = await run(tester, EventStore.open(storage));
    final stored = await run(tester, store.allEvents());
    expect(stored.map(AppEvent.ownerOf).toSet(), {'1'});
    expect(stored.map(AppEvent.profileOf).toSet(), {
      'automatic_paranoid_axolotl',
    });
    expect(stored.map((e) => e['deviceId']).toSet(), devices);
    await showEvents(tester);
    final log = tester.widget<EventTimeline>(find.byType(EventTimeline)).log;
    expect(log.events.map((e) => e.userId).toSet(), {'1'});
    expect(log.events.map((e) => e.profileId).toSet(), {
      'automatic_paranoid_axolotl',
    });

    // Settings shows the device's ID.
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await scrollSettingsTo(tester, find.byKey(const Key('device-id')));
    expect(
      tester
          .widget<SelectableText>(
            find.byKey(const Key('device-id'), skipOffstage: false),
          )
          .data,
      devices.single,
    );
  });

  testWidgets('signed out, events have no profile and stay on the device '
      'until the next sign-in gives them its profile', (tester) async {
    final cloud = FakeCloudBackend();
    final auth = FakeAuthService.signedIn();
    await launch(tester, cloud: cloud, auth: auth);
    final bus = AppEventBusScope.of(tester.element(find.byType(HomeScreen)));
    void record(String title) =>
        bus.publish(AppEvent(icon: Icons.videocam, title: title));
    List<Map<String, Object?>> uploaded() => [
      for (final MapEntry(:key, :value) in cloud.uploads.entries)
        if (key.contains('/events/'))
          (jsonDecode(utf8.decode(value.bytes)) as Map).cast<String, Object?>(),
    ];
    Future<Map<String, Object?>> stored(String title) async {
      final store = await run(tester, EventStore.open(storage));
      final events = await run(tester, store.allEvents());
      return events.firstWhere((e) => e['title'] == title);
    }

    record('Signed in');
    await settleStorage(tester);
    await auth.signOut();
    await settleStorage(tester);
    record('Signed out');
    await settleStorage(tester);
    await settleStorage(tester);

    expect(
      AppEvent.profileOf(await stored('Signed in')),
      'automatic_paranoid_axolotl',
    );
    expect(AppEvent.profileOf(await stored('Signed out')), isNull);
    expect(
      uploaded().map((e) => e['title']),
      allOf(contains('Signed in'), isNot(contains('Signed out'))),
    );

    await auth.signIn();
    await settleStorage(tester);
    await settleStorage(tester);
    expect(
      AppEvent.profileOf(await stored('Signed out')),
      'automatic_paranoid_axolotl',
    );
    final signedOut = uploaded().firstWhere((e) => e['title'] == 'Signed out');
    expect(signedOut['profileId'], 'automatic_paranoid_axolotl');
    expect(signedOut['userId'], '1');
  });

  testWidgets('a sign-in takes no other profile\'s or user\'s events', (
    tester,
  ) async {
    final store = await run(tester, EventStore.open(storage));
    Future<void> put(String id, Map<String, Object?> owner) => run(
      tester,
      store.putEvent({
        'id': id,
        'type': AppEvent.genericType,
        'title': id,
        'time': clock.millisecondsSinceEpoch,
        ...owner,
      }),
    );
    await put('other-profile', {
      'userId': '2',
      'profileId': 'other_quiet_heron',
    });
    await put('other-user', {'userId': '2'});
    await put('anonymous', {'userId': AppEvent.anonymousUserId});
    await put('mine-before-profiles', {'userId': '1'});
    store.close();

    await launch(tester);
    final events = {
      for (final e in await run(
        tester,
        (await run(tester, EventStore.open(storage))).allEvents(),
      ))
        e['id']: e,
    };
    expect(AppEvent.profileOf(events['other-profile']!), 'other_quiet_heron');
    expect(AppEvent.profileOf(events['other-user']!), isNull);
    expect(events['other-user']!['userId'], '2');
    expect(
      AppEvent.profileOf(events['anonymous']!),
      'automatic_paranoid_axolotl',
    );
    expect(events['anonymous']!['userId'], '1');
    expect(
      AppEvent.profileOf(events['mine-before-profiles']!),
      'automatic_paranoid_axolotl',
    );
  });

  testWidgets('the device ID is made once and kept across refreshes', (
    tester,
  ) async {
    Future<String?> deviceId() async {
      final store = await run(tester, EventStore.open(storage));
      final events = await run(tester, store.allEvents());
      return events.first['deviceId'] as String?;
    }

    await launch(tester);
    final first = await deviceId();
    expect(first, matches(DeviceId.pattern));
    await refresh(tester);
    final store = await run(tester, EventStore.open(storage));
    final events = await run(tester, store.allEvents());
    // Two launches, one device.
    expect(
      events
          .where((e) => e['type'] == AppEvent.appStartedType)
          .map((e) => e['deviceId'])
          .toList(),
      [first, first],
    );
  });

  testWidgets("events record this device's OS, which syncs; a cloud "
      "event keeps its own, or none", (tester) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);
    AppEventBusScope.of(tester.element(find.byType(Scaffold)))
        .publish(AppEvent(icon: Icons.circle, title: 'Door opened'));
    await tester.pumpAndSettle();
    await settleStorage(tester);

    // Uploaded with this device's OS.
    final prefix = 'us-east-1:identity';
    final uploaded = [
      for (final MapEntry(:key, :value) in cloud.uploads.entries)
        if (key.startsWith('$prefix/events/'))
          jsonDecode(utf8.decode(value.bytes)) as Map<String, Object?>,
    ];
    expect(
      uploaded.singleWhere((r) => r['title'] == 'Door opened')['os'],
      DeviceOs.current,
    );

    // Another device's events: one from an Android phone, and an older one
    // saved before events had an OS.
    for (final (id, title, os) in [
      ('phone-event', 'From the phone', 'Android'),
      ('old-event', 'From the past', null),
    ]) {
      final record = <String, Object?>{
        'id': id,
        'type': AppEvent.genericType,
        'title': title,
        'time': clock.millisecondsSinceEpoch,
        'deviceId': 'brave_quiet_lamp',
        'userId': '1',
        'profileId': 'automatic_paranoid_axolotl',
        'os': ?os,
      };
      cloud.uploads['$prefix/${CloudSync.eventKey(record)}'] = (
        bytes: Uint8List.fromList(utf8.encode(jsonEncode(record))),
        contentType: 'application/json',
      );
    }
    clock = clock.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    await settleStorage(tester);
    await tester.pumpAndSettle();
    await showEvents(tester);
    await revealSystemEvents(tester);

    final log = [
      for (final e in find.byType(EventTimeline).evaluate())
        ...(e.widget as EventTimeline).log.events,
    ];
    expect(log.firstWhere((e) => e.id == 'phone-event').os, 'Android');
    expect(log.firstWhere((e) => e.id == 'old-event').os, isNull);
    expect(
      log.firstWhere((e) => e.title == 'Door opened').os,
      DeviceOs.current,
    );
    // On the card, the OS's icon: Android's, and the unknown one's.
    expect(
      find.descendant(
        of: find.byKey(const Key('event-device-phone-event')),
        matching: find.byIcon(Icons.android),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('event-device-old-event')),
        matching: find.byIcon(Icons.devices_other),
      ),
      findsOneWidget,
    );
  });

  testWidgets('every 15 s, events from another device join the timeline', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);
    await showEvents(tester);
    expect(find.text('From the phone'), findsNothing);

    // Another device of the same user uploads an event.
    final record = <String, Object?>{
      'id': 'phone-event',
      'type': AppEvent.genericType,
      'title': 'From the phone',
      'time': clock.millisecondsSinceEpoch,
      'userId': '1',
    };
    cloud.uploads['us-east-1:identity/${CloudSync.eventKey(record)}'] = (
      bytes: Uint8List.fromList(utf8.encode(jsonEncode(record))),
      contentType: 'application/json',
    );

    // The next periodic pass brings it down, with no restart.
    clock = clock.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 15));
    await settleStorage(tester);
    await tester.pumpAndSettle();
    await showEvents(tester);
    await revealSystemEvents(tester);
    expect(find.text('From the phone'), findsOneWidget);
  });

  testWidgets('live sync follows the roles: admins always connected, '
      'members as set but at most every 30 s; the setting is kept', (
    tester,
  ) async {
    final broker = FakeBroker();
    final live = LiveSync(
      endpoint: 'abc-ats.iot.us-east-1.amazonaws.com',
      region: 'us-east-1',
      connect: broker.connect,
    );
    final auth = FakeAuthService.signedIn();
    final roles = FakeRolesClient(const [userRole, adminRole, premiumRole]);
    await launch(
      tester,
      cloud: FakeCloudBackend(),
      live: live,
      auth: auth,
      roles: roles,
    );
    // An admin: always connected, though set to every minute (the
    // default), and so shown connected.
    expect(live.config, LiveConfig.always);
    expect(live.state, LiveSyncState.connected);
    expect(broker.persistent.last, isFalse);
    expect(SystemHealth.liveStatusOf(live).$1, '✅');
    expect(SystemHealth.liveStatusOf(live).$2, startsWith('Live: connected'));

    // No longer an admin (signed in again with fewer roles): their own
    // setting again, every minute, on a schedule.
    await auth.signOut();
    await tester.pumpAndSettle();
    roles.roles = const [userRole, premiumRole];
    await auth.signIn();
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pumpAndSettle();
    expect(live.config, const LiveConfig());
    expect(broker.persistent.last, isTrue);

    // A member set to Always connects every 30 s instead; the setting
    // stays Always.
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    final config = tester
        .widget<SettingsView>(find.byType(SettingsView))
        .config;
    config.update((x) => x.copyWith(live: LiveConfig.always));
    await tester.pumpAndSettle();
    expect(live.config, const LiveConfig(every: Duration(seconds: 30)));
    expect(config.live, LiveConfig.always);

    // An admin again: always connected.
    await auth.signOut();
    await tester.pumpAndSettle();
    roles.roles = const [userRole, adminRole, premiumRole];
    await auth.signIn();
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pumpAndSettle();
    expect(live.config, LiveConfig.always);
    expect(live.state, LiveSyncState.connected);
    live.stop();
  });

  testWidgets('an event another device publishes shows at once; its clip '
      'and thumbnail follow from the cloud', (tester) async {
    final cloud = FakeCloudBackend();
    final broker = FakeBroker();
    final live = LiveSync(
      endpoint: 'abc-ats.iot.us-east-1.amazonaws.com',
      region: 'us-east-1',
      connect: broker.connect,
    );
    // Connect to live sync: Always (the default connects every minute).
    final seed = await run(tester, EventStore.open(storage));
    await run(
      tester,
      seed.putSettings(
        'config',
        const PresenceConfig(live: LiveConfig.always).toJson(),
      ),
    );
    seed.close();
    // An admin's: members connect at most every 30 s.
    await launch(
      tester,
      cloud: cloud,
      live: live,
      roles: FakeRolesClient(const [userRole, adminRole, premiumRole]),
    );
    await settleStorage(tester);
    await tester.pumpAndSettle();
    expect(live.config, LiveConfig.always);
    expect(live.state, LiveSyncState.connected);
    await showEvents(tester);
    expect(inEvents(find.text('Garage')), findsNothing);

    // Another device starts a clip: its event arrives over MQTT, with an
    // inline thumbnail that is dropped (media only come from the cloud).
    final time = clock.millisecondsSinceEpoch;
    final event = <String, Object?>{
      'id': 'live-event',
      'type': ClipRequested.clipRequestedType,
      'title': 'Clip requested',
      'detail': 'Garage',
      'time': time,
      'cameraId': 'garage-cam',
      'deviceId': 'other_device_one',
      'clipId': 'live-clip',
      'clipState': 'partial',
      'trigger': 'manual',
    };
    broker.last.deliver(
      eventsTopic,
      messageOf({...event, 'thumbnail': List.filled(64, 1)}),
    );
    await tester.pump();
    await settleStorage(tester);
    await tester.pumpAndSettle();

    // In the event log at once, before any listing of the bucket.
    expect(inEvents(find.text('Garage')), findsOneWidget);
    expect(clipEvent(tester).clip.awaitingRemote, isTrue);
    expect(clipEvent(tester).clip.thumbnail, isNull);
    expect(inEvents(find.text('Recording on another device…')), findsOneWidget);

    // It completes there: the clip goes up, then its event is published
    // again; the clip comes down with its thumbnail.
    Uint8List json(Map<String, Object?> m) =>
        Uint8List.fromList(utf8.encode(jsonEncode(m)));
    const prefix = 'us-east-1:identity';
    cloud.uploads['$prefix/${CloudSync.clipRecordKey('live-clip', time)}'] = (
      bytes: json({
        'id': 'live-clip',
        'eventId': 'live-event',
        'cameraId': 'garage-cam',
        'cameraLabel': 'Garage',
        'requestedAt': time,
        'beforeMs': 15000,
        'afterMs': 15000,
        'supported': true,
        'state': 'complete',
        'full': {
          'mediaId': 'live-clip-full',
          'startMs': 0,
          'endMs': 30000,
          'mimeType': 'video/webm',
        },
      }),
      contentType: 'application/json',
    );
    cloud.uploads['$prefix/media/live-clip.jpg'] = (
      bytes: sealed(onePixelPng),
      contentType: CloudSync.sealedType,
    );
    cloud.uploads['$prefix/media/live-clip.webm'] = (
      bytes: sealed('live-video'.codeUnits),
      contentType: CloudSync.sealedType,
    );
    broker.last.deliver(
      eventsTopic,
      messageOf({...event, 'clipState': 'complete'}),
    );
    await tester.pump();
    await settleStorage(tester);
    await settleStorage(tester);
    await tester.pumpAndSettle();

    final shown = clipEvent(tester).clip;
    expect(shown.awaitingRemote, isFalse);
    expect(shown.id, 'live-clip');
    expect(opened(shown.thumbnail!), onePixelPng);
    expect(inEvents(find.text('Garage')), findsOneWidget);
  });

  testWidgets('after sign-in, clips from the cloud join the history', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    const prefix = 'us-east-1:identity';
    Uint8List json(Map<String, Object?> m) =>
        Uint8List.fromList(utf8.encode(jsonEncode(m)));
    final requested = DateTime(2026, 9, 24, 8).millisecondsSinceEpoch;
    cloud.uploads['$prefix/${CloudSync.clipRecordKey('remote-clip', requested)}'] =
        (
          bytes: json({
            'id': 'remote-clip',
            'eventId': 'remote-event',
            'cameraId': 'garage-cam',
            'cameraLabel': 'Garage',
            'requestedAt': requested,
            'beforeMs': 15000,
            'afterMs': 15000,
            'supported': true,
            'state': 'complete',
            'full': {
              'mediaId': 'remote-clip-full',
              'startMs': 0,
              'endMs': 30000,
              'mimeType': 'video/webm',
            },
          }),
          contentType: 'application/json',
        );
    cloud.uploads['$prefix/media/remote-clip.webm'] = (
      bytes: sealed('remote-video'.codeUnits),
      contentType: CloudSync.sealedType,
    );
    cloud.uploads['$prefix/events/remote-event.json'] = (
      bytes: json({
        'id': 'remote-event',
        'type': ClipRequested.clipRequestedType,
        'title': 'Clip requested',
        'time': requested,
        'cameraId': 'garage-cam',
        'clipId': 'remote-clip',
        'clipState': 'complete',
        'trigger': 'manual',
        // A camera a streamer fetches clips from: its name, and when the
        // streamer stored it.
        'cameraName': 'Garage',
        'storedAt': requested + 60000,
      }),
      contentType: 'application/json',
    );

    await launch(tester, cloud: cloud);
    await settleStorage(tester);
    await settleStorage(tester);
    await tester.pumpAndSettle();
    await showEvents(tester);

    expect(inEvents(find.text('Garage')), findsOneWidget);
    expect(clipEvent(tester).cameraName, 'Garage');
    expect(
      clipEvent(tester).storedAt,
      DateTime.fromMillisecondsSinceEpoch(requested + 60000),
    );
    expect(inEvents(find.textContaining('Garage | ')), findsOneWidget);
    // The downloaded recording plays from local storage.
    final restored = clipEvent(tester).clip;
    expect(restored.id, 'remote-clip');
    expect(
      await run(tester, restored.full!.resolveUrl()),
      'restored:remote-video',
    );
  });

  testWidgets("a cloud clip whose recording isn't here yet downloads it when "
      'played', (tester) async {
    final cloud = FakeCloudBackend();
    const prefix = 'us-east-1:identity';
    Uint8List json(Map<String, Object?> m) =>
        Uint8List.fromList(utf8.encode(jsonEncode(m)));
    final requested = DateTime(2026, 9, 24, 8).millisecondsSinceEpoch;
    cloud.uploads['$prefix/${CloudSync.clipRecordKey('remote-clip', requested)}'] =
        (
          bytes: json({
            'id': 'remote-clip',
            'eventId': 'remote-event',
            'cameraId': 'garage-cam',
            'cameraLabel': 'Garage',
            'requestedAt': requested,
            'beforeMs': 15000,
            'afterMs': 15000,
            'supported': true,
            'state': 'complete',
            'full': {
              'mediaId': 'remote-clip-full',
              'startMs': 0,
              'endMs': 30000,
              'mimeType': 'video/webm',
            },
          }),
          contentType: 'application/json',
        );
    cloud.uploads['$prefix/media/remote-clip.webm'] = (
      bytes: sealed('remote-video'.codeUnits),
      contentType: CloudSync.sealedType,
    );
    cloud.uploads['$prefix/events/remote-event.json'] = (
      bytes: json({
        'id': 'remote-event',
        'type': ClipRequested.clipRequestedType,
        'title': 'Clip requested',
        'time': requested,
        'cameraId': 'garage-cam',
        'clipId': 'remote-clip',
        'clipState': 'complete',
        'trigger': 'manual',
      }),
      contentType: 'application/json',
    );
    // The background download fails (as if offline then).
    cloud.failGets.add('media/remote-clip.webm');

    await launch(tester, cloud: cloud);
    await settleStorage(tester);
    await settleStorage(tester);
    await tester.pumpAndSettle();
    await showEvents(tester);

    // The clip shows all the same.
    expect(inEvents(find.text('Garage')), findsOneWidget);
    final restored = clipEvent(tester).clip;
    expect(restored.id, 'remote-clip');

    // Played: downloaded from the cloud, then played from storage.
    cloud.failGets.clear();
    expect(
      await run(tester, restored.full!.resolveUrl()),
      'restored:remote-video',
    );
    final store = await run(tester, EventStore.open(storage));
    expect(
      opened((await run(tester, store.getMedia('remote-clip-full')))!),
      'remote-video'.codeUnits,
    );
  });

  testWidgets('a cloud clip whose recording is archived (in cold storage) '
      'says so when played, without renewing the credentials', (tester) async {
    final cloud = FakeCloudBackend();
    const prefix = 'us-east-1:identity';
    Uint8List json(Map<String, Object?> m) =>
        Uint8List.fromList(utf8.encode(jsonEncode(m)));
    final requested = DateTime(2026, 9, 24, 8).millisecondsSinceEpoch;
    cloud.uploads['$prefix/${CloudSync.clipRecordKey('remote-clip', requested)}'] =
        (
          bytes: json({
            'id': 'remote-clip',
            'eventId': 'remote-event',
            'cameraId': 'garage-cam',
            'cameraLabel': 'Garage',
            'requestedAt': requested,
            'beforeMs': 15000,
            'afterMs': 15000,
            'supported': true,
            'state': 'complete',
            'full': {
              'mediaId': 'remote-clip-full',
              'startMs': 0,
              'endMs': 30000,
              'mimeType': 'video/webm',
            },
          }),
          contentType: 'application/json',
        );
    cloud.uploads['$prefix/media/remote-clip.webm'] = (
      bytes: sealed('remote-video'.codeUnits),
      contentType: CloudSync.sealedType,
    );
    cloud.uploads['$prefix/events/remote-event.json'] = (
      bytes: json({
        'id': 'remote-event',
        'type': ClipRequested.clipRequestedType,
        'title': 'Clip requested',
        'time': requested,
        'cameraId': 'garage-cam',
        'clipId': 'remote-clip',
        'clipState': 'complete',
        'trigger': 'manual',
      }),
      contentType: 'application/json',
    );
    // Moved to S3 Glacier Deep Archive: a GET answers 403
    // InvalidObjectState.
    cloud.archived.add('media/remote-clip.webm');

    await launch(tester, cloud: cloud);
    await settleStorage(tester);
    await settleStorage(tester);
    await tester.pumpAndSettle();
    await showEvents(tester);
    expect(inEvents(find.text('Garage')), findsOneWidget);
    final resets = cloud.resets;

    // Played: the player says it's archived, not that it couldn't load.
    await tester.tap(inEvents(find.byKey(const Key('clip-play'))));
    for (var i = 0; i < 5; i++) {
      await settleStorage(tester);
      await tester.pump();
    }
    expect(find.byKey(const Key('clip-archived')), findsOneWidget);
    expect(
      find.text('Archived: this video is in cold storage'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('clip-load-failed')), findsNothing);
    expect(find.byKey(const Key('clip-loading')), findsNothing);
    expect(cloud.resets, resets);
    expect(cloud.downloads.where((k) => k == 'media/remote-clip.webm'), [
      'media/remote-clip.webm',
    ]);

    // Loading it again says the same, without asking S3 again.
    final restored = clipEvent(tester).clip;
    Object? error;
    try {
      await run(tester, restored.full!.acquireUrl());
    } catch (e) {
      error = e;
    }
    expect(error, isA<RecordingArchived>());
    expect(cloud.downloads.where((k) => k == 'media/remote-clip.webm'), [
      'media/remote-clip.webm',
    ]);
    expect(cloud.resets, resets);
  });

  testWidgets('a tag removed on another device goes at the next sync', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    const prefix = 'us-east-1:identity';
    Uint8List json(Map<String, Object?> m) =>
        Uint8List.fromList(utf8.encode(jsonEncode(m)));
    final time = clock.subtract(const Duration(hours: 1));
    final event = {
      'id': 'remote-event',
      'type': ClipRequested.clipRequestedType,
      'title': 'Clip requested',
      'time': time.millisecondsSinceEpoch,
      'cameraId': 'garage-cam',
      'clipId': 'remote-clip',
      'clipState': 'complete',
      'trigger': 'manual',
      'annotations': [
        {'id': 'a1', 'name': 'Rex', 'x': 0.2, 'y': 0.5, 'frameId': 'f1'},
        {'id': 'a2', 'name': 'Ana', 'x': 0.7, 'y': 0.5, 'frameId': 'f1'},
      ],
      'objectTags': [
        {'label': 'cat', 'ms': 0, 'score': 0.9},
      ],
    };
    final key = '$prefix/${CloudSync.eventKey(event)}';
    cloud.uploads[key] = (bytes: json(event), contentType: 'application/json');
    cloud.uploads['$prefix/${CloudSync.clipRecordKey('remote-clip', time.millisecondsSinceEpoch)}'] =
        (
          bytes: json({
            'id': 'remote-clip',
            'eventId': 'remote-event',
            'cameraId': 'garage-cam',
            'cameraLabel': 'Garage',
            'requestedAt': time.millisecondsSinceEpoch,
            'beforeMs': 15000,
            'afterMs': 15000,
            'supported': true,
            'state': 'complete',
          }),
          contentType: 'application/json',
        );
    cloud.uploads['$prefix/${CloudSync.frameKeyOf('remote-clip', 'f1')}'] = (
      bytes: sealed(onePixelPng),
      contentType: CloudSync.sealedType,
    );

    await launch(tester, cloud: cloud);
    await settleStorage(tester);
    await settleStorage(tester);
    await tester.pumpAndSettle();
    await showEvents(tester);
    await ungroupEvents(tester);
    expect(
      inEvents(find.byKey(const Key('event-subject-rex'))),
      findsOneWidget,
    );
    expect(
      inEvents(find.byKey(const Key('event-subject-ana'))),
      findsOneWidget,
    );
    expect(inEvents(find.byKey(const Key('clip-object-cat'))), findsOneWidget);

    // On the other device: Rex and the cat removed.
    final changed = {
      ...event,
      'annotations': [(event['annotations']! as List)[1]],
      'objectTags': <Object?>[],
    };
    cloud.uploads[key] = (
      bytes: json(changed),
      contentType: 'application/json',
    );

    // The next periodic pass (every 15 s).
    await tester.pump(const Duration(seconds: 16));
    await settleStorage(tester);
    await settleStorage(tester);
    await tester.pumpAndSettle();
    expect(inEvents(find.byKey(const Key('event-subject-rex'))), findsNothing);
    expect(
      inEvents(find.byKey(const Key('event-subject-ana'))),
      findsOneWidget,
    );
    expect(inEvents(find.byKey(const Key('clip-object-cat'))), findsNothing);
    expect(find.byKey(const Key('subjects-label-rex')), findsNothing);
    final tags = clipEvent(tester).annotations;
    expect(tags.tags.map((a) => a.name), ['Ana']);
    expect(tags.frames.keys, ['f1'], reason: 'the frame Ana is on stays');

    // Not uploaded back over the other device's version.
    await tester.pump(const Duration(seconds: 16));
    await settleStorage(tester);
    expect(cloud.uploads[key]!.bytes, json(changed));

    // Saved: still gone after a restart.
    await refresh(tester);
    await showEvents(tester);
    expect(inEvents(find.byKey(const Key('event-subject-rex'))), findsNothing);
    expect(
      inEvents(find.byKey(const Key('event-subject-ana'))),
      findsOneWidget,
    );
  });

  testWidgets(
    'tags: a clicked frame, positions and names saved with the event',
    (tester) async {
      ClipPlayerController.debugCaptureOverride = () async => CapturedFrame(
        jpeg: onePixelPng,
        position: const Duration(milliseconds: 7400),
      );
      addTearDown(() => ClipPlayerController.debugCaptureOverride = null);
      final camera = FakeCameraSource('Front door');
      await launch(tester, cameras: [camera]);
      await pressClip(tester);
      camera.pastCompleters.single.complete(past);
      await settleStorage(tester);
      camera.fullCompleters.single.complete(full);
      await settleStorage(tester);

      await tester.tap(inEvents(find.byKey(const Key('clip-play'))));
      await tester.pumpAndSettle();
      expect(find.textContaining('No subjects yet'), findsOneWidget);

      // Grab the frame, then click two people on it.
      await tester.tap(find.byKey(const Key('tag-frame')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('frame-tagger')), findsOneWidget);
      expect(find.textContaining('0:07.4'), findsOneWidget);
      Future<void> clickAndName(String name, double fx, double fy) async {
        await tester.ensureVisible(find.byKey(const Key('tag-surface')));
        await tester.pumpAndSettle();
        final surface = tester.getRect(find.byKey(const Key('tag-surface')));
        await tester.tapAt(
          surface.topLeft + Offset(surface.width * fx, surface.height * fy),
        );
        await tester.pumpAndSettle();
        // The spot's ring, and the name typed under the frame: no dialog.
        expect(find.byKey(const Key('tag-spot')), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        await tester.enterText(find.byKey(const Key('subject-name')), name);
        await tester.ensureVisible(find.byKey(const Key('subject-name-add')));
        await tester.tap(find.byKey(const Key('subject-name-add')));
        await tester.pumpAndSettle();
      }

      await clickAndName('Rex', 0.25, 0.5);
      await clickAndName('Ana', 0.75, 0.4);
      // Or just the name, for the frame: at its middle.
      await tester.enterText(find.byKey(const Key('subject-name')), 'Bo');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('done-tagging')));
      await tester.tap(find.byKey(const Key('done-tagging')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Rex'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Ana'), findsOneWidget);

      final tags = clipEvent(tester).annotations;
      expect(tags.items.map((a) => a.name), ['Rex', 'Ana', 'Bo']);
      expect((tags.items.last.x, tags.items.last.y), (0.5, 0.5));
      clipEvent(tester).annotations.remove(tags.items.last.id);
      final frameId = tags.items.first.frameId!;
      expect(tags.items.every((a) => a.frameId == frameId), isTrue);
      expect(tags.items.first.frameMs, 7400);
      expect(tags.items.first.x, closeTo(0.25, 0.01));
      expect(tags.items.first.y, closeTo(0.5, 0.01));
      await settleStorage(tester);

      // Saved with the event: the frame image, positions and names come back.
      await refresh(tester, cameras: [camera]);
      await showEvents(tester);
      final restored = clipEvent(tester).annotations;
      expect(restored.items.map((a) => (a.name, a.frameId, a.frameMs)), [
        ('Rex', frameId, 7400),
        ('Ana', frameId, 7400),
      ]);
      expect(restored.items.last.x, closeTo(0.75, 0.01));
      expect(opened(restored.frames[frameId]!.sealed), onePixelPng);
      final eventId = clipEvent(tester).id;
      final record = await run(
        tester,
        storage.open(EventStore.dbName).then((db) async {
          final txn = db.transaction(EventStore.events, idbModeReadOnly);
          final value = await txn
              .objectStore(EventStore.events)
              .getObject(eventId);
          await txn.completed;
          db.close();
          return value as Map;
        }),
      );
      expect((record['annotations'] as List).map((a) => (a as Map)['name']), [
        'Rex',
        'Ana',
      ]);
      expect((record['frames'] as Map).keys, [frameId]);

      // The frame reopens for more tags; removing the last tag drops it.
      await ungroupEvents(tester);
      await tester.tap(inEvents(find.byKey(const Key('clip-play'))));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(Key('frame-$frameId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('frame-$frameId')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('frame-tagger')), findsOneWidget);
      for (final name in ['Rex', 'Ana']) {
        await tester.ensureVisible(find.widgetWithText(InputChip, name));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.widgetWithText(InputChip, name),
            matching: find.byTooltip('Remove subject'),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(clipEvent(tester).annotations.isEmpty, isTrue);
      expect(clipEvent(tester).annotations.frames, isEmpty);
    },
  );

  testWidgets('tags: clicking the video tags that frame at the spot', (
    tester,
  ) async {
    ClipPlayerController.debugCaptureOverride = () async => CapturedFrame(
      jpeg: onePixelPng,
      position: const Duration(milliseconds: 3200),
    );
    addTearDown(() => ClipPlayerController.debugCaptureOverride = null);
    final camera = FakeCameraSource('Front door');
    await launch(tester, cameras: [camera]);
    await pressClip(tester);
    camera.pastCompleters.single.complete(past);
    await settleStorage(tester);
    camera.fullCompleters.single.complete(full);
    await settleStorage(tester);

    await tester.tap(inEvents(find.byKey(const Key('clip-play'))));
    await tester.pumpAndSettle();
    final player = tester
        .widget<ClipPlayerView>(find.byType(ClipPlayerView))
        .controller!;

    // A click left unnamed tags nothing: Done, back to the video.
    player.pictureTapped(const Offset(0.5, 0.5));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frame-tagger')), findsOneWidget);
    expect(find.byKey(const Key('tag-spot')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('done-tagging')));
    await tester.tap(find.byKey(const Key('done-tagging')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frame-tagger')), findsNothing);
    expect(clipEvent(tester).annotations.isEmpty, isTrue);

    // A named click: the frame stays over the player, tagged there.
    player.pictureTapped(const Offset(0.3, 0.6));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('subject-name')), 'Rex');
    await tester.ensureVisible(find.byKey(const Key('subject-name-add')));
    await tester.tap(find.byKey(const Key('subject-name-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frame-tagger')), findsOneWidget);
    final tagger = tester.getRect(find.byKey(const Key('frame-tagger')));
    final video = tester.getRect(
      find.byType(ClipPlayerView, skipOffstage: false),
    );
    expect(video.contains(tagger.center), isTrue);
    final rex = clipEvent(tester).annotations.items.single;
    expect((rex.name, rex.x, rex.y, rex.frameMs), ('Rex', 0.3, 0.6, 3200));
    expect(clipEvent(tester).annotations.frames.keys, [rex.frameId]);
  });

  testWidgets('the before-only file is deleted once the full clip is saved', (
    tester,
  ) async {
    final camera = FakeCameraSource('Front door');
    await launch(tester, cameras: [camera]);
    await pressClip(tester);

    camera.pastCompleters.single.complete(past);
    await settleStorage(tester);
    final store = await run(tester, EventStore.open(storage));
    final clipId = clipEvent(tester).clip.id;
    expect(await run(tester, store.mediaIds()), ['$clipId-past']);

    camera.fullCompleters.single.complete(full);
    await settleStorage(tester);
    expect(await run(tester, store.mediaIds()), ['$clipId-full']);
    store.close();
  });

  testWidgets('a clip cut short by a refresh keeps its before part', (
    tester,
  ) async {
    final camera = FakeCameraSource('Front door');
    await launch(tester, cameras: [camera]);
    await pressClip(tester);
    camera.pastCompleters.single.complete(past);
    await settleStorage(tester);

    // Reload during the "after" part.
    await refresh(tester, cameras: [camera]);
    await showEvents(tester);

    expect(
      inEvents(
        find.text(
          'Previous 5 s only: the app closed before the next 10 s '
          'were recorded',
        ),
      ),
      findsOneWidget,
    );
    final clip = clipEvent(tester).clip;
    expect(clip.playable, isTrue);
    expect(await run(tester, clip.past!.resolveUrl()), 'restored:blob:past');
  });

  testWidgets('events reference their clips and cameras', (tester) async {
    final camera = FakeCameraSource('Front door', id: 'device-123');
    await launch(tester, cameras: [camera]);
    await pressClip(tester);
    camera.pastCompleters.single.complete(past);
    camera.fullCompleters.single.complete(full);
    await settleStorage(tester);

    final store = await run(tester, EventStore.open(storage));
    final events = await run(tester, store.allEvents());
    final clips = await run(tester, store.allClips());
    final cameras = await run(tester, store.allCameras());
    store.close();

    final clipEventRecord = events.singleWhere(
      (e) => e['type'] == ClipRequested.clipRequestedType,
    );
    final clipRecord = clips.single;
    expect(clipEventRecord['cameraId'], 'device-123');
    expect(clipEventRecord['clipId'], clipRecord['id']);
    expect(clipRecord['eventId'], clipEventRecord['id']);
    expect(clipRecord['cameraId'], 'device-123');
    expect(clipRecord['state'], 'complete');
    // The stored event was updated once the full clip arrived.
    expect(clipEventRecord['clipState'], 'complete');
    expect(cameras.single['id'], 'device-123');
    expect(cameras.single['label'], 'Front door');
  });

  /// The settings records in the cloud, by key.
  Map<String, Map<String, Object?>> cloudSettings(FakeCloudBackend cloud) => {
    for (final MapEntry(:key, :value) in cloud.uploads.entries)
      if (RegExp(r'/devices/[^/]+/settings\.json$').hasMatch(key))
        key: (jsonDecode(utf8.decode(value.bytes)) as Map)
            .cast<String, Object?>(),
  };

  void putCloudSettings(
    FakeCloudBackend cloud,
    String key,
    Map<String, Object?> record,
  ) => cloud.uploads[key] = (
    bytes: Uint8List.fromList(utf8.encode(jsonEncode(record))),
    contentType: 'application/json',
  );

  Future<String> settingsLabel(WidgetTester tester, String text) async {
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    expect(find.text(text), findsOneWidget);
    return text;
  }

  testWidgets("signed in, this device's settings go to the cloud", (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);

    // No settings anywhere: the defaults, uploaded under the device ID.
    final saved = cloudSettings(cloud);
    expect(saved, hasLength(1));
    final MapEntry(:key, :value) = saved.entries.single;
    final deviceId = value['deviceId']! as String;
    expect(key, 'us-east-1:identity/devices/$deviceId/settings.json');
    expect(value['updatedAt'], 0);
    expect(value['config'], const PresenceConfig().toJson());

    // A change goes up, with when it was made.
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    // Under the location map, which spans the width.
    await scrollSettingsTo(tester, find.byKey(const Key('motion-switch')));
    await tester.tap(find.byKey(const Key('motion-switch')));
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pump(const Duration(seconds: 1));
    await settleStorage(tester);
    final changed = cloudSettings(cloud)[key]!;
    expect(changed['updatedAt'], clock.millisecondsSinceEpoch);
    expect(
      (changed['config']! as Map)['motion'],
      containsPair('enabled', false),
    );
  });

  testWidgets('at start, newer settings in the cloud win; older ones lose', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);
    final key = cloudSettings(cloud).keys.single;
    final deviceId = cloudSettings(cloud)[key]!['deviceId'];
    await tester.pumpWidget(const SizedBox());
    await settleStorage(tester);

    // Changed elsewhere, later (another install of this device's storage).
    final later = clock.add(const Duration(hours: 1)).millisecondsSinceEpoch;
    putCloudSettings(cloud, key, {
      'deviceId': deviceId,
      'updatedAt': later,
      'config': const PresenceConfig(camera: CameraConfig(brightness: -2))
          .toJson(),
    });
    await launch(tester, cloud: cloud);
    await settingsLabel(tester, '-2.0 EV');

    // Kept on the device: no cloud needed from then on.
    await refresh(tester);
    await settingsLabel(tester, '-2.0 EV');
    await tester.pumpWidget(const SizedBox());
    await settleStorage(tester);

    // An older record in the cloud doesn't undo it, and is replaced.
    putCloudSettings(cloud, key, {
      'deviceId': deviceId,
      'updatedAt': 1,
      'config': const PresenceConfig(camera: CameraConfig(brightness: 2))
          .toJson(),
    });
    await launch(tester, cloud: cloud);
    await settingsLabel(tester, '-2.0 EV');
    expect(cloudSettings(cloud)[key]!['updatedAt'], later);
  });

  testWidgets("a sign-in to another profile restores that profile's "
      'settings for this device, with the location set on the map', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);
    final key = cloudSettings(cloud).keys.single;
    final deviceId = cloudSettings(cloud)[key]!['deviceId'];
    expect(
      cloudSettings(cloud)[key]!['profileId'],
      'automatic_paranoid_axolotl',
    );
    // Changed here, so the local settings are newer than the cloud's below.
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await scrollSettingsTo(tester, find.byKey(const Key('motion-switch')));
    await tester.tap(find.byKey(const Key('motion-switch')));
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pumpWidget(const SizedBox());
    await settleStorage(tester);

    // What the other profile last had on this device.
    final onMap = {
      'lat': 40.7,
      'lng': -74.0,
      'accuracy': null,
      'source': 'map',
      'time': 1,
    };
    putCloudSettings(cloud, key, {
      'deviceId': deviceId,
      'profileId': 'huge_wavy_darter',
      'updatedAt': 1,
      'config': const PresenceConfig(camera: CameraConfig(brightness: -2))
          .toJson(),
      'location': onMap,
    });
    await launch(tester, cloud: cloud, profile: 'huge_wavy_darter');
    await settingsLabel(tester, '-2.0 EV');
    expect(find.text('Set on the map'), findsOneWidget);
    final store = await run(tester, EventStore.open(storage));
    expect(
      DeviceLocation.fromJson(await run(tester, store.getSettings('location'))),
      DeviceLocation.fromJson(onMap),
    );
    final saved = await run(tester, store.getSettings('config'));
    store.close();
    expect(saved!['profileId'], 'huge_wavy_darter');
    expect((saved['motion']! as Map)['enabled'], isTrue);
    expect(cloudSettings(cloud)[key]!['updatedAt'], 1);
  });

  testWidgets('setting the location on the map changes the settings', (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);
    final key = cloudSettings(cloud).keys.single;
    expect(cloudSettings(cloud)[key]!['location'], isNull);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('location-map')),
      const Offset(-150, 100),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Set on the map'), findsOneWidget);
    await settleStorage(tester);
    await tester.pump(const Duration(seconds: 1));
    await settleStorage(tester);
    final record = cloudSettings(cloud)[key]!;
    expect(record['updatedAt'], clock.millisecondsSinceEpoch);
    expect(record['location'], containsPair('source', 'map'));
  });

  testWidgets("pinning and unpinning sync with this device's settings", (
    tester,
  ) async {
    final cloud = FakeCloudBackend();
    await launch(tester, cloud: cloud);
    final key = cloudSettings(cloud).keys.single;
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('location-map')),
      const Offset(-150, 100),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('location-pin')));
    await tester.tap(find.byKey(const Key('location-pin')));
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pump(const Duration(seconds: 1));
    await settleStorage(tester);
    expect(
      cloudSettings(cloud)[key]!['location'],
      containsPair('pinned', true),
    );

    await tester.ensureVisible(find.byKey(const Key('location-unpin')));
    await tester.tap(find.byKey(const Key('location-unpin')));
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pump(const Duration(seconds: 1));
    await settleStorage(tester);
    expect(cloudSettings(cloud)[key]!['location'], isNull);
  });

  testWidgets('motion settings survive a refresh', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    Finder slider(String key) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(Slider),
    );
    await scrollSettingsTo(
      tester,
      find.byKey(const Key('motion-cooldown-slider')),
    );
    await tester.drag(slider('motion-threshold-slider'), const Offset(1000, 0));
    await tester.drag(slider('motion-cooldown-slider'), const Offset(-1000, 0));
    await tester.pumpAndSettle();
    // Back up to the switch, above the sliders.
    await tester.scrollUntilVisible(
      find.byKey(const Key('motion-switch')),
      -200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('settings-page')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('motion-switch')));
    await tester.pumpAndSettle();
    await settleStorage(tester);

    await refresh(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await scrollSettingsTo(tester, find.byKey(const Key('motion-switch')));
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('motion-switch')))
          .value,
      isFalse,
    );
    await scrollSettingsTo(
      tester,
      find.byKey(const Key('motion-cooldown-slider')),
    );
    expect(find.text('50 % of the picture'), findsOneWidget);
    expect(find.text('1 min'), findsOneWidget);
  });

  testWidgets('brightness survives a refresh', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.descendant(
        of: find.byKey(const Key('brightness-slider')),
        matching: find.byType(Slider),
      ),
      const Offset(-1000, 0),
    );
    await tester.pumpAndSettle();
    await settleStorage(tester);

    await refresh(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    expect(find.text('-2.0 EV'), findsOneWidget);
  });

  testWidgets('settings saved before the config object still load', (
    tester,
  ) async {
    // What older versions stored: one flat "clip" record.
    final store = await run(tester, EventStore.open(storage));
    await run(
      tester,
      store.putSettings('clip', {
        'beforeMs': 30000,
        'afterMs': 10000,
        'brightnessEv': -0.5,
        'motionEnabled': false,
        'motionThreshold': 22,
        'motionCooldownMs': 720000,
      }),
    );
    store.close();

    await launch(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();

    await scrollSettingsTo(tester, find.text('-0.5 EV'));
    expect(find.text('-0.5 EV'), findsOneWidget);
    await scrollSettingsTo(tester, find.text('12 min'));
    expect(find.text('22 % of the picture'), findsOneWidget);
    expect(find.text('12 min'), findsOneWidget);
    await scrollSettingsTo(tester, find.textContaining('Clips play'));
    expect(find.textContaining('Clips play 40 s in total'), findsOneWidget);
  });

  testWidgets('the cooldown survives a restart, with its exact countdown', (
    tester,
  ) async {
    Future<void> frames(FakeCameraSource camera, List<dynamic> list) async {
      for (final f in list) {
        clock = clock.add(const Duration(milliseconds: 200));
        camera.motion.add(f);
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 600));
    }

    var step = 0;
    List<dynamic> movement() => [
      for (var i = 0; i < 4; i++)
        frame(x: (step++ % 2) * 30 + 5, y: 10, size: 24),
    ];
    final media = ClipMedia(
      url: 'blob:m',
      start: Duration.zero,
      end: Duration(seconds: 15),
    );

    var camera = FakeCameraSource('Main', immediatePast: media);
    await launch(tester, cameras: [camera]);
    await frames(camera, List.filled(20, frame())); // warm-up
    await frames(camera, movement());
    final triggeredAt = clock.subtract(const Duration(milliseconds: 200));
    expect(camera.fullCompleters, hasLength(1), reason: 'motion clip taken');
    camera.fullCompleters.single.complete(media);
    await settleStorage(tester);

    // Two minutes later, the app restarts.
    clock = triggeredAt.add(const Duration(minutes: 2));
    camera = FakeCameraSource('Main', immediatePast: media);
    await refresh(tester, cameras: [camera]);
    await tester.pump(const Duration(milliseconds: 600));

    // The Clip button shows exactly what's left of the 5-minute cooldown.
    expect(find.text('Clip · 3:00'), findsOneWidget);

    // Motion stays blocked until the cooldown ends…
    await frames(camera, List.filled(20, frame()));
    await frames(camera, movement());
    expect(camera.fullCompleters, isEmpty);

    // …and clips again once it has.
    clock = triggeredAt.add(const Duration(minutes: 5));
    await frames(camera, movement());
    expect(camera.fullCompleters, hasLength(1));
    await settleStorage(tester);
  });

  testWidgets('after a restart the cooldown runs from this device\'s latest '
      'clip of any trigger, not from other devices\' clips', (tester) async {
    final media = ClipMedia(
      url: 'blob:m',
      start: Duration.zero,
      end: Duration(seconds: 15),
    );
    var camera = FakeCameraSource('Main', immediatePast: media);
    await launch(tester, cameras: [camera]);

    // A Clip press (not motion).
    clock = clock.add(const Duration(seconds: 2));
    final pressedAt = clock;
    await tester.tap(find.byKey(const Key('clip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Clip · 5:00'), findsOneWidget);
    camera.fullCompleters.last.complete(media);
    await settleStorage(tester);

    // A later clip by another device of the profile, fetched from the
    // cloud: it doesn't hold this device back.
    final store = await run(tester, EventStore.open(storage));
    await run(
      tester,
      store.putEvent({
        'id': 'other-device-clip',
        'type': ClipRequested.clipRequestedType,
        'title': 'Motion detected',
        'trigger': ClipTrigger.motion.name,
        'time': pressedAt
            .add(const Duration(minutes: 1))
            .millisecondsSinceEpoch,
        'deviceId': 'other_quiet_heron',
        'userId': '1',
        'profileId': 'automatic_paranoid_axolotl',
      }),
    );
    store.close();

    // Two minutes after the press, the app restarts.
    clock = pressedAt.add(const Duration(minutes: 2));
    camera = FakeCameraSource('Main', immediatePast: media);
    await refresh(tester, cameras: [camera]);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Clip · 3:00'), findsOneWidget);
    await settleStorage(tester);
  });

  testWidgets('clip settings survive a refresh', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();
    await scrollSettingsTo(tester, find.byKey(const Key('clip-after-slider')));
    await tester.drag(
      find.descendant(
        of: find.byKey(const Key('clip-before-slider')),
        matching: find.byType(Slider),
      ),
      const Offset(1000, 0),
    );
    await tester.pumpAndSettle();
    await settleStorage(tester);

    await refresh(tester);
    await tester.tap(find.byTooltip('Setup'));
    await tester.pumpAndSettle();

    // Brightness is saved too (still the default here).
    await scrollSettingsTo(tester, find.text('+1.0 EV'));
    expect(find.text('+1.0 EV'), findsOneWidget);
    await scrollSettingsTo(tester, find.textContaining('Clips play'));
    expect(find.textContaining('Clips play 70 s in total'), findsOneWidget);
  });

  testWidgets('a suggestion survives a refresh, and can still be answered', (
    tester,
  ) async {
    final camera = FakeCameraSource('Front door');
    await launch(tester, cameras: [camera]);
    await pressClip(tester);
    camera.pastCompleters.single.complete(past);
    await settleStorage(tester);
    camera.fullCompleters.single.complete(full);
    await settleStorage(tester);

    // What recognition does when it's unsure.
    final event = clipEvent(tester);
    final frame = testFrame(onePixelPng, 12000);
    final entry = event.annotations.add(
      'Ana',
      0.4,
      0.5,
      frame: frame,
      source: TagSource.suggested,
      confidence: 0.64,
    )!;
    AppEventBusScope.of(tester.element(find.byType(Scaffold).first)).publish(
      SubjectSuggestion(
        clipEventId: event.id,
        annotationId: entry.id,
        subjectName: 'Ana',
        confidence: 0.64,
        clip: event,
      ),
    );
    await tester.pumpAndSettle();
    await settleStorage(tester);
    expect(inEvents(find.text('Is this Ana?')), findsOneWidget);
    // Not a subject until confirmed.
    expect(find.byKey(const Key('event-subject-ana')), findsNothing);

    await refresh(tester, cameras: [camera]);
    await showEvents(tester);
    expect(inEvents(find.text('Is this Ana?')), findsOneWidget);
    expect(find.textContaining('64 % sure · Front door'), findsOneWidget);
    await tester.tap(find.byKey(const Key('suggestion-yes')));
    await tester.pumpAndSettle();
    await settleStorage(tester);
    expect(find.text('Tagged as Ana'), findsOneWidget);
    expect(inEvents(find.text('Is this Ana?')), findsNothing);
    expect(find.byKey(const Key('event-subject-ana')), findsOneWidget);

    // The answer is saved too.
    await refresh(tester, cameras: [camera]);
    await showEvents(tester);
    expect(find.text('Tagged as Ana'), findsOneWidget);
    expect(
      clipEvent(tester).annotations.byId(entry.id)!.source,
      TagSource.confirmed,
    );
  });
}
