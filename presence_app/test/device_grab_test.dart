import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_shim.dart';

import 'package:presence_app/auth/account_sheet.dart';
import 'package:presence_app/camera_feeds.dart';
import 'package:presence_app/clips.dart';
import 'package:presence_app/config.dart';
import 'package:presence_app/device_grab.dart';
import 'package:presence_app/events.dart';
import 'package:presence_app/l10n/l10n.dart';
import 'package:presence_app/main.dart';

import 'camera_all_test.dart' show clipOf;
import 'fakes.dart';

final noon = DateTime(2026, 10, 4, 12);

/// A clip of [device]'s at noon, taken for a Capture all ([trigger]).
ClipRequested grabOf(
  String device, {
  String id = 'grab',
  ClipTrigger trigger = ClipTrigger.all,
  Duration after = Duration.zero,
}) => ClipRequested(
  VideoClip.restored(
    id: 'clip-$id',
    cameraId: 'cam',
    cameraLabel: 'Back camera',
    before: const Duration(seconds: 5),
    after: const Duration(seconds: 10),
    past: null,
    full: null,
    thumbnail: null,
  ),
  trigger: trigger,
  time: noon.add(after),
  id: id,
  deviceId: device,
  profileId: 'user-1',
);

void main() {
  group('a request for one device', () {
    AppEvent request(String target, {String from = 'brave_fox'}) =>
        AppEvent.captureAll(deviceId: from, time: noon, target: target);

    test('only the device it names answers', () {
      expect(
        CaptureAll().shouldAnswer(
          [request('zesty_owl')],
          deviceId: 'this_device',
          now: noon,
        ),
        isFalse,
      );
      expect(
        CaptureAll().shouldAnswer(
          [request('this_device')],
          deviceId: 'this_device',
          now: noon,
        ),
        isTrue,
      );
    });

    test('it answers right after a Capture all clip, but once, and not an '
        'old request', () {
      final all = CaptureAll()..tookClip(noon);
      final asked = request('this_device');
      expect(
        all.shouldAnswer([asked], deviceId: 'this_device', now: noon),
        isTrue,
      );
      expect(
        all.shouldAnswer([asked], deviceId: 'this_device', now: noon),
        isFalse,
      );
      expect(
        CaptureAll().shouldAnswer(
          [request('this_device')],
          deviceId: 'this_device',
          now: noon.add(CaptureAll.captureAllWithin),
        ),
        isFalse,
      );
    });

    test('it survives storage, with its target and title', () {
      final asked = request('zesty_owl');
      final record = asked.toRecord();
      expect(record['target'], 'zesty_owl');
      final restored = AppEvent.fromRecord(record)!;
      expect(restored.type, AppEvent.captureAllType);
      expect(restored.target, 'zesty_owl');
      expect(restored.title, 'Grab requested');
      expect(restored.detail, 'zesty_owl');
      // A request for every device has none.
      final every = AppEvent.captureAll(deviceId: 'brave_fox', time: noon);
      expect(every.toRecord().containsKey('target'), isFalse);
      expect(AppEvent.fromRecord(every.toRecord())!.target, isNull);
      expect(every.title, 'Capture all');
    });

    test('the rig publishes it', () async {
      final bus = AppEventBus();
      final published = <AppEvent>[];
      bus.stream.listen(published.add);
      final rig = CameraRig(
        backend: openFakes([FakeCameraSource('Main')]),
        config: ConfigController(),
        bus: bus,
        now: () => noon,
      );
      final asked = rig.askDevice(bus, 'zesty_owl');
      await Future<void>.delayed(Duration.zero);
      expect(published, [asked]);
      expect(asked.target, 'zesty_owl');
      expect(asked.time, noon);
      rig.dispose();
      await bus.close();
    });
  });

  group('DeviceGrabs', () {
    late StreamController<AppEvent> events;
    late EventLog log;
    late DeviceGrabs grabs;

    setUp(() {
      events = StreamController<AppEvent>.broadcast(sync: true);
      log = EventLog(events.stream);
      grabs = DeviceGrabs(log, waitFor: const Duration(milliseconds: 50));
    });

    tearDown(() {
      grabs.dispose();
      log.dispose();
      events.close();
    });

    test('asking, then done with the device\'s Capture all clip', () {
      expect(grabs.of('zesty_owl'), isNull);
      var notified = 0;
      grabs.addListener(() => notified++);
      grabs.asked('zesty_owl', at: noon, thisDevice: 'this_device');
      expect(grabs.of('zesty_owl')?.state, DeviceGrabState.asking);
      expect(notified, 1);

      // Not another device's clip, nor one that isn't an answer, nor one
      // from long before.
      events.add(grabOf('brave_fox', id: 'other'));
      events.add(
        grabOf('zesty_owl', id: 'motion', trigger: ClipTrigger.motion),
      );
      events.add(
        grabOf('zesty_owl', id: 'old', after: const Duration(minutes: -6)),
      );
      expect(grabs.of('zesty_owl')?.state, DeviceGrabState.asking);

      // Its clock a little behind: still its answer.
      final answer = grabOf(
        'zesty_owl',
        id: 'answer',
        after: const Duration(seconds: -20),
      );
      events.add(answer);
      expect(grabs.of('zesty_owl'), (
        state: DeviceGrabState.done,
        event: answer,
      ));
      expect(notified, 2);
      // The other devices weren't asked.
      expect(grabs.of('brave_fox'), isNull);
    });

    test('asked by everyone\'s request, a Capture all clip it took just '
        'before is the answer; asked alone, it isn\'t', () {
      final fresh = grabOf(
        'zesty_owl',
        id: 'fresh',
        after: const Duration(seconds: -8),
      );
      events.add(fresh);
      events.add(
        grabOf('brave_fox', id: 'stale', after: const Duration(seconds: -11)),
      );
      var notified = 0;
      grabs.addListener(() => notified++);
      grabs.asked(
        'zesty_owl',
        at: noon,
        thisDevice: 'this_device',
        everyone: true,
      );
      expect(grabs.of('zesty_owl'), (
        state: DeviceGrabState.done,
        event: fresh,
      ));
      expect(notified, 1);
      // Older than the 10 s: not fresh enough, so it takes another.
      grabs.asked(
        'brave_fox',
        at: noon,
        thisDevice: 'this_device',
        everyone: true,
      );
      expect(grabs.of('brave_fox')?.state, DeviceGrabState.asking);
      // Asked alone, it always takes a new one.
      grabs.asked('zesty_owl', at: noon, thisDevice: 'this_device');
      expect(grabs.of('zesty_owl')?.state, DeviceGrabState.asking);
      // Asked by everyone again: the fresh one at once, and a clip after
      // it doesn't change the answer.
      grabs.asked(
        'zesty_owl',
        at: noon,
        thisDevice: 'this_device',
        everyone: true,
      );
      expect(grabs.of('zesty_owl')?.event, fresh);
      final answer = grabOf(
        'zesty_owl',
        id: 'new',
        after: const Duration(seconds: 2),
      );
      events.add(answer);
      expect(grabs.of('zesty_owl')?.event, fresh);
    });

    test('a clip the log already had isn\'t the answer', () {
      events.add(grabOf('zesty_owl', id: 'before'));
      grabs.asked('zesty_owl', at: noon, thisDevice: 'this_device');
      events.add(clipOf('brave_fox'));
      expect(grabs.of('zesty_owl')?.state, DeviceGrabState.asking);
    });

    test('this device\'s is any new clip of its own, saved or not', () {
      grabs.asked('this_device', at: noon, thisDevice: 'this_device');
      final clip = ClipRequested(grabOf('x').clip, time: noon, id: 'mine');
      events.add(clip);
      expect(grabs.of('this_device'), (
        state: DeviceGrabState.done,
        event: clip,
      ));
    });

    test('unanswered after the wait; a late clip still makes it done, and '
        'asking again starts over', () async {
      grabs.asked('zesty_owl', at: noon, thisDevice: 'this_device');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(grabs.of('zesty_owl'), (
        state: DeviceGrabState.unanswered,
        event: null,
      ));
      final late = grabOf('zesty_owl', id: 'late');
      events.add(late);
      expect(grabs.of('zesty_owl')?.event, late);

      grabs.asked('zesty_owl', at: noon, thisDevice: 'this_device');
      expect(grabs.of('zesty_owl'), (
        state: DeviceGrabState.asking,
        event: null,
      ));
    });
  });

  group('the device list', () {
    Future<void> pump(
      WidgetTester tester, {
      DeviceGrab? Function(String)? grabOf,
      ValueChanged<String>? onGrab,
      ValueChanged<List<String>>? onGrabAll,
      ValueChanged<AppEvent>? onOpenGrab,
      bool grabOthers = true,
      bool Function(String)? shown,
      Set<String> hidden = const {},
    }) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileDevices(
              thisDevice: 'this_device',
              now: () => noon,
              grabOf: grabOf,
              onGrab: onGrab,
              onGrabAll: onGrabAll,
              onOpenGrab: onOpenGrab,
              grabOthers: grabOthers,
              shown: shown,
              onShow: (_, _) {},
              hidden: hidden,
              devices: [
                (
                  id: 'this_device',
                  os: 'Android',
                  lastEvent: noon,
                  memoryMb: null,
                ),
                (id: 'zesty_owl', os: 'iOS', lastEvent: noon, memoryMb: null),
                (
                  id: 'garden_cam',
                  os: 'Blink',
                  lastEvent: noon,
                  memoryMb: null,
                ),
                (id: 'porch_pi', os: 'Linux', lastEvent: noon, memoryMb: null),
              ],
            ),
          ),
        ),
      ),
    );

    Finder grab(String device) =>
        find.byKey(Key('profile-device-grab-$device'));

    testWidgets('a grab button on each device that can take one', (
      tester,
    ) async {
      final asked = <String>[];
      await pump(tester, onGrab: asked.add);
      expect(grab('this_device'), findsOneWidget);
      expect(grab('zesty_owl'), findsOneWidget);
      // A camera a streamer fetches from takes no clips on request.
      expect(grab('garden_cam'), findsNothing);
      // Nor does a streamer, which doesn't read requests.
      expect(grab('porch_pi'), findsNothing);
      expect(find.byTooltip('Ask zesty_owl for a grab'), findsOneWidget);
      await tester.tap(grab('zesty_owl'));
      expect(asked, ['zesty_owl']);

      // Without sync, only this device; hidden devices, never; and none
      // at all without the callback.
      await pump(tester, onGrab: asked.add, grabOthers: false);
      expect(grab('this_device'), findsOneWidget);
      expect(grab('zesty_owl'), findsNothing);
      await pump(tester, onGrab: asked.add, shown: (id) => id != 'zesty_owl');
      expect(grab('zesty_owl'), findsNothing);
      await pump(tester, onGrab: asked.add, hidden: {'zesty_owl'});
      expect(grab('zesty_owl'), findsNothing);
      await pump(tester);
      expect(grab('this_device'), findsNothing);
    });

    testWidgets('a button above the list asks every device that can take '
        'a grab, and is off while all are awaited', (tester) async {
      final all = find.byKey(const Key('profile-devices-grab-all'));
      final asked = <List<String>>[];
      await pump(tester, onGrabAll: asked.add);
      expect(find.byTooltip('Ask every device for a grab'), findsOneWidget);
      await tester.tap(all);
      // Not the camera a streamer fetches from.
      expect(asked, [
        ['this_device', 'zesty_owl'],
      ]);

      // Without sync, this device alone; none without the callback.
      await pump(tester, onGrabAll: asked.add, grabOthers: false);
      await tester.tap(all);
      expect(asked.last, ['this_device']);
      await pump(tester);
      expect(all, findsNothing);

      // One still awaited: on. All awaited: off.
      const asking = (state: DeviceGrabState.asking, event: null);
      await pump(
        tester,
        onGrabAll: asked.add,
        grabOf: (id) => id == 'zesty_owl' ? asking : null,
      );
      expect(tester.widget<IconButton>(all).onPressed, isNotNull);
      await pump(tester, onGrabAll: asked.add, grabOf: (_) => asking);
      expect(tester.widget<IconButton>(all).onPressed, isNull);
    });

    testWidgets('a spinner while asking, then a link that opens the event, '
        'or no answer', (tester) async {
      final answer = grabOf('zesty_owl');
      DeviceGrab? state = (state: DeviceGrabState.asking, event: null);
      final opened = <AppEvent>[];
      Future<void> show() => pump(
        tester,
        grabOf: (id) => id == 'zesty_owl' ? state : null,
        onGrab: (_) {},
        onOpenGrab: opened.add,
      );
      await show();
      expect(
        find.byKey(const Key('profile-device-grabbing-zesty_owl')),
        findsOneWidget,
      );
      expect(grab('zesty_owl'), findsNothing);
      expect(grab('this_device'), findsOneWidget);
      expect(
        find.byKey(const Key('profile-device-grab-open-zesty_owl')),
        findsNothing,
      );

      state = (state: DeviceGrabState.done, event: answer);
      await show();
      expect(grab('zesty_owl'), findsOneWidget);
      expect(find.text('Grab taken · open in Events'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('profile-device-grab-open-zesty_owl')),
      );
      expect(opened, [answer]);

      state = (state: DeviceGrabState.unanswered, event: null);
      await show();
      expect(find.text('No answer to the grab'), findsOneWidget);
      expect(grab('zesty_owl'), findsOneWidget);
      expect(
        find.byKey(const Key('profile-device-grab-open-zesty_owl')),
        findsNothing,
      );
    });
  });

  bool keyed(Widget w, String prefix) => switch (w.key) {
    ValueKey<String>(:final value) => value.startsWith(prefix),
    _ => false,
  };

  /// The app, signed in, on its Profile tab; returns its camera.
  Future<FakeCameraSource> openProfile(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final camera = FakeCameraSource('Main');
    await tester.pumpWidget(
      PresenceApp(
        consentGiven: true,
        storage: newIdbFactoryMemory(),
        cameras: openFakes([camera]),
        mediaIo: fakeMediaIo,
        auth: FakeAuthService.signedIn(),
        rolesClient: FakeRolesClient(),
        cloud: FakeCloudBackend(),
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );
    await tester.pumpAndSettle();
    await settleStorage(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('account-button')));
    await tester.pumpAndSettle();
    return camera;
  }

  testWidgets('in the app: the button above the list takes this device\'s '
      'clip as a Capture all, and links to it', (tester) async {
    final camera = await openProfile(tester);
    final all = find.byKey(const Key('profile-devices-grab-all'));
    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pump();
    expect(camera.pastCompleters, hasLength(1));
    // The only device is awaited: the button is off.
    expect(tester.widget<IconButton>(all).onPressed, isNull);
    await tester.pump(CameraRig.pastWait);
    await tester.pump();
    final link = find.byWidgetPredicate(
      (w) => keyed(w, 'profile-device-grab-open-'),
    );
    expect(link, findsOneWidget);
    expect(tester.widget<IconButton>(all).onPressed, isNotNull);
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('event-highlight')), findsOneWidget);
    expect(find.text('Capture all'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('in the app: this device\'s grab button takes a clip, and its '
      'link opens it in Events', (tester) async {
    final camera = await openProfile(tester);
    final button = find.byWidgetPredicate(
      (w) => keyed(w, 'profile-device-grab-') && w is IconButton,
    );
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) => keyed(w, 'profile-device-grabbing-')),
      findsOneWidget,
    );
    expect(camera.pastCompleters, hasLength(1));

    // The clip's event is published once its "before" part is in (or
    // after a wait): the link takes the spinner's place.
    await tester.pump(CameraRig.pastWait);
    await tester.pump();
    final link = find.byWidgetPredicate(
      (w) => keyed(w, 'profile-device-grab-open-'),
    );
    expect(link, findsOneWidget);
    expect(button, findsOneWidget);

    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-page')), findsNothing);
    expect(find.byKey(const Key('event-highlight')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });
}
