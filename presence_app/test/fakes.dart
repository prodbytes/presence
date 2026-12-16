import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:presence_app/auth/auth_service.dart';
import 'package:presence_app/auth/profile_client.dart';
import 'package:presence_app/auth/rbacr_client.dart';
import 'package:presence_app/auth/roles_service.dart';
import 'package:presence_app/camera_feeds.dart';
import 'package:presence_app/cameras/cameras.dart';
import 'package:presence_app/cloud/cloud_sync.dart';
import 'package:presence_app/cloud/s3.dart';
import 'package:presence_app/cloud/sigv4.dart';
import 'package:presence_app/feedback/feedback_client.dart';
import 'package:presence_app/location/device_location.dart';
import 'package:presence_app/storage/media_store.dart';

/// A valid 1×1 PNG, so `Image.memory` can decode fake thumbnails.
final Uint8List onePixelPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// A camera whose clip recordings the test completes by hand.
class FakeCameraSource implements CameraSource {
  FakeCameraSource(
    this.label, {
    this.supportsVideo = true,
    this.immediatePast,
    this.facing = CameraFacing.back,
    this.hasTorch = false,
    String? id,
  }) : id = id ?? 'cam-$label';

  /// Whether it has a light ([setLight] lights it).
  final bool hasTorch;

  /// Each [setLight] asked, in order.
  final List<bool> lights = [];

  final CameraFacing facing;

  CameraDevice get device => CameraDevice(id: id, label: label, facing: facing);

  /// When set, the "before" recording is ready as soon as a clip is
  /// requested, like the real recorder; otherwise the test completes it.
  final ClipMedia? immediatePast;

  @override
  final String id;

  @override
  final String label;

  @override
  final bool supportsVideo;

  final List<({Duration before, Duration after})> requests = [];
  final List<Completer<ClipMedia?>> pastCompleters = [];
  final List<Completer<ClipMedia?>> fullCompleters = [];
  bool disposed = false;

  @override
  Widget buildPreview(BuildContext context) =>
      SizedBox.expand(key: Key('preview-$label'));

  @override
  Future<Uint8List?> captureFrame() async => onePixelPng;

  @override
  ClipCapture requestClip({required Duration before, required Duration after}) {
    requests.add((before: before, after: after));
    final past = Completer<ClipMedia?>();
    final full = Completer<ClipMedia?>();
    if (immediatePast != null) past.complete(immediatePast);
    pastCompleters.add(past);
    fullCompleters.add(full);
    return ClipCapture(past: past.future, full: full.future);
  }

  /// Motion frames the test pushes in.
  final StreamController<Uint8List> motion = StreamController.broadcast();

  @override
  Stream<Uint8List> get motionFrames => motion.stream;

  final List<double> brightness = [];

  @override
  Future<void> setBrightness(double ev) async => brightness.add(ev);

  @override
  Future<bool> setLight(bool on) async {
    lights.add(on);
    return hasTorch;
  }

  /// Completes [lost], as when Android takes the camera away. Each
  /// opening gets a new one (the fake is reused, unlike real cameras).
  Completer<String> lostCompleter = Completer();

  @override
  Future<String> get lost => lostCompleter.future;

  @override
  Future<void> dispose() async {
    disposed = true;
    if (lostCompleter.isCompleted) lostCompleter = Completer();
  }
}

/// Cameras that open instantly as the given fakes, in order.
class FakeCameraBackend implements CameraBackend {
  FakeCameraBackend(this.cameras, {this.listError, this.openError});

  final List<FakeCameraSource> cameras;

  /// Thrown by [listCameras] while set.
  Object? listError;

  /// Thrown by [open] while set.
  Object? openError;

  int lists = 0;
  final List<String> opened = [];

  @override
  Future<List<CameraDevice>> listCameras() async {
    lists++;
    if (listError case final e?) throw e;
    return [for (final c in cameras) c.device];
  }

  @override
  Future<CameraSource> open(
    CameraDevice device,
    Duration Function() preRoll,
  ) async {
    opened.add(device.id);
    if (openError case final e?) throw e;
    return cameras.firstWhere((c) => c.id == device.id);
  }
}

FakeCameraBackend openFakes(List<FakeCameraSource> cameras) =>
    FakeCameraBackend(cameras);

FakeCameraBackend get noCameras => FakeCameraBackend([]);

/// The in-memory storage backend completes its work on timers, which widget
/// tests only run when fake time advances.
Future<void> settleStorage(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 1));

/// Stands in for the browser: "recordings" at a URL are the URL's bytes,
/// and restored recordings get a recognizable URL.
Future<Uint8List> fakeReadBytes(String url) async =>
    Uint8List.fromList(url.codeUnits);

String fakeCreateUrl(Uint8List bytes, String mimeType) =>
    'restored:${String.fromCharCodes(bytes)}';

const fakeMediaIo = MediaIo(readBytes: fakeReadBytes, createUrl: fakeCreateUrl);

/// Opens the Events tab (a no-op if it's already showing).
Future<void> showEvents(WidgetTester tester) async {
  if (find.byKey(const Key('events-page')).evaluate().isNotEmpty) return;
  await tester.tap(find.byTooltip('Events'));
  await tester.pumpAndSettle();
}

/// Turns the Monitoring tab's grouped mode off (on by default), so each
/// event shows once, newest first.
Future<void> ungroupEvents(WidgetTester tester) async {
  final toggle = find.byKey(const Key('events-grouped'));
  if (tester.widget<IconButton>(toggle).isSelected != true) return;
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

/// Turns on the Monitoring tab's "Show system events" toggle (off by
/// default outside DEV), so plain events such as "Application started" show.
Future<void> revealSystemEvents(WidgetTester tester) async {
  final chip = find.byKey(const Key('show-system-events'));
  if (tester.widget<IconButton>(chip).isSelected ?? false) return;
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// Goes to the Camera tab, presses Clip, waits for the events to publish
/// (up to CameraRig.pastWait), then shows the Events tab.
Future<void> clipAndShowEvents(WidgetTester tester) async {
  if (find.byKey(const Key('clip')).evaluate().isEmpty) {
    await tester.tap(find.byTooltip('Cams'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('clip')));
  await tester.pump(CameraRig.pastWait);
  await tester.pumpAndSettle();
  await settleStorage(tester);
  await showEvents(tester);
}

/// Sign-in without Google: signIn() signs in as [account].
class FakeAuthService extends AuthService {
  FakeAuthService({
    this.account = const AuthUser(
      id: '1',
      email: 'ana@example.com',
      name: 'Ana',
    ),
    bool signedIn = false,
  }) : _user = signedIn ? account : null;

  /// Already signed in at launch (a restored session).
  FakeAuthService.signedIn() : this(signedIn: true);

  final AuthUser account;
  AuthUser? _user;
  int _refreshes = 0;

  @override
  bool get checking => false;

  @override
  AuthUser? get user => _user;
  @override
  String? get idToken => _user == null
      ? null
      : 'id-token-${_user!.id}${_refreshes == 0 ? '' : '-r$_refreshes'}';

  /// A silent sign-in that renews the ID token for the same user.
  void refreshToken() {
    _refreshes++;
    notifyListeners();
  }

  /// A change that leaves the user and token as they were.
  void notify() => notifyListeners();
  @override
  bool get available => true;
  @override
  String? get unavailableReason => null;
  @override
  String? get error => _error;
  String? _error;

  /// A sign-in that fails with [error].
  void fail(String error) {
    _error = error;
    notifyListeners();
  }

  @override
  Future<void> init() async {}
  @override
  Future<void> signIn() async {
    _user = account;
    notifyListeners();
  }

  /// Sign in with Apple offered (iOS).
  bool apple = false;

  /// Sign in with Apple's taps.
  int appleSignIns = 0;

  @override
  bool get appleAvailable => apple;

  @override
  Future<void> signInWithApple() async {
    appleSignIns++;
    _user = account;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _user = null;
    notifyListeners();
  }

  @override
  Widget? buildSignInButton() => null;
}

/// Records uploads; can be told to fail.
class FakeCloudBackend implements CloudBackend, DeviceRegistry {
  /// The profile's devices, as sessions give them (null: not listed).
  DeviceSlots? deviceSlots;

  /// The devices taken out of [deviceSlots], in order.
  final removedDevices = <String>[];

  @override
  Future<DeviceSlots?> removeDevice(String idToken, String device) async {
    removedDevices.add(device);
    final slots = deviceSlots;
    if (slots == null) return null;
    return deviceSlots = DeviceSlots(
      limit: slots.limit,
      devices: [
        for (final d in slots.devices)
          if (d != device) d,
      ],
    );
  }

  final uploads = <String, ({Uint8List bytes, String contentType})>{};

  /// When each object was last written (S3's time), by [now].
  final modified = <String, DateTime>{};

  /// S3's clock.
  DateTime Function() now = () => DateTime.now().toUtc();

  /// The keys deleted, relative to the folder, in order.
  final deletes = <String>[];

  /// Thrown by every delete() while set.
  Object? failDelete;

  /// When the folder's media was first sealed: the time of its
  /// `encryption.json` marker, kept apart from [uploads]. Long ago by
  /// default, so nothing is purged; null, no marker yet (the next pass
  /// writes it, at [now]).
  DateTime? sealedSince = DateTime.utc(2000);

  static const String markerKey = 'encryption.json';
  final tokens = <String>[];
  final downloads = <String>[];

  /// The prefix of each listing, in order ('' is the whole folder).
  final listings = <String>[];
  int resets = 0;

  /// The folder sessions use (the profile's identity); a link changes it.
  String prefix = 'us-east-1:identity';

  /// The credentials sessions give live sync.
  AwsCredentials? credentials = const AwsCredentials(
    accessKeyId: 'AKIDEXAMPLE',
    secretAccessKey: 'secret',
    sessionToken: 'token',
  );

  /// Thrown by the next connect(), once.
  Object? failConnect;

  /// Thrown by the next put(), once.
  Object? failPut;

  /// Thrown by every put() while set.
  Object? failEveryPut;

  /// Thrown by the next get() of each key (relative to the folder), once.
  final failGetsOnce = <String, Object>{};

  /// Awaited by each get() before it reads (relative key): to act while a
  /// pass downloads.
  Future<void> Function(String key)? beforeGet;

  /// Thrown by every connect() while set (the network is down).
  Object? offline;

  /// Whether a get() of a missing key answers 403 AccessDenied rather
  /// than 404.
  bool missingDenied = false;

  /// Keys whose download fails (relative to the folder), while listed.
  final failGets = <String>{};

  /// Keys archived in S3 Glacier Deep Archive (relative to the folder):
  /// listed, but a get() answers 403 `InvalidObjectState`, as S3 does.
  final archived = <String>{};

  /// What S3 answers a GET of an archived object.
  static final archivedError = S3Exception(
    403,
    '<?xml version="1.0" encoding="UTF-8"?>\n<Error><Code>InvalidObjectState'
    '</Code><Message>The operation is not valid for the object\'s storage '
    'class</Message><StorageClass>DEEP_ARCHIVE</StorageClass></Error>',
  );

  /// The keys uploaded as streams (recordings), in order.
  final streamed = <String>[];

  /// While set, connect() waits for it (counting the waits in [held]).
  Completer<void>? holdConnect;
  int held = 0;

  /// Awaited by each put() before it stores (relative key): to hold one
  /// up.
  Future<void> Function(String key)? beforePut;

  @override
  Future<CloudSession> connect(String idToken) async {
    tokens.add(idToken);
    if (holdConnect case final hold?) {
      held++;
      await hold.future;
    }
    if (offline case final e?) throw e;
    if (failConnect case final e?) {
      failConnect = null;
      throw e;
    }
    return FakeCloudSession(this);
  }

  @override
  void reset() => resets++;
}

class FakeCloudSession implements CloudSession, DeviceSlotsSession {
  FakeCloudSession(this.backend);

  final FakeCloudBackend backend;

  @override
  late final DeviceSlots? deviceSlots = backend.deviceSlots;

  @override
  late final String prefix = backend.prefix;

  @override
  AwsCredentials? get credentials => backend.credentials;

  @override
  Future<void> put(String key, Uint8List bytes, String contentType) async {
    if (backend.failPut case final e?) {
      backend.failPut = null;
      throw e;
    }
    if (backend.failEveryPut case final e?) throw e;
    await backend.beforePut?.call(key);
    backend.uploads['$prefix/$key'] = (bytes: bytes, contentType: contentType);
    backend.modified['$prefix/$key'] = backend.now();
  }

  @override
  Future<bool> putIfNew(String key, Uint8List bytes, String contentType) async {
    if (key == FakeCloudBackend.markerKey) {
      if (backend.sealedSince != null) return false;
      backend.sealedSince = backend.now();
      return true;
    }
    if (backend.uploads.containsKey('$prefix/$key')) return false;
    await put(key, bytes, contentType);
    return true;
  }

  /// Not counted in [FakeCloudBackend.listings].
  @override
  Future<Map<String, DateTime>> listModified([String under = '']) async {
    if (under == FakeCloudBackend.markerKey) {
      return {under: ?backend.sealedSince};
    }
    return {
      for (final key in backend.uploads.keys)
        if (key.startsWith('$prefix/$under'))
          key.substring(prefix.length + 1):
              backend.modified[key] ?? DateTime.utc(2000),
    };
  }

  @override
  Future<void> delete(String key) async {
    if (backend.failDelete case final e?) throw e;
    backend.deletes.add(key);
    backend.uploads.remove('$prefix/$key');
    backend.modified.remove('$prefix/$key');
  }

  @override
  Future<void> putStream(
    String key,
    Stream<List<int>> body,
    int length,
    String contentType,
  ) async {
    final bytes = Uint8List.fromList([
      for (final chunk in await body.toList()) ...chunk,
    ]);
    if (bytes.length != length) throw StateError('Length $length is wrong');
    backend.streamed.add(key);
    await put(key, bytes, contentType);
  }

  @override
  Future<List<String>> list([String under = '']) async {
    backend.listings.add(under);
    return [
      for (final key in backend.uploads.keys)
        if (key.startsWith('$prefix/$under')) key.substring(prefix.length + 1),
    ];
  }

  @override
  Future<Map<String, String>> listETags([String under = '']) async => {
    for (final key in await list(under))
      key: CloudSync.etagOf(backend.uploads['$prefix/$key']!.bytes),
  };

  @override
  Future<Uint8List> get(String key) async {
    backend.downloads.add(key);
    await backend.beforeGet?.call(key);
    if (backend.failGetsOnce.remove(key) case final e?) throw e;
    if (backend.failGets.contains(key)) throw StateError('Failed $key');
    if (backend.archived.contains(key) &&
        backend.uploads.containsKey('$prefix/$key')) {
      throw FakeCloudBackend.archivedError;
    }
    final object = backend.uploads['$prefix/$key'];
    if (object == null) {
      // As S3 answers a role that may list the folder; or, with
      // [missingDenied], one that may not.
      throw backend.missingDenied
          ? S3Exception(403, '<Code>AccessDenied</Code>')
          : S3Exception(404, '<Code>NoSuchKey</Code>');
    }
    return object.bytes;
  }
}

/// rbacr and the auth API without HTTP: answers [roles] (changeable), or
/// throws [error]. Records the tokens it was asked about. By default a
/// premium member, who syncs with the cloud; `[userRole]` alone is a free
/// one. Like rbacr, it gives nobody roles while [maintenance] is on.
class FakeRolesClient implements RolesClient {
  FakeRolesClient([this.roles = const [userRole, premiumRole]]);

  /// No roles: signed-in users only see their account and sign-up.
  FakeRolesClient.none() : this(const []);

  List<String> roles;

  /// The profile ID `GET /api/auth/profile` answers with.
  String? profile = 'automatic_paranoid_axolotl';

  /// Whether the profile's owner is premium, as the auth API says; null:
  /// it doesn't say.
  bool? ownerPremium;
  Object? error;
  final tokens = <String>[];

  /// What `GET /api/auth/anonymous` says; RBAC by default.
  ExecutionMode mode = ExecutionMode.rbac;

  /// What `GET /api/auth/anonymous` says is set.
  ApiSettings settings = (oidc: null, aws: null, rbacr: null);

  /// Whether rbacr says Presence's system is in maintenance; asking fails
  /// with [maintenanceError] when set. [maintenanceTokens] records who asked.
  bool inMaintenance = false;
  Object? maintenanceError;
  final maintenanceTokens = <String>[];

  /// Makes the start check fail (the API is unreachable).
  Object? anonymousError;
  int anonymousCalls = 0;

  @override
  Future<UserAccess> fetch(String idToken) async {
    tokens.add(idToken);
    if (error case final e?) throw e;
    return (
      roles: inMaintenance ? const <String>[] : roles,
      profile: profile,
      ownerPremium: ownerPremium,
    );
  }

  @override
  Future<AnonymousAccess> anonymous() async {
    anonymousCalls++;
    if (anonymousError case final e?) throw e;
    return (
      mode: mode,
      roles: mode == ExecutionMode.dev
          ? const [anonymousRole, userRole, adminRole, rootRole, premiumRole]
          : const [anonymousRole],
      settings: settings,
    );
  }

  @override
  Future<bool> maintenance(String idToken) async {
    maintenanceTokens.add(idToken);
    if (maintenanceError case final e?) throw e;
    return inMaintenance;
  }
}

/// A voucher as [FakeRbacrClient] keeps it: [discount] percent off, and
/// whether it's [active] (not started, expired, used up or disabled
/// otherwise).
typedef FakeVoucher = ({int discount, bool active});

/// rbacr's self-service routes in memory: [vouchers] by code; [redeemed]
/// records the codes redeemed, and [onRedeem] runs after a valid one (e.g.
/// to grant the role). [me] answers `GET /api/me`.
class FakeRbacrClient implements RbacrClient {
  Object? error;
  final vouchers = <String, FakeVoucher>{};
  final redeemed = <String>[];
  void Function(String code)? onRedeem;
  RbacrMe answer = (email: 'ana@example.com', root: false, roles: const {});
  bool inMaintenance = false;

  @override
  Future<RbacrMe> me(String idToken) async {
    if (error case final e?) throw e;
    return answer;
  }

  @override
  Future<bool> maintenance(String idToken) async {
    if (error case final e?) throw e;
    return inMaintenance;
  }

  @override
  Future<void> redeem(String idToken, String code) async {
    if (error case final e?) throw e;
    final key = code.trim().toUpperCase();
    final voucher = vouchers[key];
    if (voucher == null) throw RolesException(404);
    if (!voucher.active || redeemed.contains(key)) throw RolesException(409);
    if (voucher.discount < 100) {
      throw PaymentRequiredException(voucher.discount);
    }
    redeemed.add(key);
    onRedeem?.call(key);
  }
}

/// A profile kept in memory: [members] (the owner first), the [codes]
/// that link to it, and what [link] and [unlink] were asked.
class FakeProfileClient implements ProfileClient {
  FakeProfileClient([List<ProfileAccount>? members])
    : members =
          members ??
          [
            const ProfileAccount(
              email: 'ana@example.com',
              owner: true,
              current: true,
            ),
          ];

  List<ProfileAccount> members;
  final codes = <String>[];
  final linked = <String>[];
  final unlinked = <String>[];

  /// The profile [link] joins.
  List<ProfileAccount> joins = const [
    ProfileAccount(email: 'ana@nu01.com', owner: true, current: false),
    ProfileAccount(email: 'ana@example.com', owner: false, current: true),
  ];
  Object? error;

  @override
  Future<List<ProfileAccount>> accounts(String idToken) async {
    if (error case final e?) throw e;
    return members;
  }

  /// The stream keys made, by device.
  final streamKeys = <String, String>{};

  @override
  Future<StreamKey> streamKey(String idToken, String device) async {
    if (error case final e?) throw e;
    final key = 'psk_${'k' * 42}${streamKeys.length}';
    streamKeys[device] = key;
    return StreamKey(
      profile: 'automatic_paranoid_axolotl',
      device: device,
      key: key,
    );
  }

  @override
  Future<LinkCode> linkCode(String idToken) async {
    if (error case final e?) throw e;
    codes.add('ABCD-EFGH');
    return LinkCode(code: 'ABCD-EFGH', expiresAt: DateTime.utc(2030));
  }

  @override
  Future<List<ProfileAccount>> link(String idToken, String code) async {
    if (error case final e?) throw e;
    if (ownData case final events?) {
      throw LinkHasOwnData(events: events);
    }
    linked.add(code);
    return members = joins;
  }

  /// When set, [link] refuses: the account has this many events of its own.
  int? ownData;

  /// The join under way ([listing]'s), and how many more [join] calls it
  /// takes to finish: 0 finishes at the first.
  PendingJoin? joining;
  int joinRoundsLeft = 0;

  /// The profile [join] joins.
  String joinedProfile = 'huge_wavy_darter';

  /// Each [join]: its code and data.
  final joined = <(String, LinkData)>[];

  @override
  Future<ProfileListing> listing(String idToken) async => ProfileListing(
    profile: 'automatic_paranoid_axolotl',
    accounts: await accounts(idToken),
    joining: joining,
  );

  @override
  Future<ProfileJoin> join(
    String idToken,
    String code,
    LinkData data, {
    int rounds = 30,
  }) async {
    if (error case final e?) throw e;
    joined.add((code, data));
    if (joinRoundsLeft > 0) {
      joinRoundsLeft--;
      joining ??= PendingJoin(profile: joinedProfile, data: data);
      return const ProfileJoin(complete: false);
    }
    joining = null;
    ownData = null;
    return ProfileJoin(profile: joinedProfile, accounts: members = joins);
  }

  /// The profiles [deleteAccount] was asked to delete the account of.
  final deletedAccounts = <String>[];

  @override
  Future<AccountDeletion> deleteAccount(
    String idToken,
    String profile, {
    int rounds = 20,
  }) async {
    if (error case final e?) throw e;
    deletedAccounts.add(profile);
    final owner = members.any((a) => a.owner && a.current);
    final accounts = owner ? members.length : 1;
    members = [];
    return AccountDeletion(
      profile: profile,
      wholeProfile: owner,
      accounts: accounts,
    );
  }

  @override
  Future<List<ProfileAccount>> unlink(String idToken, String email) async {
    if (error case final e?) throw e;
    unlinked.add(email);
    return members = [
      for (final a in members)
        if (a.email != email) a,
    ];
  }
}

/// A device without positioning: every reading fails at once, so nothing
/// waits on the platform's location plugin (which tests don't have).
class NoLocation implements Locator {
  @override
  Future<({double latitude, double longitude, double? accuracy})> locate() =>
      Future.error(const LocationUnavailable('Location is off'));
}

/// Scrolls the Settings list until [finder] is built and on screen. It
/// drags at the list's left edge, outside the location map (a drag on the
/// map moves the map, not the list).
Future<void> scrollSettingsTo(WidgetTester tester, Finder finder) async {
  final list = find.byKey(const Key('settings-page'));
  for (var i = 0; i < 30 && finder.evaluate().isEmpty; i++) {
    final rect = tester.getRect(list);
    await tester.dragFrom(
      Offset(rect.left + 4, rect.center.dy),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
  }
  // Centered, so what's just above and below shows too.
  final scrolled = Scrollable.ensureVisible(
    tester.element(finder),
    alignment: 0.5,
  );
  await tester.pumpAndSettle();
  await scrolled;
}

/// Feedback and Help conversations kept in memory, by email; the signed-in
/// member is [me]. [error] makes every call throw it.
class FakeFeedbackClient implements FeedbackClient {
  FakeFeedbackClient({this.me = 'ana@example.com'});

  final String me;
  final conversations = <String, List<FeedbackMessage>>{};
  final names = <String, String>{};
  Object? error;

  @override
  Future<List<FeedbackMessage>> mine(String idToken) async {
    if (error case final e?) throw e;
    return List.of(conversations[me] ?? const []);
  }

  @override
  Future<FeedbackMessage> send(String idToken, String message) async {
    if (error case final e?) throw e;
    final sent = FeedbackMessage(
      fromAdmin: false,
      message: message,
      sentAt: DateTime.now().toUtc(),
    );
    (conversations[me] ??= []).add(sent);
    return sent;
  }

  @override
  Future<List<FeedbackThread>> threads(String idToken) async {
    if (error case final e?) throw e;
    return [
      for (final MapEntry(key: email, value: messages)
          in conversations.entries.toList().reversed)
        FeedbackThread(
          // The fake's conversations are keyed by the member's email.
          conversation: email,
          email: email,
          name: names[email] ?? '',
          messages: List.of(messages),
        ),
    ];
  }

  @override
  Future<FeedbackMessage> reply(
    String idToken,
    String email,
    String message,
  ) async {
    if (error case final e?) throw e;
    final reply = FeedbackMessage(
      fromAdmin: true,
      by: me,
      message: message,
      sentAt: DateTime.now().toUtc(),
    );
    (conversations[email] ??= []).add(reply);
    return reply;
  }
}
