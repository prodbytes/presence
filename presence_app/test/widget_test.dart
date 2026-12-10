import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_shim.dart';

import 'package:presence_app/auth/roles_service.dart';
import 'package:presence_app/home/home_navigation_bar.dart';
import 'package:presence_app/camera_feeds.dart' show describeCameraError;
import 'package:presence_app/cameras/cameras.dart';
import 'package:presence_app/events.dart';
import 'package:presence_app/main.dart';
import 'package:presence_app/tab_memory.dart';
import 'package:presence_app/theme.dart';

import 'fakes.dart';

void main() {
  Future<void> pumpAt(
    WidgetTester tester,
    Size size, {
    CameraBackend? cameras,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PresenceApp(
        consentGiven: true,
        storage: newIdbFactoryMemory(),
        cameras: cameras ?? noCameras,
        auth: FakeAuthService.signedIn(),
        rolesClient: FakeRolesClient(),
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );
    await tester.pump();
    // Let the startup writes to (in-memory) storage finish.
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip(label));
    await tester.pumpAndSettle();
  }

  TabController tabs(WidgetTester tester) => tester
      .widget<HomeNavigationBar>(find.byType(HomeNavigationBar))
      .controller;

  for (final size in [const Size(320, 640), const Size(1280, 800)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('opens on the full-screen camera at $name', (tester) async {
      await pumpAt(tester, size);

      expect(tabs(tester).index, HomeTab.camera.index);
      // The camera fills the screen above the navigation bar, under the
      // app bar.
      final bar = tester.getRect(find.byType(HomeNavigationBar));
      expect(
        tester.getRect(find.byKey(const Key('camera-page'))),
        Rect.fromLTRB(0, 0, size.width, bar.top),
      );
      // No title over the camera.
      expect(find.text('Presence'), findsNothing);
      expect(find.byKey(const Key('screen-title')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tabs sit in the bottom navigation bar at $name', (
      tester,
    ) async {
      await pumpAt(tester, size);

      final bar = tester.getRect(find.byType(HomeNavigationBar));
      expect(bar.bottom, size.height);
      expect(bar.width, size.width);
      final camera = tester.getCenter(find.byTooltip('Cams'));
      final monitoring = tester.getCenter(find.byTooltip('Events'));
      final settings = tester.getCenter(find.byTooltip('Setup'));
      for (final c in [camera, monitoring, settings]) {
        expect(bar.contains(c), isTrue);
      }
      expect(camera.dx, lessThan(monitoring.dx));
      expect(monitoring.dx, lessThan(settings.dx));
      // Each tab is labeled under its icon.
      for (final label in ['Cams', 'Events', 'Setup']) {
        expect(
          find.descendant(
            of: find.byType(HomeNavigationBar),
            matching: find.text(label),
          ),
          findsOneWidget,
        );
      }
      // The profile is the last tab, in the bar too, after Settings.
      final account = tester.getCenter(find.byKey(const Key('account-button')));
      expect(bar.contains(account), isTrue);
      expect(settings.dx, lessThan(account.dx));
      expect(
        find.descendant(
          of: find.byType(HomeNavigationBar),
          matching: find.text('Profile'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Device'), findsNothing);
    });

    testWidgets('the profile is a tab like the others at $name', (
      tester,
    ) async {
      await pumpAt(tester, size);
      // Its icon is the avatar (Ana's initial: no photo), and its tooltip
      // says who's signed in. Nothing in the app bar.
      final account = find.byKey(const Key('account-button'));
      expect(
        find.descendant(of: account, matching: find.byType(CircleAvatar)),
        findsOneWidget,
      );
      expect(
        find.byTooltip('Signed in as Ana · ana@example.com'),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(AppBar), matching: account),
        findsNothing,
      );

      await tester.tap(account);
      await tester.pumpAndSettle();
      expect(tabs(tester).index, tabs(tester).length - 1);
      // A page of the tabs, named in the app bar, not a sheet over them.
      expect(find.byKey(const Key('account-page')), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('screen-title'))).data,
        'Profile',
      );
      expect(find.text('ana@example.com'), findsOneWidget);
      expect(find.byType(HomeNavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Signing out from it goes back to the camera, with no tabs. (Wide
      // only: signed out, the app bar's "Sign in with Google" is wider than
      // 320 dp in the test font, whose every letter is a square.)
      if (size.width < 600) return;
      await tester.ensureVisible(find.byKey(const Key('sign-out')));
      await tester.tap(find.byKey(const Key('sign-out')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeNavigationBar), findsNothing);
      expect(find.byKey(const Key('camera-page')), findsOneWidget);
      expect(find.byKey(const Key('account-page')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the app bar names the open screen at $name', (tester) async {
      await pumpAt(tester, size);

      final title = find.byKey(const Key('screen-title'));
      await openTab(tester, 'Events');
      expect(tester.widget<Text>(title).data, 'Events');
      expect(tester.getCenter(title).dy, lessThan(kToolbarHeight));
      // On the left, bold.
      expect(tester.getRect(title).left, lessThan(size.width / 2));
      expect(
        DefaultTextStyle.of(tester.element(title)).style.fontWeight,
        FontWeight.w700,
      );
      await openTab(tester, 'Setup');
      expect(tester.widget<Text>(title).data, 'Setup');
      await openTab(tester, 'Cams');
      expect(title, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets("an admin's app bar fits at $name", (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        PresenceApp(
          cameras: noCameras,
          auth: FakeAuthService.signedIn(),
          rolesClient: FakeRolesClient(const [userRole, adminRole]),
          consentGiven: true,
          mapTiles: const SizedBox(),
          locator: NoLocation(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      // Admin is a tab, after Settings, and every tab fits the bar.
      final admin = find.byTooltip('Admin');
      expect(
        find.descendant(of: find.byType(HomeNavigationBar), matching: admin),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.byTooltip('Setup')).right,
        lessThanOrEqualTo(tester.getRect(admin).left),
      );
      expect(tester.getRect(admin).right, lessThanOrEqualTo(size.width));
      // Four tabs, each at least a 48 dp touch target.
      expect(
        tester.getSize(find.byType(HomeNavigationBar)).width / 4,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getRect(find.byKey(const Key('account-button'))).right,
        lessThanOrEqualTo(size.width),
      );
      expect(tester.takeException(), isNull);
    });
  }

  group('a browser refresh keeps the tab', () {
    Future<void> launch(
      WidgetTester tester,
      TabMemory memory, {
      FakeAuthService? auth,
      FakeRolesClient? roles,
      HomeTab? startTab,
    }) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        PresenceApp(
          // A new key is a fresh app, like a reload.
          key: UniqueKey(),
          consentGiven: true,
          // Restores at once: the events aren't left loading.
          storage: newIdbFactoryMemory(),
          cameras: noCameras,
          auth: auth ?? FakeAuthService.signedIn(),
          rolesClient: roles ?? FakeRolesClient(),
          mapTiles: const SizedBox(),
          locator: NoLocation(),
          tabMemory: memory,
          startTab: startTab,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }

    testWidgets('it opens on the tab it was on, and remembers each one', (
      tester,
    ) async {
      final memory = InMemoryTabMemory();
      await launch(tester, memory);
      expect(tabs(tester).index, HomeTab.camera.index);
      expect(memory.tab, isNull, reason: 'nothing chosen yet');

      await openTab(tester, 'Setup');
      expect(memory.tab, 'settings');
      await launch(tester, memory);
      expect(tabs(tester).index, HomeTab.settings.index);
      expect(find.byKey(const Key('settings-page')), findsOneWidget);

      await openTab(tester, 'Events');
      expect(memory.tab, 'monitoring');
      await launch(tester, memory);
      expect(find.byKey(const Key('monitoring-page')), findsOneWidget);

      await openTab(tester, 'Cams');
      await launch(tester, memory);
      expect(tabs(tester).index, HomeTab.camera.index);
    });

    test('the start tab: Events in a desktop browser, else the camera', () {
      for (final platform in TargetPlatform.values) {
        final mobile =
            platform == TargetPlatform.android ||
            platform == TargetPlatform.iOS;
        expect(
          HomeTab.startFor(isWeb: true, platform: platform),
          mobile ? HomeTab.camera : HomeTab.monitoring,
          reason: 'web on $platform',
        );
        expect(
          HomeTab.startFor(isWeb: false, platform: platform),
          HomeTab.camera,
          reason: 'the app on $platform',
        );
      }
    });

    testWidgets('with nothing remembered, it opens on the start tab', (
      tester,
    ) async {
      final memory = InMemoryTabMemory();
      await launch(tester, memory, startTab: HomeTab.monitoring);
      expect(tabs(tester).index, HomeTab.monitoring.index);
      expect(find.byKey(const Key('monitoring-page')), findsOneWidget);

      // A tab picked since wins over it, the camera too.
      await openTab(tester, 'Cams');
      expect(memory.tab, 'camera');
      await launch(tester, memory, startTab: HomeTab.monitoring);
      expect(tabs(tester).index, HomeTab.camera.index);

      // Signed out there are no tabs: the camera, until there's access.
      final auth = FakeAuthService();
      await launch(
        tester,
        InMemoryTabMemory(),
        auth: auth,
        startTab: HomeTab.monitoring,
      );
      expect(find.byType(HomeNavigationBar), findsNothing);
      expect(find.byKey(const Key('camera-page')), findsOneWidget);
      await auth.signIn();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tabs(tester).index, HomeTab.monitoring.index);
    });

    testWidgets('an unknown tab, or no access, opens on the camera', (
      tester,
    ) async {
      await launch(tester, InMemoryTabMemory('nowhere'));
      expect(tabs(tester).index, HomeTab.camera.index);

      // Signed out: no tabs to go back to, so the camera, and the memory
      // is kept for when there's access.
      final memory = InMemoryTabMemory('settings');
      await launch(tester, memory, auth: FakeAuthService());
      expect(find.byType(HomeNavigationBar), findsNothing);
      expect(find.byKey(const Key('settings-page')), findsNothing);
      expect(memory.tab, 'settings');

      // Once signed in (and the roles load), back to it.
      final auth = FakeAuthService();
      await launch(tester, memory, auth: auth);
      await auth.signIn();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tabs(tester).index, HomeTab.settings.index);
    });
  });

  testWidgets('each tab flips to its own screen', (tester) async {
    await pumpAt(tester, const Size(1280, 800));
    expect(find.byKey(const Key('camera-page')), findsOneWidget);

    await openTab(tester, 'Events');
    expect(tabs(tester).index, HomeTab.monitoring.index);
    expect(find.byKey(const Key('monitoring-page')), findsOneWidget);
    expect(find.byKey(const Key('subjects-map')), findsOneWidget);
    expect(find.byKey(const Key('events-page')), findsOneWidget);
    await revealSystemEvents(tester);
    expect(find.text('Application started'), findsOneWidget);

    await openTab(tester, 'Setup');
    expect(tabs(tester).index, HomeTab.settings.index);
    expect(find.byKey(const Key('settings-page')), findsOneWidget);
    // Location first, the other sections under it.
    expect(find.text('Location'), findsOneWidget);
    await scrollSettingsTo(tester, find.text('Before press'));
    expect(find.text('Before press'), findsOneWidget);

    await openTab(tester, 'Cams');
    expect(tabs(tester).index, HomeTab.camera.index);
    expect(find.byKey(const Key('camera-page')), findsOneWidget);
  });

  testWidgets('only the navigation bar flips: swiping stays put', (
    tester,
  ) async {
    await pumpAt(tester, const Size(320, 640));

    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(tabs(tester).index, HomeTab.camera.index);
  });

  Future<void> pumpGate(WidgetTester tester, PresenceApp app) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('dev mode (no client ID): everything but accounts, labelled', (
    tester,
  ) async {
    final backend = openFakes([FakeCameraSource('Main')]);
    // The real Google service and auth API client: tests configure no
    // client ID and reach no API, so the app starts in dev mode.
    await pumpGate(
      tester,
      PresenceApp(
        cameras: backend,
        consentGiven: true,
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );
    await tester.pumpAndSettle();

    expect(backend.opened, hasLength(1), reason: 'the camera still shows');
    expect(find.byKey(const Key('dev-mode')), findsOneWidget);
    expect(find.byType(HomeNavigationBar), findsOneWidget);
    expect(find.byKey(const Key('clip')), findsOneWidget);
    expect(find.byKey(const Key('account-button')), findsNothing);
    expect(find.byKey(const Key('google-sign-in')), findsNothing);
    expect(find.byKey(const Key('sign-up')), findsNothing);
    expect(find.byTooltip('Admin'), findsNothing);
    await openTab(tester, 'Setup');
    expect(tabs(tester).index, HomeTab.settings.index);

    // No API in tests, and no AWS or OIDC settings: events stay local.
    await scrollSettingsTo(tester, find.byKey(const Key('system-health')));
    expect(find.text('🔌 API ❌'), findsOneWidget);
    expect(find.text('☁️ AWS ⚪'), findsOneWidget);
    expect(find.text('🔑 OIDC ⚪'), findsOneWidget);
  });

  testWidgets('settings show the API answered', (tester) async {
    await pumpAt(tester, const Size(1280, 800));
    await openTab(tester, 'Setup');
    await scrollSettingsTo(tester, find.byKey(const Key('system-health')));
    expect(find.text('🔌 API ✅'), findsOneWidget);
    expect(find.text('☁️ AWS ⚪'), findsOneWidget);
  });

  testWidgets('nothing shows until the execution mode is known', (
    tester,
  ) async {
    final roles = _SlowRolesClient();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      PresenceApp(
        consentGiven: true,
        cameras: openFakes([FakeCameraSource('Main')]),
        auth: FakeAuthService(),
        rolesClient: roles,
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('starting')), findsOneWidget);
    expect(find.byType(HomeNavigationBar), findsNothing);
    expect(find.byKey(const Key('google-sign-in')), findsNothing);

    roles.answer.complete((
      mode: ExecutionMode.rbac,
      roles: [anonymousRole],
      settings: (oidc: true, aws: false, rbacr: null),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('starting')), findsNothing);
    expect(find.byKey(const Key('dev-mode')), findsNothing);
    expect(find.byKey(const Key('google-sign-in')), findsOneWidget);
  });

  testWidgets('signed out: camera and sign-in only; signed in: all buttons', (
    tester,
  ) async {
    final camera = FakeCameraSource('Main');
    final backend = openFakes([camera]);
    await pumpGate(
      tester,
      PresenceApp(
        consentGiven: true,
        storage: newIdbFactoryMemory(),
        cameras: backend,
        auth: FakeAuthService(),
        rolesClient: FakeRolesClient(),
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );

    // Signed out: the camera shows, with no buttons on it and no
    // navigation; only the sign-in button in the app bar.
    expect(backend.opened, [camera.id]);
    expect(find.byKey(const Key('camera-page')), findsOneWidget);
    expect(find.byKey(const Key('clip')), findsNothing);
    expect(find.byTooltip('Flip camera'), findsNothing);
    expect(find.byType(ClipButton), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(HomeNavigationBar), findsNothing);
    expect(find.byKey(const Key('account-button')), findsNothing);
    expect(find.byKey(const Key('sign-in-screen')), findsNothing);

    await tester.tap(find.byKey(const Key('google-sign-in')));
    await tester.pumpAndSettle();

    // Signed in: the camera's buttons, the tabs and the account button.
    expect(find.byKey(const Key('clip')), findsOneWidget);
    expect(find.byType(ClipButton), findsOneWidget);
    expect(find.byType(HomeNavigationBar), findsOneWidget);
    expect(find.byKey(const Key('google-sign-in')), findsNothing);
    expect(
      find.byTooltip('Signed in as Ana · ana@example.com'),
      findsOneWidget,
    );
    await openTab(tester, 'Events');
    await revealSystemEvents(tester);
    expect(find.text('Signed in'), findsOneWidget);

    // Sign out from the account sheet: back to the camera, tabs hidden,
    // the camera still running.
    await tester.tap(find.byKey(const Key('account-button')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('account-sheet')),
        matching: find.text('ana@example.com'),
      ),
      findsOneWidget,
    );
    // Below the plan and the streamer command, out of view at first.
    await tester.ensureVisible(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-sheet')), findsNothing);
    expect(find.byType(HomeNavigationBar), findsNothing);
    expect(find.byKey(const Key('camera-page')), findsOneWidget);
    expect(find.byKey(const Key('google-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('clip')), findsNothing);
    expect(camera.disposed, isFalse);
    expect(backend.opened, [camera.id]);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a restored session shows all buttons at once', (tester) async {
    await pumpGate(
      tester,
      PresenceApp(
        consentGiven: true,
        cameras: noCameras,
        auth: FakeAuthService.signedIn(),
        rolesClient: FakeRolesClient(),
        mapTiles: const SizedBox(),
        locator: NoLocation(),
      ),
    );
    expect(find.byType(HomeNavigationBar), findsOneWidget);
    expect(
      find.byTooltip('Signed in as Ana · ana@example.com'),
      findsOneWidget,
    );
  });

  testWidgets('clip button is only on the camera tab, with a camera', (
    tester,
  ) async {
    await pumpAt(
      tester,
      const Size(1280, 800),
      cameras: openFakes([FakeCameraSource('Front door')]),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clip')), findsOneWidget);

    await openTab(tester, 'Events');
    expect(find.byKey(const Key('clip')), findsNothing);
  });

  testWidgets('without a camera, Clip is disabled and says why', (
    tester,
  ) async {
    await pumpAt(tester, const Size(1280, 800));
    final clip = find.byKey(const Key('clip'));
    expect(tester.widget<FloatingActionButton>(clip).onPressed, isNull);
    expect(find.byTooltip('No camera'), findsOneWidget);
  });

  testWidgets('uses the gruvbox soft dark palette', (tester) async {
    await pumpAt(tester, const Size(1280, 800));

    final theme = Theme.of(tester.element(find.byType(HomeScreen)));
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.surface, Gruvbox.bg0Soft);
    expect(theme.colorScheme.onSurface, Gruvbox.fg);
    expect(theme.colorScheme.primary, Gruvbox.yellow);
  });

  testWidgets('any widget can publish to the bus via its scope', (
    tester,
  ) async {
    await pumpAt(tester, const Size(1280, 800));

    AppEventBusScope.of(tester.element(find.byType(HomeScreen)))
        .publish(AppEvent(icon: Icons.videocam, title: 'Motion detected'));
    await openTab(tester, 'Events');
    await revealSystemEvents(tester);

    expect(find.text('Motion detected'), findsOneWidget);
    // Newest first: the new event sits above the startup event.
    expect(
      tester.getTopLeft(find.text('Motion detected')).dy,
      lessThan(tester.getTopLeft(find.text('Application started')).dy),
    );
  });

  testWidgets('each event is one feed card, its device in its header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bus = AppEventBus();
    final log = EventLog(bus.stream);
    addTearDown(() {
      log.dispose();
      bus.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: gruvboxSoftDarkTheme(),
        home: Scaffold(
          body: EventTimeline(log: log, deviceId: 'calm_red_fox'),
        ),
      ),
    );
    bus.publish(AppEvent(icon: Icons.circle, title: 'First'));
    bus.publish(AppEvent(icon: Icons.circle, title: 'Second'));
    await tester.pumpAndSettle();

    final cards = find.byKey(const Key('feed-card'));
    expect(cards, findsNWidgets(2));
    final first = cards.first;
    // The device and the event's own card are inside one card, the
    // device on top.
    final device = find.descendant(
      of: first,
      matching: find.textContaining('calm_red_fox'),
    );
    expect(device, findsWidgets);
    final event = find.descendant(of: first, matching: find.byType(EventCard));
    expect(event, findsOneWidget);
    expect(
      tester.getRect(device.first).bottom,
      lessThanOrEqualTo(tester.getRect(event).top),
    );
    // The inner card is square, so the two read as one.
    final inner = tester.widget<Card>(
      find.descendant(of: event, matching: find.byType(Card)),
    );
    expect(
      Theme.of(tester.element(event)).cardTheme.shape,
      const RoundedRectangleBorder(),
    );
    expect(inner.margin, EdgeInsets.zero);
    // Room between cards.
    expect(
      tester.getRect(cards.at(1)).top - tester.getRect(cards.first).bottom,
      12,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the events search is filled and rounded, no outline', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: gruvboxSoftDarkTheme(),
        home: Scaffold(body: EventSearch(value: ValueNotifier(''))),
      ),
    );
    await tester.tap(find.byKey(const Key('event-search-open')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('event-search')),
    );
    final decoration = field.decoration!;
    expect(decoration.filled, isTrue);
    final border = decoration.border! as OutlineInputBorder;
    expect(border.borderSide, BorderSide.none);
    expect(border.borderRadius, const BorderRadius.all(Radius.circular(20)));
  });

  testWidgets('timeline lists newest first and scrolls', (tester) async {
    final bus = AppEventBus();
    final log = EventLog(bus.stream);
    addTearDown(() {
      log.dispose();
      bus.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 300, child: EventTimeline(log: log)),
        ),
      ),
    );
    expect(find.text('No events'), findsOneWidget);

    for (var i = 0; i < 20; i++) {
      bus.publish(AppEvent(icon: Icons.circle, title: 'Event $i'));
    }
    await tester.pumpAndSettle();

    expect(find.text('Event 19'), findsOneWidget);
    expect(find.text('Event 0'), findsNothing);

    await tester.scrollUntilVisible(find.text('Event 0'), 200);
    expect(find.text('Event 0'), findsOneWidget);

    // Far down the list, reading older events: a new event leaves it
    // where it is.
    bus.publish(AppEvent(icon: Icons.circle, title: 'Newer'));
    await tester.pumpAndSettle();
    expect(find.text('Event 0'), findsOneWidget);
    expect(find.text('Newer'), findsNothing);

    // Near the top, a new event scrolls the timeline back up to show it.
    final list = tester.state<ScrollableState>(find.byType(Scrollable));
    list.position.jumpTo(EventTimeline.followNewWithin / 2);
    await tester.pumpAndSettle();
    expect(find.text('Newer'), findsNothing);
    bus.publish(AppEvent(icon: Icons.circle, title: 'Newest'));
    await tester.pumpAndSettle();
    expect(list.position.pixels, 0);
    expect(find.text('Newest'), findsOneWidget);
  });

  testWidgets('a spinner shows below the events while more load', (
    tester,
  ) async {
    final bus = AppEventBus();
    final log = EventLog(bus.stream);
    addTearDown(() {
      log.dispose();
      bus.close();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EventTimeline(log: log)),
      ),
    );
    final more = find.byKey(const Key('events-loading-more'));
    final empty = find.byKey(const Key('events-loading'));
    expect(more, findsNothing);
    expect(empty, findsNothing);

    // No events yet: a spinner in place of "no events".
    final restore = Completer<void>();
    log.loadingWhile(restore.future).ignore();
    await tester.pump();
    expect(empty, findsOneWidget);

    // Events, still loading: the spinner below the last card.
    log.addHistory([
      AppEvent(icon: Icons.circle, title: 'Older', time: DateTime(2026, 10)),
    ]);
    await tester.pump();
    expect(empty, findsNothing);
    expect(more, findsOneWidget);
    expect(
      tester.getTopLeft(more).dy,
      greaterThan(tester.getTopLeft(find.text('Older')).dy),
    );

    // Loads overlap: it shows until the last ends.
    final done = log.startLoading();
    restore.complete();
    await tester.pump();
    expect(more, findsOneWidget);
    done();
    done();
    await tester.pump();
    expect(more, findsNothing);
    expect(log.loading.value, isFalse);
  });

  testWidgets('the timeline stays where it was scrolled when the log '
      'changes without a new event', (tester) async {
    final bus = AppEventBus();
    final log = EventLog(bus.stream);
    addTearDown(() {
      log.dispose();
      bus.close();
    });
    final events = [
      for (var i = 0; i < 20; i++)
        AppEvent(
          icon: Icons.circle,
          title: 'Event $i',
          time: DateTime(2026, 10, 6, 12, i),
        ),
    ];
    log.addHistory(events);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 300, child: EventTimeline(log: log)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(find.byType(Scrollable));
    list.position.jumpTo(600);
    await tester.pumpAndSettle();

    var notified = 0;
    void count() => notified++;
    log.addListener(count);
    addTearDown(() => log.removeListener(count));

    // A sync with only events already shown: nothing to tell.
    log.addHistory(events.take(5));
    await tester.pumpAndSettle();
    expect(notified, 0);
    expect(list.position.pixels, 600);

    // An older event, and a known one replaced: the log changes, but the
    // newest stays the same, so the list stays put.
    log.addHistory([
      AppEvent(
        icon: Icons.circle,
        title: 'Older',
        time: DateTime(2026, 10, 6, 11),
      ),
    ]);
    log.replace([
      AppEvent(
        icon: Icons.circle,
        title: 'Event 3 again',
        time: events[3].time,
        id: events[3].id,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(notified, 2);
    expect(list.position.pixels, 600);
  });

  testWidgets('shows an empty state when the device has no cameras', (
    tester,
  ) async {
    await pumpAt(tester, const Size(1280, 800));

    expect(find.text('No camera found'), findsOneWidget);
  });

  testWidgets('shows camera access errors with a retry', (tester) async {
    final backend = FakeCameraBackend(
      [],
      listError: const CameraUnavailable('Camera access is blocked'),
    );
    await pumpAt(tester, const Size(1280, 800), cameras: backend);

    expect(find.textContaining('Could not open the camera'), findsOneWidget);
    expect(find.textContaining('Camera access is blocked'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(backend.lists, 2);
  });

  testWidgets('unexpected camera errors get a human message', (tester) async {
    final backend = FakeCameraBackend(
      [],
      // What reading an undefined navigator.mediaDevices used to show.
      listError: TypeError(),
    );
    await pumpAt(tester, const Size(1280, 800), cameras: backend);

    expect(
      find.text(
        'Could not open the camera\n'
        'Something went wrong while starting the camera.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('TypeError'), findsNothing);
  });

  test('camera errors are described for people', () {
    expect(
      describeCameraError(const CameraUnavailable('No camera was found.')),
      'No camera was found.',
    );
    expect(
      describeCameraError(const CameraAccessDenied()),
      'Camera permission was denied. Allow it in Settings.',
    );
    expect(
      describeCameraError(
        PlatformException(code: 'camera', message: 'Camera not found'),
      ),
      'Camera not found',
    );
    expect(
      describeCameraError(PlatformException(code: 'camera')),
      'Something went wrong while starting the camera.',
    );
    expect(
      describeCameraError(Exception('boom')),
      'Something went wrong while starting the camera.',
    );
  });
}

/// Answers the start check only when the test says so.
class _SlowRolesClient extends FakeRolesClient {
  final answer = Completer<AnonymousAccess>();

  @override
  Future<AnonymousAccess> anonymous() => answer.future;
}
