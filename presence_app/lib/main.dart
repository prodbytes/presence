import 'dart:async';
import 'dart:typed_data';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:idb_shim/idb_shim.dart' show IdbFactory;

import 'app_log.dart';
import 'battery.dart';
import 'auth/api_config.dart';
import 'barrel_roll.dart';
import 'auth/auth_service.dart';
import 'auth/google_auth_service.dart';
import 'auth/rbacr_client.dart';
import 'feedback/feedback_client.dart';
import 'auth/payments_client.dart';
import 'auth/store_billing.dart';
import 'auth/profile_client.dart';
import 'auth/roles_service.dart';
import 'auth/account_sheet.dart' show profileDeviceDetails;
import 'blink_settings.dart' show BlinkSettings;
import 'camera_feeds.dart';
import 'camera_removal.dart';
import 'delete_device.dart' show DeviceDeleted;
import 'copies_badge.dart';
import 'cloud/cloud_config.dart';
import 'cloud/cloud_sync.dart';
import 'cloud/cognito.dart';
import 'cloud/event_copies.dart';
import 'cloud/live_mqtt.dart';
import 'cloud/live_sync.dart';
import 'cloud/s3.dart';
import 'config.dart';
import 'consent/consent_screen.dart';
import 'event_details.dart';
import 'cameras/cameras.dart';
import 'clips/clip_thumbnail.dart';
import 'device_memory.dart';
import 'events.dart';
import 'home/home_screen.dart';
import 'home_tabs.dart';
import 'identity/join_link.dart';
import 'identity/launch_url.dart';
import 'location/device_location.dart';
import 'maintenance.dart';
import 'l10n/l10n.dart';
import 'recognition/cloud_recognition.dart';
import 'recognition/recognizer.dart';
import 'screen_off.dart';
import 'tab_memory.dart';
import 'storage/media_platform.dart';
import 'storage/media_store.dart';
import 'storage/persistence.dart';
import 'notify/notifier.dart';
import 'subject_watch.dart';
import 'storage/retention.dart';
import 'theme.dart';

export 'home/camera_mode_menu.dart' show CameraMode;
export 'home/camera_messages.dart' show CameraMessage, CameraMessagePill;
export 'home/clip_button.dart'
    show ClipButton, ClipButtonColors, ClipButtonStatus, ClipTone;
export 'home/dev_mode_label.dart' show DevModeLabel;
export 'home/home_screen.dart' show HomeScreen;
export 'home_tabs.dart' show HomeTab;

void main() {
  // Everything the app logs also goes to the admins' Log tab.
  AppLog.capture(() {
    WidgetsFlutterBinding.ensureInitialized();
    // On Android, to files on the phone too, for debugging after the fact.
    AppLog.instance.persistToDevice();
    runApp(const PresenceApp());
  });
}

class PresenceApp extends StatefulWidget {
  const PresenceApp({
    super.key,
    this.cameras,
    this.storage,
    this.mediaIo,
    this.now,
    this.tabMemory,
    this.startTab,
    this.auth,
    this.cloud,
    this.live,
    this.rolesClient,
    this.rbacrClient,
    this.feedbackClient,
    this.profileClient,
    this.paymentsClient,
    this.storeClient,
    this.consentGiven = false,
    this.locator,
    this.mapTiles,
    this.battery,
    this.links,
    this.recognizer,
    this.cloudRecognition,
    this.screenOff,
  });

  /// Overrides the recognition API (used by tests); defaults to the real
  /// one when this build has cloud sync (premium profiles only).
  final CloudRecognitionClient? cloudRecognition;

  /// Overrides the Screen off button's screen control (used by tests);
  /// defaults to the platform's ([ScreenOff]).
  final ScreenOff? screenOff;

  /// Makes the recognizer that searches each new clip (used by tests, with
  /// fake models); defaults to [SubjectRecognizer] with the real ones.
  final SubjectRecognizer Function(
    AppEventBus bus,
    EventLog log,
    ConfigController config,
  )?
  recognizer;

  /// Overrides the links the app is opened with (used by tests); defaults
  /// to `app_links`: the page's address on web, App Links on Android.
  final Stream<Uri>? links;

  /// Skips the recording consent, as if this device had given it (used by
  /// tests). The app itself always checks storage.
  final bool consentGiven;

  /// Overrides the battery reading shown over the camera (used by tests).
  final BatteryReader? battery;

  /// Overrides the device's positioning (used by tests).
  final Locator? locator;

  /// Overrides the maps' tiles (used by tests); defaults to OpenStreetMap.
  final Widget? mapTiles;

  /// Overrides rbacr's self-service routes (the user's roles, maintenance
  /// mode and redeeming vouchers; used by tests); defaults to
  /// `RbacrConfig.baseUrl`'s, asked with the user's Google ID token.
  final RbacrClient? rbacrClient;

  /// Overrides Feedback and Help (used by tests); defaults to its DynamoDB
  /// table, with the profile's credentials (`DynamoFeedbackClient`).
  final FeedbackClient? feedbackClient;

  /// Overrides the profile routes (used by tests); defaults to
  /// `/api/auth/profile`.
  final ProfileClient? profileClient;

  /// Overrides the payments API (used by tests); defaults to
  /// `/api/payments/links`.
  final PaymentsClient? paymentsClient;

  /// Overrides the payments API's store routes (tests); defaults to
  /// `/api/payments/store`.
  final StoreClient? storeClient;

  /// Overrides where roles come from (used by tests); defaults to rbacr's
  /// `GET /api/me` with the auth API's `GET /api/auth/profile`.
  final RolesClient? rolesClient;

  /// Overrides cloud uploads (used by tests); defaults to Cognito + S3
  /// when `CloudConfig` is set, and none otherwise.
  final CloudBackend? cloud;

  /// Overrides live sync (used by tests); defaults to AWS IoT Core when the
  /// build has its endpoint (`IOT_ENDPOINT`), and none otherwise.
  final LiveSync? live;

  /// Overrides the clock (used by tests).
  final DateTime Function()? now;

  /// Overrides where the open tab is remembered across refreshes (used by
  /// tests).
  final TabMemory? tabMemory;

  /// Overrides the tab the app opens on (used by tests); defaults to the
  /// platform's ([HomeTab.platformStart]).
  final HomeTab? startTab;

  /// Overrides sign-in (used by tests); defaults to Google.
  final AuthService? auth;

  /// Overrides camera access (used by tests); defaults to the device's.
  final CameraBackend? cameras;

  /// Where app data is saved (used by tests); defaults to IndexedDB on web.
  final IdbFactory? storage;

  /// Overrides reading and replaying stored recordings (used by tests).
  final MediaIo? mediaIo;

  @override
  State<PresenceApp> createState() => _PresenceAppState();
}

class _PresenceAppState extends State<PresenceApp> {
  // Owned above MaterialApp so every route can publish to the bus, and so
  // history, settings and open cameras outlive any single screen.
  final _bus = AppEventBus();
  final _config = ConfigController();
  late final _screenOff = widget.screenOff ?? ScreenOff();
  late final EventLog _log;
  late final Persistence _persistence;

  /// Who holds a copy of each event (this device, the cloud, the profile's
  /// other devices), for the copies count on event cards.
  late final EventCopies _copies = EventCopies(store: _persistence.store);
  late final EventRetention _retention;
  late final CameraRig _rig;
  late final LocationController _location;
  late final SubjectRecognizer _recognizer;

  /// Cloud recognition (premium): keeps the profile's model trained.
  CloudTrainer? _trainer;

  @override
  void initState() {
    super.initState();
    // Subscribe before publishing: a broadcast stream drops events that
    // have no listener yet.
    _log = EventLog(_bus.stream);
    _auth = widget.auth ?? GoogleAuthService();
    // The signed-in account's profile, as the auth API answers.
    _roles = RolesService(
      auth: _auth,
      client:
          widget.rolesClient ??
          HttpRolesClient(ApiConfig.baseUrl, rbacr: _rbacr),
      // rbacr's maintenance mode reaches a running app within a minute
      // (rbacr isn't AWS)...
      maintenanceCheckInterval: const Duration(minutes: 1),
      // ...while the auth API (Lambda, in AWS) is asked whether it answers
      // every 15 min, on resume and soon after a failure.
      apiCheckInterval: const Duration(minutes: 15),
    );
    _lifecycle = AppLifecycleListener(onResume: _roles.onResume);
    // The subjects watched from the event cards: notified here when one
    // arrives or is missing.
    _watcher = SubjectWatcher(
      log: _log,
      config: _config,
      notifier: Notifier.platform(),
      l10n: () => SubjectWatcher.l10nFor(_config.config.language.locale),
      profileOf: () => _roles.profile,
      now: widget.now,
      onAlert: (title, body) => _messenger.currentState?.showSnackBar(
        SnackBar(content: Text('$title. $body')),
      ),
    );
    _payments = PaymentsService(
      auth: _auth,
      client: widget.paymentsClient ?? HttpPaymentsClient(ApiConfig.baseUrl),
    );
    // Premium in the App Store or Google Play, on iOS and Android only;
    // a verified purchase checks the roles again, so the app turns Premium.
    if (PurchaseChannel.current.isStore) {
      _store = StoreBilling(
        auth: _auth,
        client: widget.storeClient ?? HttpStoreClient(ApiConfig.baseUrl),
        channel: PurchaseChannel.current,
        onVerified: _roles.refresh,
      );
    }
    final mediaIo = widget.mediaIo;
    _persistence = Persistence(
      factory: widget.storage != null
          ? Future.value(widget.storage)
          : newDefaultIdbFactory(),
      bus: _bus,
      config: _config,
      // Each event records who is signed in, and belongs to their
      // profile; none signed out.
      currentUser: () => _auth.user?.id,
      currentProfile: () => _roles.profile,
      // And records where the device is.
      currentLocation: () => _location.location,
      now: widget.now,
      mediaStore: mediaIo == null
          ? null
          : (store) => IdbMediaStore(store, mediaIo),
    );
    // Missing or black thumbnails made again from the recordings, where
    // this platform can read them.
    final thumbnails = ThumbnailMaker();
    if (thumbnails.supported) _persistence.thumbnails = thumbnails;
    _location = LocationController(
      locator: widget.locator ?? DeviceLocator(),
      load: _persistence.loadLocation,
      save: _persistence.saveLocation,
      now: widget.now,
    );
    _location.init().ignore();
    // This device's memory: on its events (the device list), and too
    // little of it keeps recognition off here.
    deviceMemoryMb().then((mb) {
      if (!mounted || mb == null) return;
      _persistence.memoryMb = mb;
      _recognizer.totalMemoryMb = mb;
    }).ignore();
    // The devices whose events were hidden here (the Profile tab).
    _persistence.loadHiddenDevices().then((hidden) {
      if (mounted) _log.hiddenDevices = {...hidden, ..._log.hiddenDevices};
    }).ignore();
    // And those deleted from the list keeping their videos.
    _persistence.loadRemovedDevices().then((removed) {
      if (mounted) _log.removedDevices = {...removed, ..._log.removedDevices};
    }).ignore();
    // Settings restored from the cloud include the location set on the map.
    _persistence.onRemoteLocation = _location.applyRemote;
    // Cloud recognition, for premium profiles, in builds with cloud sync.
    final cloudRecognition =
        widget.cloudRecognition ??
        (CloudConfig.enabled
            ? HttpCloudRecognitionClient(ApiConfig.baseUrl)
            : null);
    // Finds the subjects on each new clip once it's recorded (and asks
    // cloud recognition too, for a premium profile with a trained model),
    // and, for a premium profile, the breeds and coats of its pets.
    _recognizer =
        widget.recognizer?.call(_bus, _log, _config) ??
        SubjectRecognizer(
          bus: _bus,
          log: _log,
          config: _config,
          cloud: cloudRecognition == null
              ? null
              : CloudIdentifier(
                  auth: _auth,
                  roles: _roles,
                  config: _config,
                  client: cloudRecognition,
                ),
          describer: cloudRecognition == null
              ? null
              : CloudDescriber(
                  auth: _auth,
                  roles: _roles,
                  client: cloudRecognition,
                ),
        );
    // Trains the profile's cloud model when there's enough new: checked
    // when the app starts premium, and every 24 h.
    // Only where the models run: a label's crop needs them (an iPhone's
    // check sent none and trained an empty model).
    if (cloudRecognition != null && _recognizer.supported) {
      _trainer = CloudTrainer(
        auth: _auth,
        roles: _roles,
        log: _log,
        config: _config,
        client: cloudRecognition,
        crop: _recognizer.cloudCrop,
        now: widget.now == null
            ? null
            : () => widget.now!().millisecondsSinceEpoch,
      )..start();
    }
    _bus.publish(AppEvent.appStarted());
    _auth.addListener(_onAuthChanged);
    _rig = CameraRig(
      backend: widget.cameras ?? DeviceCameras(),
      config: _config,
      bus: _bus,
      now: widget.now,
    );
    _auth.init().ignore();
    _roles.addListener(_onProfileChanged);
    final cloud = _cloud =
        widget.cloud ??
        (CloudConfig.enabled
            ? AwsCloudBackend(
                cognito: CognitoCredentials(
                  region: CloudConfig.region,
                  api: ApiConfig.baseUrl,
                  // Each device takes its place among the profile's.
                  deviceId: () => _persistence.deviceId,
                ),
                bucket: S3Bucket(
                  bucket: CloudConfig.userDataBucket,
                  region: CloudConfig.region,
                  endpoint: CloudConfig.awsEndpoint,
                ),
              )
            : null);
    _sync = cloud == null
        ? null
        : CloudSync(
            auth: _auth,
            // Only users with a role sync.
            roles: _roles,
            backend: cloud,
            now: widget.now,
            store: _persistence.store,
            media: _persistence.media,
            changes: _persistence.changes,
            // Not what the device deletes as too old.
            keep: () => _config.config.history.keep,
            // And this device's settings, kept per device.
            settings: _persistence,
            copies: _copies,
            // Events reach the profile's other devices within a second
            // (AWS IoT Core), when this build has its endpoint.
            live:
                widget.live ??
                (CloudConfig.iotEndpoint.isEmpty
                    ? null
                    : LiveSync(
                        endpoint: CloudConfig.iotEndpoint,
                        region: CloudConfig.region,
                        stage: CloudConfig.liveStage,
                        connect: MqttLiveConnection.connect,
                      )),
            // Clips and events fetched from the cloud after sign-in join the
            // local history, like a restore from IndexedDB.
            // A Capture all request from another device takes a clip here.
            onRemote: (remote) async {
              final events = await _persistence.importRemote(
                events: remote.events,
                clips: remote.clips,
                awaitClips: remote.live,
              );
              _log.addHistory(events);
              // Clips that events from live sync were waiting for.
              await _persistence.showArrivedClips(remote.clips, _log);
              // Clips nobody searched for subjects (a streamer's, an older
              // iPhone build's) are recognized by one device that can,
              // once with their clip: here, when it's this one's turn.
              final arrived = {for (final c in remote.clips) c['eventId']};
              _recognizer.recognizeSynced([
                ...events,
                ..._log.events.where((e) => arrived.contains(e.id)),
              ]);
              // Events changed on another device: their tags as they are
              // there now, on screen too.
              await _persistence.updateFromRemote(remote.updated, _log.events);
              _rig.answerCaptureAll(events, deviceId: _deviceId);
            },
          );
    // How live sync connects (the Connect to live sync setting, for this
    // user's roles: admins always connected, others at most every 30 s):
    // now, and at once whenever it changes (or is restored) or the roles
    // do (sign-in, a role granted or taken, sign-out). The saved setting
    // is left as it is.
    if (_sync?.live case final live?) {
      void applyLive() => live.config = _config.config.live.effective(
        isAdmin: _roles.isAdmin,
        isPremium: _roles.isPremium,
      );
      applyLive();
      _config.addListener(applyLive);
      _roles.addListener(applyLive);
      // Devices heard from over live sync count in the synced clips'
      // elections (who recognizes each).
      _recognizer.seenOf = live.seenOf;
    }
    // Only the events of the devices that show (a free profile's first
    // two): whenever the profile's devices or this device's ID are known
    // again. A device the list doesn't know yet, while there's room, asks
    // for it again.
    if (_sync case final sync?) {
      sync.addListener(_applyDeviceSlots);
      _log.addListener(_noticeDevices);
    }
    // A clip fetched from the cloud plays before its recording has come
    // down: it's downloaded then.
    _persistence.fetchMissingMedia = _sync?.fetchRecording;
    _persistence.attachRig(_rig);
    // The events list shows it's loading more while the history restores,
    // and while syncing fetches it from the cloud.
    _log.loadingWhile(_persistence.restore(_log)).catchError((Object e) {
      debugPrint('Presence: could not restore saved data: $e');
    });
    if (_sync case final sync?) {
      sync.addListener(_applyFetching);
    }
    // Deletes events older than the History setting: now, once the history
    // is restored, and every 3 h.
    _retention = EventRetention(
      delete: _persistence.deleteEventsBefore,
      config: _config,
      now: widget.now,
    )..start();
    _persistence.deviceId.then((id) {
      _copies.deviceId = id;
      // Which synced clips this device recognizes (one device each).
      _recognizer.deviceId = id;
      if (mounted) setState(() => _deviceId = id);
      _applyDeviceSlots();
    }, onError: (Object e) => debugPrint('Presence: no device ID: $e'));
    _checkConsent();
    requestPersistentStorage().ignore();
    // Opened with a link to add this device: the first one, and any while
    // running.
    _links = (widget.links ?? AppLinks().uriLinkStream).listen((uri) {
      final join = JoinLink.parse(uri);
      if (join != null && mounted) setState(() => _join = join);
    }, onError: (Object e) => debugPrint('Presence: no launch link: $e'));
  }

  StreamSubscription<Uri>? _links;

  /// Shows only the events of the devices the profile's slots show from
  /// this one (`DeviceSlots.visibleFrom`); all of them without slots.
  void _applyDeviceSlots() {
    final slots = _sync?.deviceSlots;
    final device = _deviceId;
    _log.visibleDevices = slots == null || device == null
        ? null
        : slots.visibleFrom(device);
  }

  /// The profile's devices in the log, for the sync to see whether one is
  /// new to its slots ([CloudSync.noticeDevices]).
  void _noticeDevices() {
    final sync = _sync;
    final profile = _roles.profile;
    if (sync?.deviceSlots == null || profile == null) return;
    sync!.noticeDevices({
      for (final e in _log.events)
        if (e.profileId == profile) ?e.deviceId,
    });
  }

  /// The link this device was opened with to join a user's devices, until
  /// it's handled or dismissed.
  JoinLink? _join;

  /// Deletes another of the signed-in profile's devices: off the devices
  /// list, and with [events] its events too (`Persistence.deleteDevice`);
  /// nothing without a profile. A camera a streamer fetches is removed
  /// from it too ([removeCamera]). Returns how many events went, and
  /// whether a camera's streamer couldn't be told (it may come back).
  Future<DeviceDeleted> _deleteDevice(
    String deviceId, {
    required bool events,
  }) async {
    final profile = _roles.profile;
    if (profile == null) return (events: 0, cameraMayReturn: false);
    // A camera a streamer fetches: which, found before its events go.
    final os = profileDeviceDetails(
      _log.events,
      profileId: profile,
      thisDevice: _deviceId,
    ).where((d) => d.id == deviceId).firstOrNull?.os;
    final streamers = switch (_sync) {
      final sync? => BlinkSettings.streamersOf(_log, sync, profile, _deviceId),
      null => const <String>[],
    };
    var deleted = 0;
    if (events) {
      deleted = await _persistence.deleteDevice(deviceId, profileId: profile);
      // Nor is it counted as holding copies of the events left.
      _copies.forgetDevice(deviceId);
    }
    // Off the list here, until it has a newer event.
    final removed = {
      ..._log.removedDevices,
      deviceId: (widget.now ?? DateTime.now)(),
    };
    _log.removedDevices = removed;
    _persistence.saveRemovedDevices(removed).ignore();
    // No presence dot from before: it shows again only if it pings or
    // answers again.
    _sync?.live?.forget(deviceId);
    // And the next device takes its place among those that show.
    _sync?.releaseDevice(deviceId).ignore();
    // A camera stops being fetched, or its streamer would add it again.
    final camera = switch (_sync) {
      final sync? => await removeCamera(
        deviceId,
        os: os,
        streamers: streamers,
        putFile: sync.putDeviceFile,
        getFile: sync.getDeviceFile,
        now: (widget.now ?? DateTime.now)(),
      ),
      null when cameraIntegrations.containsKey(os) => CameraRemoval.notSent,
      null => CameraRemoval.none,
    };
    return (events: deleted, cameraMayReturn: camera == CameraRemoval.notSent);
  }

  /// Whether the sign-out under way is an account deletion's: its event
  /// then names no email ([_onAuthChanged]).
  bool _deletingAccount = false;

  /// Deletes the signed-in account at the auth API (a linked account
  /// leaves the profile; its owner deletes the whole profile and its cloud
  /// data), then signs out, so nothing syncs for the profile any more, and
  /// forgets the profile here (`Persistence.deleteProfile`: its events,
  /// clips and recordings, and its devices' keys) along with the devices
  /// hidden or taken off the list. When the API hasn't finished deleting
  /// the cloud folder, nothing here changes (asked again, it carries on).
  Future<AccountDeletion> _deleteAccount() async {
    final profile = _roles.profile;
    final token = _auth.idToken;
    if (profile == null || token == null) throw RolesException(401);
    final result = await _profiles.deleteAccount(token, profile);
    if (!result.complete) return result;
    _deletingAccount = true;
    try {
      await _auth.signOut();
    } finally {
      _deletingAccount = false;
    }
    final deleted = await _persistence.deleteProfile(profile);
    debugPrint(
      'Presence: deleted the account; $deleted records of $profile '
      'deleted on this device',
    );
    _log.hiddenDevices = const {};
    _persistence.saveHiddenDevices(const {}).ignore();
    _log.removedDevices = const {};
    _persistence.saveRemovedDevices(const {}).ignore();
    return result;
  }

  /// The signed-in account joined profile [to] from [from] with its own
  /// cloud data as [data] (Linked accounts): [from]'s folder moved into
  /// [to]'s, so this device's events of [from] become [to]'s
  /// (`Persistence.moveProfile`), or it was deleted, so they go too
  /// (`Persistence.deleteProfile`). Runs before the roles are checked
  /// again, so the claim of the new profile finds none of [from]'s left.
  Future<void> _joinedProfile(String? from, String to, LinkData data) async {
    if (from == null || from == to) return;
    final changed = switch (data) {
      LinkData.merge => await _persistence.moveProfile(from, to),
      LinkData.prune => await _persistence.deleteProfile(from),
    };
    debugPrint(
      'Presence: joined $to from $from (${data.name}); '
      '$changed records of $from changed on this device',
    );
  }

  /// Shows or hides [deviceId]'s events here, and remembers it.
  void _showDevice(String deviceId, bool shown) {
    final hidden = {..._log.hiddenDevices};
    shown ? hidden.remove(deviceId) : hidden.add(deviceId);
    _log.hiddenDevices = hidden;
    _persistence.saveHiddenDevices(hidden).ignore();
  }

  /// Deletes one event of the signed-in profile on every device
  /// (`Persistence.deleteEvent`); nothing without a profile (so not in
  /// DEV).
  Future<bool> _deleteEvent(AppEvent event) async {
    final profile = _roles.profile;
    if (profile == null) return false;
    final deleted = await _persistence.deleteEvent(
      event.id,
      profileId: profile,
    );
    // Nor is it counted among the copies any more.
    if (deleted) _copies.forget(event.id);
    return deleted;
  }

  /// Deletes [events] of the signed-in profile on every device at once
  /// (`Persistence.deleteEvents`: the events list's Delete all); nothing
  /// without a profile. How many it deleted.
  Future<int> _deleteEvents(List<AppEvent> events) async {
    final profile = _roles.profile;
    if (profile == null) return 0;
    final ids = {for (final e in events) e.id};
    final deleted = await _persistence.deleteEvents(ids, profileId: profile);
    // Nor are they counted among the copies any more.
    _copies.forgetAll(ids);
    return deleted;
  }

  /// [event] as a file of its own (`Persistence.exportEvent`): its card's
  /// Download.
  Future<Uint8List> _exportEvent(AppEvent event) =>
      _persistence.exportEvent(event.id);

  /// Takes in an event's file (`Persistence.importEvent`): the events
  /// list's Upload. The event joins the signed-in profile (none signed
  /// out, as in DEV) and shows; one already here shows as uploaded.
  Future<List<AppEvent>> _importEvent(Uint8List bytes) async {
    final events = await _persistence.importEvent(
      bytes,
      profileId: _roles.profile,
    );
    _log
      ..addHistory(events)
      ..replace(events);
    return events;
  }

  void _joinHandled() {
    clearLaunchQuery();
    setState(() => _join = null);
  }

  /// This device's ID, once storage has it.
  String? _deviceId;

  /// Whether this device gave its recording consent: null while checking,
  /// before anything shows. The cameras open (and record) only once it's
  /// given.
  bool? _consented;

  Future<void> _checkConsent() async {
    var given = widget.consentGiven;
    if (!given) {
      try {
        given = await _persistence.hasConsent();
      } catch (e) {
        // Can't tell: ask.
        debugPrint('Presence: could not read the consent: $e');
      }
    }
    if (!mounted) return;
    setState(() => _consented = given);
    if (given) _openCameras();
  }

  /// Opens the cameras once the saved settings are loaded, so the camera
  /// picked with Flip last time opens first, not the default one. Storage
  /// that never answers mustn't keep the camera closed: after a few seconds
  /// it opens anyway (and switches when the settings arrive).
  void _openCameras() {
    var opened = false;
    void open() {
      if (opened || !mounted) return;
      opened = true;
      _settingsWait?.cancel();
      _rig.load();
    }

    _settingsWait?.cancel();
    _settingsWait = Timer(const Duration(seconds: 5), () {
      debugPrint('Presence: settings still loading; opening the camera');
      open();
    });
    _persistence.configLoaded.then((_) => open());
  }

  /// The longest [_openCameras] waits for the saved settings.
  Timer? _settingsWait;

  /// The user agreed on the consent screen: saved once, never asked again
  /// on this device. If saving fails, this session goes on and the next
  /// launch asks again.
  Future<void> _agree() async {
    final at = (widget.now ?? DateTime.now)();
    try {
      await _persistence.giveConsent(at);
    } catch (e) {
      debugPrint('Presence: could not save the consent: $e');
    }
    if (!mounted) return;
    _bus.publish(
      AppEvent(
        icon: Icons.verified_user,
        title: 'Recording consent given',
        detail: _deviceId,
        time: at,
      ),
    );
    setState(() => _consented = true);
    _openCameras();
  }

  /// The profile whose events were last claimed, and for whom; null
  /// signed out.
  String? _claimedFor;
  String? _claimedBy;

  /// Once the auth API answers a sign-in (or a session restored at launch)
  /// with the account's profile, the events recorded here without one
  /// become that profile's. When the same account moves to another profile
  /// (linked or moved while signed in), its events not yet uploaded to the
  /// one before come along.
  void _onProfileChanged() {
    final profile = _roles.profile;
    final user = _auth.user;
    if (profile == _claimedFor) return;
    final previous = _claimedBy == user?.id ? _claimedFor : null;
    _claimedFor = profile;
    _claimedBy = user?.id;
    if (profile == null || user == null) return;
    _persistence
        .claimForProfile(profile, user.id, from: previous)
        .catchError(
          (Object e) => debugPrint('Presence: could not claim events: $e'),
        );
  }

  late final AuthService _auth;
  late final RolesService _roles;
  late final RbacrClient _rbacr =
      widget.rbacrClient ?? HttpRbacrClient(RbacrConfig.baseUrl);
  late final FeedbackClient _feedback =
      widget.feedbackClient ??
      DynamoFeedbackClient(
        backend: _cloud,
        table: CloudConfig.feedbackTable,
        user: () => _auth.user,
      );

  /// The profile's AWS access (null without cloud settings): cloud sync's,
  /// and Feedback and Help's.
  CloudBackend? _cloud;
  late final ProfileClient _profiles =
      widget.profileClient ?? HttpProfileClient(ApiConfig.baseUrl);

  /// The Premium plans' Stripe links, loaded at each sign-in.
  late final PaymentsService _payments;
  StoreBilling? _store;
  CloudSync? _sync;

  /// Ends the events list's loading raised for a cloud fetch of the
  /// history ([CloudSync.fetchingHistory]); null while none runs.
  VoidCallback? _fetched;

  void _applyFetching() {
    final fetching = _sync?.fetchingHistory ?? false;
    if (fetching && _fetched == null) {
      _fetched = _log.startLoading();
    } else if (!fetching && _fetched != null) {
      _fetched!();
      _fetched = null;
    }
  }

  String? _signedInAs;

  /// Sign-ins and sign-outs go on the event stream too.
  void _onAuthChanged() {
    final email = _auth.user?.email;
    if (email == _signedInAs) return;
    final previous = _signedInAs;
    _signedInAs = email;
    _bus.publish(
      email != null
          ? AppEvent(icon: Icons.login, title: 'Signed in', detail: email)
          // A deleted account's email isn't kept, even here.
          : _deletingAccount
          ? AppEvent(
              icon: Icons.person_remove_outlined,
              title: 'Account deleted',
            )
          : AppEvent(icon: Icons.logout, title: 'Signed out', detail: previous),
    );
  }

  /// Checks the auth API when the app comes back ([RolesService.onResume]).
  late final AppLifecycleListener _lifecycle;

  /// Notifies when a watched subject arrives or is missing.
  late final SubjectWatcher _watcher;

  /// The app's snackbars, for the watched subjects' alerts.
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void dispose() {
    _lifecycle.dispose();
    _watcher.dispose();
    _settingsWait?.cancel();
    _auth.removeListener(_onAuthChanged);
    _links?.cancel();
    _sync?.removeListener(_applyDeviceSlots);
    _sync?.removeListener(_applyFetching);
    _fetched?.call();
    _log.removeListener(_noticeDevices);
    _sync?.dispose();
    _copies.dispose();
    _roles.dispose();
    _payments.dispose();
    _store?.dispose();
    _location.dispose();
    _trainer?.dispose();
    _recognizer.dispose();
    _retention.dispose();
    _persistence.dispose();
    _rig.dispose();
    _log.dispose();
    _bus.close();
    _config.dispose();
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = _build(context);
    // Settings' cloud recognition line (Train now).
    return switch (_trainer) {
      final trainer? => CloudTrainerScope(trainer: trainer, child: app),
      null => app,
    };
  }

  Widget _build(BuildContext context) {
    return AppEventBusScope(
      bus: _bus,
      child: SubjectRecognizerScope(
        recognizer: _recognizer,
        child: EventCopiesScope(
          copies: _copies,
          actions: _sync,
          // The end of an event's details (the clip player): its map, its
          // device and deleting it, signed in with a profile.
          child: ListenableBuilder(
            listenable: _roles,
            builder: (context, app) => EventDetailsScope(
              profileId: _roles.profile,
              thisDevice: _deviceId,
              live: _sync?.live,
              log: _log,
              tiles: widget.mapTiles,
              deleteEvent: _deleteEvent,
              deleteEvents: _deleteEvents,
              exportEvent: _exportEvent,
              importEvent: _importEvent,
              now: widget.now,
              child: SubjectWatchScope(watcher: _watcher, child: app!),
            ),
            child: ListenableBuilder(
              listenable: _config,
              builder: (context, _) => _app(context),
            ),
          ),
        ),
      ),
    );
  }

  /// The app in the language Settings picked (or the device's).
  Widget _app(BuildContext context) => MaterialApp(
    scaffoldMessengerKey: _messenger,
    title: 'Presence',
    debugShowCheckedModeBanner: false,
    theme: gruvboxSoftDarkTheme(),
    locale: _config.config.language.locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    // The "do a barrel roll" search spins everything. In rbacr's
    // maintenance mode, nobody gets past the sorry message.
    builder: (context, app) => BarrelRoll(
      child: MaintenanceGate(roles: _roles, child: app!),
    ),
    home: switch (_consented) {
      // Nothing shows until the device's consent is known.
      null => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(key: Key('checking-consent')),
        ),
      ),
      false => ConsentScreen(onAgree: _agree),
      true => HomeScreen(
        log: _log,
        rig: _rig,
        config: _config,
        auth: _auth,
        roles: _roles,
        rbacr: _rbacr,
        feedback: _feedback,
        profiles: _profiles,
        payments: _payments,
        store: _store,
        sync: _sync,
        deviceId: _deviceId,
        location: _location,
        mapTiles: widget.mapTiles,
        battery: widget.battery,
        join: _join,
        onJoinHandled: _joinHandled,
        tabMemory: widget.tabMemory,
        startTab: widget.startTab,
        showDevice: _showDevice,
        deleteDevice: _deleteDevice,
        deleteAccount: _deleteAccount,
        onJoined: _joinedProfile,
        screenOff: _screenOff,
      ),
    },
  );
}
