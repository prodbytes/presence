import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart'
    show ValueListenable, mapEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'annotations.dart';
import 'barrel_roll.dart';
import 'camera_feeds.dart';
import 'clips.dart';
import 'copies_badge.dart';
import 'event_details.dart';
import 'event_filters.dart';
import 'event_flags.dart';
import 'event_groups.dart';
import 'event_transfer.dart';
import 'identity/device_os.dart';
import 'l10n/l10n.dart';
import 'location/device_location.dart';
import 'recognition/suggestion.dart';
import 'recognition/subject_request.dart';
import 'time_format.dart';

export 'event_filters.dart' show EventFilters, EventView;
export 'time_format.dart' show formatEventTime;

/// Something that happened, shown in the Events timeline and saved to
/// storage.
class AppEvent {
  AppEvent({
    required this.icon,
    required this.title,
    this.detail,
    this.type = genericType,
    this.cameraId,
    this.deviceId,
    this.userId,
    this.profileId,
    this.location,
    this.target,
    DateTime? time,
    String? id,
  }) : time = time ?? DateTime.now(),
       id = id ?? newId();

  /// The app launched.
  AppEvent.appStarted({
    DateTime? time,
    String? id,
    String? deviceId,
    String? userId,
    String? profileId,
  }) : this(
         icon: Icons.power_settings_new,
         title: 'Application started',
         type: appStartedType,
         time: time,
         id: id,
         deviceId: deviceId,
         userId: userId,
         profileId: profileId,
       );

  /// The Clip button was pressed with the Camera tab's All grid showing:
  /// every device of the profile takes a clip. It reaches the other devices
  /// through cloud sync, and each answers with a clip of its own
  /// (`CameraRig.answerCaptureAll`).
  ///
  /// With a [target], it asks only that device (the Profile tab's device
  /// list, `CameraRig.askDevice`): the others leave it.
  AppEvent.captureAll({
    DateTime? time,
    String? id,
    String? deviceId,
    String? userId,
    String? profileId,
    String? target,
  }) : this(
         icon: target == null ? Icons.grid_view : Icons.add_a_photo_outlined,
         title: target == null ? 'Capture all' : captureDeviceTitle,
         detail: target ?? 'Every device takes a clip',
         type: captureAllType,
         time: time,
         id: id,
         deviceId: deviceId,
         userId: userId,
         profileId: profileId,
         target: target,
       );

  /// The stored title of a Capture all request for one device ([target]).
  static const String captureDeviceTitle = 'Grab requested';

  static const String genericType = 'generic';
  static const String appStartedType = 'app_started';
  static const String captureAllType = 'capture_all';

  /// The [userId] of events recorded while nobody was signed in. The next
  /// user to sign in on the device takes them over, with their profile
  /// (`Persistence.claimForProfile`).
  static const String anonymousUserId = 'anonymous';

  final String id;

  /// What kind of event this is; decides how it's restored from storage.
  final String type;

  final IconData icon;
  final String title;
  final String? detail;
  final DateTime time;

  /// The camera the event came from, if any.
  final String? cameraId;

  /// The one device a Capture all request ([AppEvent.captureAll]) asks for
  /// a clip; null on a request for every device, and on any other event.
  final String? target;

  /// The device that recorded the event (`DeviceId`, such as
  /// `automatic_paranoid_gadget`). Set when it's saved.
  String? deviceId;

  /// Who was signed in when the event was recorded: their Google ID, or
  /// [anonymousUserId]. Set when it's saved, and changed once, from
  /// anonymous, when a user signs in on the device.
  String? userId;

  /// The profile the event belongs to (`automatic_paranoid_axolotl`): the
  /// signed-in account's when it was saved. Null while nobody is signed in
  /// (or before the auth API answers a sign-in): then the next sign-in on
  /// the device gives it its profile (`Persistence.claimForProfile`). Only
  /// events with a profile sync.
  String? profileId;

  /// Where the device was when the event was published: its own position,
  /// or the one set on the Device screen's map. Null while it's unknown.
  DeviceLocation? location;

  /// The operating system of the device that recorded the event
  /// (`DeviceOs.current`, such as `Android` or `Web (Chrome, macOS)`). Set
  /// when it's saved; null on events saved before events had one.
  String? os;

  /// The total memory of the device that recorded the event, in MB
  /// (`deviceMemoryMb`), when it says; for the device list.
  int? memoryMb;

  /// The name of the camera that recorded the event, when it's a camera
  /// a streamer fetches clips from (Blink, GoPro, Reolink: "Garden"),
  /// each its own device: shown before the device, "Garden | device"
  /// ([EventDeviceTag], `EventDevice`). Null for a phone's or a streamer's
  /// own camera.
  String? cameraName;

  /// When the event was stored, if later than [time]: a streamer says so
  /// (`storedAt`), as a camera's clip may be fetched long after it was
  /// recorded. Synced clips stored lately are recognized
  /// (`SubjectRecognizer.recognizeSynced`). Null: when it was recorded.
  DateTime? storedAt;

  /// When the event was deleted, with every other event of its device
  /// (`Persistence.deleteDevice`): a soft delete. The record stays, with
  /// this time, in storage and in the cloud, so the deletion syncs to the
  /// profile's other devices; deleted events are kept out of the
  /// [EventLog], so nothing shows them. Null: not deleted.
  DateTime? deletedAt;

  /// The stored form of this event. Subclasses keep their extra data in
  /// their own records (a clip's recordings live in the clips store).
  Map<String, Object?> toRecord() => {
    'id': id,
    'type': type,
    'title': title,
    'detail': detail,
    'time': time.millisecondsSinceEpoch,
    'cameraId': cameraId,
    'deviceId': deviceId,
    'userId': userId,
    'profileId': profileId,
    'location': location?.toJson(),
    if (os != null) 'os': os,
    if (memoryMb != null) 'memoryMb': memoryMb,
    if (cameraName != null) 'cameraName': cameraName,
    if (target != null) 'target': target,
    if (storedAt case final at?) 'storedAt': at.millisecondsSinceEpoch,
    if (deletedAt case final at?) deletedAtField: at.millisecondsSinceEpoch,
  };

  /// The record field of [deletedAt], in ms since the epoch.
  static const String deletedAtField = 'deletedAt';

  /// Whether a stored event is deleted ([deletedAt]): kept, but shown
  /// nowhere.
  static bool isDeletedRecord(Map<String, Object?> record) =>
      record[deletedAtField] is int;

  /// When a stored event was deleted; null if it isn't.
  static DateTime? deletedAtOf(Map<String, Object?> record) =>
      switch (record[deletedAtField]) {
        final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => null,
      };

  /// Rebuilds a stored event of a plain type. Returns null for types that
  /// need more than the event record (like clips).
  static AppEvent? fromRecord(Map<String, Object?> record) {
    final type = record['type'] as String? ?? genericType;
    final time = DateTime.fromMillisecondsSinceEpoch(record['time']! as int);
    final id = record['id']! as String;
    final deviceId = record['deviceId'] as String?;
    final userId = ownerOf(record);
    final event = switch (type) {
      appStartedType => AppEvent.appStarted(
        time: time,
        id: id,
        deviceId: deviceId,
        userId: userId,
      ),
      captureAllType => AppEvent.captureAll(
        time: time,
        id: id,
        deviceId: deviceId,
        userId: userId,
        target: targetOf(record),
      ),
      genericType => AppEvent(
        // Icons can't be stored (tree shaking needs const icons), so plain
        // events come back with a generic one.
        icon: Icons.notifications_none,
        title: record['title'] as String? ?? 'Event',
        detail: record['detail'] as String?,
        cameraId: record['cameraId'] as String?,
        deviceId: deviceId,
        userId: userId,
        time: time,
        id: id,
      ),
      _ => null,
    };
    return event
      ?..location = DeviceLocation.fromJson(record['location'])
      ..profileId = profileOf(record)
      ..os = osOf(record)
      ..memoryMb = memoryOf(record)
      ..cameraName = cameraNameOf(record)
      ..storedAt = storedAtOf(record)
      ..deletedAt = deletedAtOf(record);
  }

  /// The operating systems of the cameras a streamer fetches clips from,
  /// each its own device ([cameraName]).
  static const Set<String> fetchedCameraOs = {'Blink', 'GoPro', 'Reolink'};

  /// The camera name of a stored event ([cameraName]): its `cameraName`,
  /// or, on a fetched camera's event stored before events had one (`os`
  /// Blink, GoPro or Reolink), its `detail`, which was the camera's name.
  /// Null if it has none.
  static String? cameraNameOf(Map<String, Object?> record) {
    final name = record['cameraName'];
    if (name is String) return name.trim().isEmpty ? null : name.trim();
    final detail = record['detail'];
    return fetchedCameraOs.contains(osOf(record)) &&
            detail is String &&
            detail.trim().isNotEmpty
        ? detail.trim()
        : null;
  }

  /// The device a stored Capture all request asks ([target]); null when
  /// it asks every device.
  static String? targetOf(Map<String, Object?> record) {
    final target = record['target'];
    return target is String && target.isNotEmpty ? target : null;
  }

  /// When a stored event was stored ([storedAt]); null if it doesn't say.
  static DateTime? storedAtOf(Map<String, Object?> record) =>
      switch (record['storedAt']) {
        final int ms when ms > 0 => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => null,
      };

  /// The total memory (MB) of the device a stored event was recorded on;
  /// null if it doesn't say.
  static int? memoryOf(Map<String, Object?> record) {
    final mb = record['memoryMb'];
    return mb is num && mb > 0 ? mb.toInt() : null;
  }

  /// The operating system a stored event was recorded on; null if it
  /// doesn't say.
  static String? osOf(Map<String, Object?> record) {
    final os = record['os'];
    return os is String && os.isNotEmpty ? os : null;
  }

  /// Who was signed in when a stored event was recorded. Events saved
  /// before events had owners count as anonymous.
  static String ownerOf(Map<String, Object?> record) =>
      record['userId'] as String? ?? anonymousUserId;

  /// The profile a stored event belongs to; null if none yet.
  static String? profileOf(Map<String, Object?> record) {
    final id = record['profileId'];
    return id is String && id.isNotEmpty ? id : null;
  }

  /// Unique enough for one person's event history: time-ordered, plus
  /// randomness so events in the same microsecond don't collide.
  static String newId() {
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    // Not `1 << 32`: on web, shifts are 32-bit and that evaluates to 0.
    final noise = _random.nextInt(0xFFFFFFFF).toRadixString(36).padLeft(7, '0');
    return '$now-$noise';
  }

  static final _random = Random();

  /// [title] in the language of [l], for showing: what's stored stays in
  /// English (it syncs between devices), and is put in the shown language
  /// here, by the event's type. In English it's [title] itself. Titles the
  /// app doesn't know (free text, newer versions') show as stored.
  String displayTitle(AppLocalizations l) => switch (type) {
    appStartedType => l.eventTitleAppStarted,
    captureAllType =>
      target == null ? l.eventTitleCaptureAll : l.eventTitleCaptureDevice,
    _ => localizedText(title, l) ?? title,
  };

  /// [detail] in the language of [l], for showing ([displayTitle]); null
  /// without one.
  String? displayDetail(AppLocalizations l) => switch (detail) {
    null => null,
    final detail => localizedText(detail, l) ?? detail,
  };

  /// A title or detail the app stores ([title], [detail]), in the language
  /// of [l]; null for any other text (names, emails, camera labels).
  static String? localizedText(String stored, AppLocalizations l) =>
      switch (stored) {
        'Application started' => l.eventTitleAppStarted,
        'Capture all' => l.eventTitleCaptureAll,
        captureDeviceTitle => l.eventTitleCaptureDevice,
        'Every device takes a clip' => l.eventDetailCaptureAll,
        'Recording consent given' => l.eventTitleConsentGiven,
        'Signed in' => l.eventTitleSignedIn,
        'Signed out' => l.eventTitleSignedOut,
        'Event' => l.eventTitleGeneric,
        'Clip recording missing' => l.eventDetailClipMissing,
        'Motion detected' => l.eventTitleMotion,
        'Scheduled clip' => l.eventTitleScheduled,
        'Startup clip' => l.eventTitleStartup,
        'Clip requested' => l.eventTitleClipRequested,
        _ => null,
      };

  /// What about this event wants attention (see [EventFlag]), worked out
  /// from its data; none for most events.
  List<EventFlag> get flags => const [];

  /// The card shown for this event in the timeline. Event types with richer
  /// content override this.
  Widget buildCard(BuildContext context) => EventCard(event: this);
}

/// App-wide event bus: a plain broadcast stream. Anything can publish, and
/// any number of listeners can subscribe. It keeps no history; late
/// subscribers only see events published after they subscribe.
class AppEventBus {
  final _controller = StreamController<AppEvent>.broadcast();

  Stream<AppEvent> get stream => _controller.stream;

  void publish(AppEvent event) => _controller.add(event);

  Future<void> close() => _controller.close();
}

/// Makes the [AppEventBus] reachable from any widget below it.
class AppEventBusScope extends InheritedWidget {
  const AppEventBusScope({super.key, required this.bus, required super.child});

  final AppEventBus bus;

  static AppEventBus of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppEventBusScope>();
    assert(scope != null, 'No AppEventBusScope above this context.');
    return scope!.bus;
  }

  @override
  bool updateShouldNotify(AppEventBusScope oldWidget) => bus != oldWidget.bus;
}

/// History of bus events for the Events panel, newest first.
///
/// Notifies when events are added, removed or replaced; [annotations]
/// notifies, separately, when a clip's tags or object tags change.
class EventLog extends ChangeNotifier {
  EventLog(Stream<AppEvent> events) {
    _subscription = events.listen(_add);
  }

  late final StreamSubscription<AppEvent> _subscription;
  final List<AppEvent> _events = [];

  /// The events, newest first: a snapshot that doesn't change with the
  /// log (callers may go through it across awaits), made once per change
  /// and shared until the next.
  List<AppEvent> get events => _snapshot ??= List.unmodifiable(_events);
  List<AppEvent>? _snapshot;

  /// Goes up by one with every change to [events].
  int get version => _version;
  int _version = 0;

  /// [profileId]'s events ([EventTimeline.ofProfile]) of the devices that
  /// show ([visibleDevices]) and aren't hidden ([hiddenDevices]), kept
  /// until the log changes. A question about a hidden device's clip
  /// ("Is this Rex?", asked by another device) goes too.
  List<AppEvent> eventsOf(String? profileId) {
    if (_ofProfile case (final v, final p, final list)
        when v == _version && p == profileId) {
      return list;
    }
    final visible = _visibleDevices;
    final hidden = _hiddenDevices;
    final list = List<AppEvent>.unmodifiable([
      for (final e in EventTimeline.ofProfile(events, profileId))
        if ((visible == null || shows(e.deviceId)) &&
            !hidden.contains(e.deviceId) &&
            !hidden.contains(_clipDeviceOf(e)))
          e,
    ]);
    _ofProfile = (_version, profileId, list);
    return list;
  }

  /// The devices whose events [eventsOf] shows (`DeviceSlots.visibleFrom`
  /// this device); null, every device's. A free profile's devices past its
  /// first two sync, but their events are hidden.
  Set<String>? get visibleDevices => _visibleDevices;
  Set<String>? _visibleDevices;

  set visibleDevices(Set<String>? devices) {
    final was = _visibleDevices;
    if (devices == null
        ? was == null
        : was != null && setEquals(was, devices)) {
      return;
    }
    _visibleDevices = devices == null ? null : Set.unmodifiable(devices);
    _changed();
  }

  /// The device that recorded the clip [e] is about, when it's about
  /// another event's clip (a question "Is this Rex?"); null otherwise.
  static String? _clipDeviceOf(AppEvent e) =>
      e is SubjectSuggestion ? e.clip?.deviceId : null;

  /// Whether [device]'s events are hidden here ([hiddenDevices]).
  bool hidesDevice(String? device) =>
      device != null && _hiddenDevices.contains(device);

  /// Whether events of [device] show ([visibleDevices]). Events without a
  /// device ID (not saved yet) are this device's, and always show.
  bool shows(String? device) =>
      device == null || (_visibleDevices?.contains(device) ?? true);

  /// The devices whose events the user hid here (the Profile tab's device
  /// list), as opposed to those the plan hides ([visibleDevices]).
  Set<String> get hiddenDevices => _hiddenDevices;
  Set<String> _hiddenDevices = const {};

  set hiddenDevices(Set<String> devices) {
    if (setEquals(_hiddenDevices, devices)) return;
    _hiddenDevices = Set.unmodifiable(devices);
    _changed();
  }

  /// The devices deleted from the devices list here, keeping their
  /// events (Keep videos), and when: each is listed again once it has an
  /// event after that.
  Map<String, DateTime> get removedDevices => _removedDevices;
  Map<String, DateTime> _removedDevices = const {};

  set removedDevices(Map<String, DateTime> devices) {
    if (mapEquals(_removedDevices, devices)) return;
    _removedDevices = Map.unmodifiable(devices);
    _changed();
  }

  /// Whether [device], whose latest event was at [lastEvent], is off the
  /// devices list ([removedDevices]).
  bool removedFromList(String device, DateTime? lastEvent) {
    final at = _removedDevices[device];
    return at != null && (lastEvent == null || !lastEvent.isAfter(at));
  }

  (int, String?, List<AppEvent>)? _ofProfile;

  /// Whether more events are being loaded (restored from storage, fetched
  /// from the cloud): the timeline shows a spinner below its cards.
  ValueListenable<bool> get loading => _loading;
  final _loading = ValueNotifier(false);
  int _loads = 0;
  bool _disposed = false;

  /// Raises [loading] until the returned callback is called (once; more
  /// calls do nothing). Loads may overlap: [loading] is up while any is.
  VoidCallback startLoading() {
    _loads++;
    _loading.value = true;
    var done = false;
    return () {
      if (done) return;
      done = true;
      if (--_loads == 0 && !_disposed) _loading.value = false;
    };
  }

  /// Raises [loading] until [work] ends.
  Future<T> loadingWhile<T>(Future<T> work) =>
      work.whenComplete(startLoading());

  /// Notifies when any clip's tags or object tags change (recognition, a
  /// tag added or removed), so what depends on them (the search, the
  /// subjects) is worked out again; [annotationsVersion] goes up first.
  Listenable get annotations => _annotations;
  final _annotations = _Signal();

  /// Goes up by one with every change to a clip's tags or object tags.
  int get annotationsVersion => _annotationsVersion;
  int _annotationsVersion = 0;

  /// The clips' annotations listened to for [annotations].
  var _watched = Set<ClipAnnotations>.identity();

  void _onAnnotations() {
    _annotationsVersion++;
    _annotations.fire();
  }

  /// Listens to the annotations of the clips now in the log, and no others.
  void _watch() {
    final now = Set<ClipAnnotations>.identity()
      ..addAll(_events.whereType<ClipRequested>().map((e) => e.annotations));
    for (final gone in _watched.difference(now)) {
      gone.removeListener(_onAnnotations);
    }
    for (final added in now.difference(_watched)) {
      added.addListener(_onAnnotations);
    }
    _watched = now;
  }

  void _changed() {
    _version++;
    _snapshot = null;
    _watch();
    notifyListeners();
  }

  void _add(AppEvent event) {
    _events.insert(0, event);
    _changed();
  }

  /// Takes the events [ids] out of the log (deleted from storage).
  void remove(Set<String> ids) {
    final before = _events.length;
    _events.removeWhere((e) => ids.contains(e.id));
    if (_events.length != before) _changed();
  }

  /// Puts [events] in place of the ones in the log with their IDs (shown
  /// again, such as an event whose clip has arrived from the cloud). Events
  /// not in the log are left out.
  void replace(Iterable<AppEvent> events) {
    final byId = {for (final e in events) e.id: e};
    var changed = false;
    for (var i = 0; i < _events.length; i++) {
      final replacement = byId[_events[i].id];
      if (replacement != null && !identical(replacement, _events[i])) {
        _events[i] = replacement;
        changed = true;
      }
    }
    if (changed) _changed();
  }

  /// Adds events restored from storage, keeping the timeline newest first.
  /// Events already in the log (published since launch) are kept. Notifies
  /// only when something was added: a sync with only changes to known
  /// events (their tags, which [annotations] reports) leaves the log as
  /// it is.
  void addHistory(Iterable<AppEvent> history) {
    final known = {for (final e in _events) e.id};
    final added = [
      for (final e in history)
        if (known.add(e.id)) e,
    ];
    if (added.isEmpty) return;
    _events
      ..addAll(added)
      ..sort((a, b) => b.time.compareTo(a.time));
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _loading.dispose();
    _subscription.cancel();
    for (final a in _watched) {
      a.removeListener(_onAnnotations);
    }
    _watched.clear();
    _annotations.dispose();
    super.dispose();
  }
}

/// A [ChangeNotifier] that notifies when [fire]d.
class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Scrollable timeline of events, newest at the top.
class EventTimeline extends StatefulWidget {
  const EventTimeline({
    super.key,
    required this.log,
    this.filters,
    this.deviceId,
    this.profileId,
    this.padding = const EdgeInsets.all(12),
  });

  final EventLog log;

  /// Around the cards, inside the scrolling list.
  final EdgeInsets padding;

  /// This device's ID: events without a device ID (not saved yet) are its.
  final String? deviceId;

  /// The signed-in account's profile (null signed out): only its events
  /// show ([ofProfile]), as the [EventCount] counts them.
  final String? profileId;

  /// What shows ([EventFilters]: the device picked, system events, the
  /// events with no one, the search) and the event to open
  /// ([EventFilters.focus]). Kept by the caller, so they survive the tab
  /// being rebuilt; defaults to an own one, showing every event.
  final EventFilters? filters;

  /// Whether [event] is a grab, shown even with system events hidden: a
  /// clip (Capture all's too) or a question about a clip ("Is this
  /// Rex?", "Who is this?"), which waits for an answer. A Capture all
  /// request has no video of its own, and the clip each start takes
  /// ([ClipTrigger.startup]) is routine: both are system events.
  static bool isGrab(AppEvent event) => switch (event) {
    ClipRequested(:final trigger) => trigger != ClipTrigger.startup,
    SubjectSuggestion() || SubjectRequest() => true,
    _ => false,
  };

  /// [events] of [profileId], the signed-in account's profile (null
  /// signed out): its own, and those without a profile (recorded signed
  /// out, or not saved yet), which the next sign-in gives its profile
  /// (`Persistence.claimForProfile`).
  static List<AppEvent> ofProfile(List<AppEvent> events, String? profileId) => [
    for (final e in events)
      if (e.profileId == null || e.profileId == profileId) e,
  ];

  /// The device [event] was taken on: its device ID, or, not saved yet
  /// (no device ID), this device's ([deviceId]).
  static String? deviceOf(AppEvent event, String? deviceId) =>
      event.deviceId ?? deviceId;

  /// [events] of [onlyDevice] ([deviceOf]); null, every device's.
  static List<AppEvent> ofDevices(
    List<AppEvent> events, {
    required String? deviceId,
    required String? onlyDevice,
  }) {
    if (onlyDevice == null) return events;
    return [
      for (final e in events)
        if (deviceOf(e, deviceId) == onlyDevice) e,
    ];
  }

  /// [events], only the grabs ([isGrab]) unless [showSystemEvents].
  static List<AppEvent> ofKinds(
    List<AppEvent> events, {
    required bool showSystemEvents,
  }) => showSystemEvents ? events : events.where(isGrab).toList();

  /// Whether [event] shows even with the events with no one hidden: a grab
  /// ([isGrab]) with a person or an animal on it, or that may have one, or
  /// any other event (the system events have their own toggle).
  ///
  /// A clip has someone when recognition saw a person or any animal on it
  /// (an object tag [isPersonOrAnimal]: `human`, `bird`, `cat`, `dog`,
  /// `horse` and the rest) or someone is
  /// tagged on it; one not searched for objects yet (no object tags at all,
  /// not even none) may. A suggestion ("Is this Rex?") is about someone.
  static bool hasSomeone(AppEvent event) {
    if (event is! ClipRequested || !isGrab(event)) return true;
    final objects = event.annotations.objects;
    return objects == null ||
        objects.any((o) => isPersonOrAnimal(o.label)) ||
        event.annotations.tags.isNotEmpty;
  }

  /// [events], only those with someone on them ([hasSomeone]) unless
  /// [showEventsWithNoOne].
  static List<AppEvent> withSomeone(
    List<AppEvent> events, {
    required bool showEventsWithNoOne,
  }) => showEventsWithNoOne ? events : events.where(hasSomeone).toList();

  /// [events], only those matching [query] ([eventMatches]); blank, all.
  /// Events without a device ID (not saved yet) are [deviceId]'s. With
  /// [l], the titles as shown in its language match too.
  static List<AppEvent> matching(
    List<AppEvent> events,
    String query, {
    String? deviceId,
    AppLocalizations? l,
  }) {
    if (query.trim().isEmpty) return events;
    return [
      for (final e in events)
        if (eventMatches(e, query, deviceId: deviceId, l: l)) e,
    ];
  }

  /// How long an event opened through [EventFilters.focus] stays outlined.
  static const Duration highlightFor = Duration(seconds: 4);

  /// A new event at the top scrolls the list back up to it only when the
  /// list is scrolled less than this far down: further down, the user is
  /// reading older events and stays where they are.
  static const double followNewWithin = 200;

  @override
  State<EventTimeline> createState() => _EventTimelineState();
}

class _EventTimelineState extends State<EventTimeline> {
  final _scroll = ScrollController();

  EventFilters? _ownFilters;
  EventFilters get _filters =>
      widget.filters ?? (_ownFilters ??= EventFilters());

  /// The events at each filter step ([EventFilters.viewOf]).
  EventView get _view => _filters.viewOf(
    widget.log,
    deviceId: widget.deviceId,
    profileId: widget.profileId,
    l: _l,
  );

  /// The app's language, for the search to match titles as shown; set
  /// once the dependencies are ([didChangeDependencies]), as [_view] is
  /// read in [initState] and in listeners too.
  AppLocalizations? _l;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _l = context.l10n;
  }

  /// Each shown card's key, by its row's ([_TimelineRow.key]: an event
  /// shows once per group it's in), to find it once it's built.
  final _cards = <String, GlobalKey>{};

  /// The list's rows for [events] ([EventView.shown]): one card each,
  /// newest first; in grouped mode ([EventFilters.grouped]) each group's
  /// header and then its events' cards ([EventFilters.groupsOf]).
  List<_TimelineRow> _rowsOf(List<AppEvent> events) {
    if (!_filters.grouped.value) {
      return [for (final e in events) (header: null, event: e, key: e.id)];
    }
    final groups = _filters.groupsOf(events, widget.log.annotationsVersion);
    return [
      for (final g in groups) ...[
        (header: g, event: null, key: 'group:${g.key}'),
        for (final e in g.events)
          (header: null, event: e, key: '${g.key}/${e.id}'),
      ],
    ];
  }

  /// The newest event shown, to tell a new event from other changes.
  String? _newest;

  /// The outlined event, while [EventTimeline.highlightFor] lasts.
  String? _highlighted;
  Timer? _unhighlight;

  @override
  void initState() {
    super.initState();
    _listen(widget.log, _filters);
    _newest = _view.shown.firstOrNull?.id;
    // The tab may be built only once the event was asked for.
    _onFocusRequest();
  }

  void _listen(EventLog log, EventFilters filters) {
    log.addListener(_onEvent);
    log.annotations.addListener(_onAnnotations);
    log.loading.addListener(_onLoading);
    filters.addListener(_onFilter);
    filters.focusRequests.addListener(_onFocusRequest);
  }

  void _unlisten(EventLog log, EventFilters filters) {
    log.removeListener(_onEvent);
    log.annotations.removeListener(_onAnnotations);
    log.loading.removeListener(_onLoading);
    filters.removeListener(_onFilter);
    filters.focusRequests.removeListener(_onFocusRequest);
  }

  @override
  void didUpdateWidget(EventTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFilters = oldWidget.filters ?? _ownFilters!;
    if (oldWidget.log != widget.log || oldFilters != _filters) {
      _unlisten(oldWidget.log, oldFilters);
      _listen(widget.log, _filters);
      _newest = _view.shown.firstOrNull?.id;
    }
  }

  @override
  void dispose() {
    _unlisten(widget.log, _filters);
    _ownFilters?.dispose();
    _unhighlight?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onFilter() {
    _newest = _view.shown.firstOrNull?.id;
    setState(() {});
  }

  /// More events started or stopped loading: the spinner below the cards.
  void _onLoading() => setState(() {});

  /// A clip's tags changed: the search matches again ([EventLog.annotations]),
  /// and the groups are made again. The cards follow their own tags;
  /// ungrouped and without a search, nothing else does.
  void _onAnnotations() {
    if (_filters.grouped.value || _filters.search.value.trim().isNotEmpty) {
      setState(() {});
    }
  }

  /// Handles an event asked for with [EventFilters.focus], once. Asked for
  /// while the tree builds (this timeline just built, in [initState]), only
  /// after the frame: it may change the filters, which other widgets show,
  /// and those mustn't change during a build.
  void _onFocusRequest() {
    void handle() {
      if (!mounted) return;
      if (_filters.takeFocus() case final id?) _focus(id);
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      handle();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => handle());
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  /// Shows [id]: clears whichever filter hides it, scrolls to it and
  /// outlines it for [EventTimeline.highlightFor].
  void _focus(String id) {
    bool hasIt(List<AppEvent> events) => events.any((e) => e.id == id);
    // Only the profile's events can show.
    if (hasIt(_view.mine)) {
      // An event of another device than the one searched for, opened
      // from elsewhere: show every device.
      if (!hasIt(_view.ofDevices)) _filters.search.value = '';
      // A system event, with them hidden: show them.
      if (!hasIt(_view.ofKinds)) _filters.showSystemEvents.value = true;
      // A clip with no one on it, with them hidden: show them.
      if (!hasIt(_view.withSomeone)) {
        _filters.showEventsWithNoOne.value = true;
      }
      // An event the search hides: clear it.
      if (!hasIt(_view.shown)) _filters.search.value = '';
    }
    _unhighlight?.cancel();
    _unhighlight = Timer(EventTimeline.highlightFor, () {
      if (mounted) setState(() => _highlighted = null);
    });
    setState(() => _highlighted = id);
    _reveal(id);
  }

  /// Scrolls [id]'s card into view (its first, in grouped mode). Cards far
  /// down the list aren't built, so it first jumps to where the card should
  /// be, guessing from the average row height, until the card is built.
  void _reveal(String id, [int tries = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rows = _rowsOf(_view.shown);
      final index = rows.indexWhere((r) => r.event?.id == id);
      final card = index < 0 ? null : _cards[rows[index].key]?.currentContext;
      if (card != null) {
        Scrollable.ensureVisible(
          card,
          alignment: 0.3,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
      if (index < 0 || tries >= 8) return;
      if (!_scroll.hasClients) return _reveal(id, tries + 1);
      final p = _scroll.position;
      final perCard = (p.maxScrollExtent + p.viewportDimension) / rows.length;
      _scroll.jumpTo((index * perCard).clamp(0, p.maxScrollExtent));
      _reveal(id, tries + 1);
    });
  }

  /// The log changed. Only a new event at the top brings the list back up
  /// to it, and only when it's near the top already: a sync that only
  /// changed or added older events leaves it where the user scrolled.
  void _onEvent() {
    final newest = _view.shown.firstOrNull?.id;
    final arrived = newest != null && newest != _newest;
    _newest = newest;
    // How long the list was, so a card added at the top while reading
    // further down can be scrolled past: the cards read stay put.
    final extent = _scroll.hasClients ? _scroll.position.maxScrollExtent : null;
    setState(() {});
    if (!arrived) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (_scroll.offset > EventTimeline.followNewWithin) {
        final p = _scroll.position;
        final grew = extent == null ? 0.0 : p.maxScrollExtent - extent;
        if (grew > 0) _scroll.jumpTo(p.pixels + grew);
        return;
      }
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final events = view.shown;
    final rows = _rowsOf(events);
    // Keys only for the cards that can show.
    final shownKeys = {for (final r in rows) r.key};
    _cards.removeWhere((key, _) => !shownKeys.contains(key));
    final loading = widget.log.loading.value;
    if (events.isEmpty && loading) {
      return const Center(
        child: CircularProgressIndicator(key: Key('events-loading')),
      );
    }
    if (events.isEmpty) {
      final l = context.l10n;
      return FeedMessage(
        icon: Icons.notifications_none,
        message: view.mine.isEmpty
            ? l.eventsNone
            : view.ofKinds.isEmpty
            ? l.eventsNoGrabs
            : view.withSomeone.isEmpty
            ? l.eventsNoOneHidden
            : l.eventsNoMatch(_filters.search.value.trim()),
      );
    }
    // The cards' tags and subjects filter the search when tapped
    // ([EventSearchScope]).
    return EventSearchScope(
      search: _filters.search,
      child: ListView.separated(
        controller: _scroll,
        padding: widget.padding,
        // Below the cards, a spinner while more are loading.
        itemCount: rows.length + (loading ? 1 : 0),
        // A header sits close to its first card, further from the group
        // before it.
        separatorBuilder: (context, i) => SizedBox(
          height: rows[i].header != null
              ? 8
              : i + 1 < rows.length && rows[i + 1].header != null
              ? 24
              : 12,
        ),
        itemBuilder: (context, i) {
          if (i == rows.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    key: Key('events-loading-more'),
                    strokeWidth: 2.5,
                  ),
                ),
              ),
            );
          }
          final row = rows[i];
          if (row.header case final group?) {
            return EventGroupHeader(
              key: Key('event-group-${group.key}'),
              group: group,
            );
          }
          final event = row.event!;
          final device = EventTimeline.deviceOf(event, widget.deviceId);
          final card = KeyedSubtree(
            key: _cards.putIfAbsent(row.key, GlobalKey.new),
            // One card per event, as in a feed: a header with the device
            // it was taken on (tapping it searches for it: only that
            // device's events show) and its indicators (recognition, the
            // cloud, the devices holding a copy),
            // then the event's own card, square, so its thumbnail runs
            // edge to edge under the header.
            child: FeedCard(
              header: Row(
                children: [
                  Expanded(
                    child: device == null
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: EventDeviceTag(
                              key: Key('event-device-${event.id}'),
                              device: device,
                              thisDevice: device == widget.deviceId,
                              os: event.os,
                              cameraName: event.cameraName,
                              value: _filters.search,
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  // Every button of the card together, top right, in one
                  // row: download, the indicators (each does something
                  // when tapped) and delete. Their full size, always: the
                  // device's name gives way (it ellipsizes) on a narrow
                  // card.
                  Row(
                    key: Key('event-actions-${event.id}'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (EventDetailsScope.maybeOf(context)?.exportEvent
                          case final export?)
                        EventDownloadButton(event: event, export: export),
                      EventIndicators(event: event),
                      if (EventDetailsScope.maybeOf(context) case final scope?
                          when scope.canDelete(event))
                        EventDeleteButton(
                          event: event,
                          delete: scope.deleteEvent!,
                        ),
                    ],
                  ),
                ],
              ),
              child: event.buildCard(context),
            ),
          );
          if (event.id != _highlighted) return card;
          return DecoratedBox(
            key: const Key('event-highlight'),
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: card,
          );
        },
      ),
    );
  }
}

/// Makes the Events search ([EventFilters.search]) reachable from the
/// cards in the timeline, and from the clip player opened from one, so a
/// tapped tag or subject filters the events by it ([toggle]) and shows
/// highlighted while it's the search ([isActive]). Cards shown outside a
/// timeline have none; their labels keep their other actions.
class EventSearchScope extends InheritedNotifier<ValueNotifier<String>> {
  const EventSearchScope({
    super.key,
    required ValueNotifier<String> search,
    required super.child,
  }) : super(notifier: search);

  /// The search, rebuilding [context] when it changes; null outside a
  /// timeline.
  static ValueNotifier<String>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EventSearchScope>()?.notifier;

  /// The search, without rebuilding [context] when it changes (for event
  /// handlers); null outside a timeline.
  static ValueNotifier<String>? peek(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EventSearchScope>()?.notifier;

  /// Whether the search [query] is [label]: the tag or subject filtered by,
  /// ignoring case and the spaces around them.
  static bool isActive(String query, String label) {
    final q = query.trim().toLowerCase();
    return q.isNotEmpty && q == label.trim().toLowerCase();
  }

  /// A tapped tag or subject: searches for [label], or, already the search,
  /// clears it.
  static void toggle(ValueNotifier<String> search, String label) =>
      search.value = isActive(search.value, label) ? '' : label.trim();
}

/// The texts the Events search looks in for [event]: its title and detail,
/// the device it was taken on ([EventTimeline.deviceOf]: without a device
/// ID, [deviceId], this device's), and for a clip its camera's label, the
/// names tagged on it (not suggestions waiting for an answer) and its
/// object tags (`cat`, `bicycle`…). Add a field here to make it
/// searchable. With [l], the title and detail as shown in its language
/// ([AppEvent.displayTitle]) too, besides the stored English.
Iterable<String> eventSearchFields(
  AppEvent event, {
  String? deviceId,
  AppLocalizations? l,
}) sync* {
  yield event.title;
  if (event.detail case final detail?) yield detail;
  if (l != null) {
    yield event.displayTitle(l);
    if (event.displayDetail(l) case final detail?) yield detail;
  }
  if (EventTimeline.deviceOf(event, deviceId) case final device?) {
    yield device;
  }
  final clip = switch (event) {
    ClipRequested() => event,
    SubjectSuggestion(:final clip) => clip,
    SubjectRequest(:final clip) => clip,
    _ => null,
  };
  if (clip != null) {
    yield clip.clip.cameraLabel;
    // A question's own name is in its title; its clip's tags aren't it.
    if (event is ClipRequested) {
      for (final tag in clip.annotations.tags) {
        yield tag.name;
      }
      for (final object in clip.annotations.objects ?? const <ObjectTag>[]) {
        yield object.label;
        yield* coatSynonyms(object.label);
      }
    }
  }
  // "unidentified" finds the events with someone to name.
  for (final flag in event.flags) {
    yield flag.name;
    if (l != null) yield flag.labelIn(l);
  }
}

/// Other words people use for a pet's coat color, by the word cloud
/// recognition tags it with ("orange cat", "golden dog").
const Map<String, List<String>> coatWords = {
  'orange': ['yellow', 'ginger', 'red'],
  'golden': ['yellow', 'gold'],
  'cream': ['beige', 'yellow'],
  'gray': ['grey', 'blue'],
  'black and white': ['tuxedo'],
  'brown': ['chocolate'],
};

/// [label] with its coat color in [coatWords]' other words ("yellow cat",
/// "ginger cat" for "orange cat"), so searching any of them finds it.
Iterable<String> coatSynonyms(String label) sync* {
  final lower = label.toLowerCase();
  for (final MapEntry(key: word, value: others) in coatWords.entries) {
    if (!RegExp('\\b$word\\b').hasMatch(lower)) continue;
    for (final other in others) {
      yield lower.replaceAll(word, other);
    }
  }
}

/// Whether [event] matches the Events search [query]: one of its
/// [eventSearchFields] contains it, ignoring case and the spaces around
/// it. A blank query matches every event.
bool eventMatches(
  AppEvent event,
  String query, {
  String? deviceId,
  AppLocalizations? l,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return eventSearchFields(
    event,
    deviceId: deviceId,
    l: l,
  ).any((f) => f.toLowerCase().contains(q));
}

/// The events search at the top of the Monitoring tab: a search icon
/// button until tapped, then a text field, focused so the user can type;
/// what's typed goes to [value] (the timeline's [EventFilters.search]) as
/// it's typed. It folds back into the icon when it loses focus empty, or
/// with its x, which clears it first; while it has text it stays open.
/// "do a barrel roll" spins the screen ([BarrelRoll]).
class EventSearch extends StatefulWidget {
  const EventSearch({super.key, required this.value});

  final ValueNotifier<String> value;

  /// The open field's widest; it gives up room on a narrow phone.
  static const double maxWidth = 280;

  @override
  State<EventSearch> createState() => _EventSearchState();
}

class _EventSearchState extends State<EventSearch> {
  late final _controller = TextEditingController(text: widget.value.value);
  final _focus = FocusNode(debugLabel: 'event-search');

  /// Whether the field shows: open with a search kept from before.
  late bool _open = widget.value.value.isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.value.addListener(_onValue);
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(EventSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      oldWidget.value.removeListener(_onValue);
      widget.value.addListener(_onValue);
      _onValue();
    }
  }

  @override
  void dispose() {
    widget.value.removeListener(_onValue);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Follows [EventSearch.value] when it's changed elsewhere (cleared when
  /// an event it hides is opened).
  void _onValue() {
    final text = widget.value.value;
    if (_controller.text != text) _controller.text = text;
    if (text.isNotEmpty && !_open) setState(() => _open = true);
    if (text.isEmpty && _open && !_focus.hasFocus) {
      setState(() => _open = false);
    }
  }

  /// Folds back once it's left empty.
  void _onFocus() {
    if (!_focus.hasFocus && _controller.text.isEmpty && _open) {
      setState(() => _open = false);
    }
  }

  void _close() {
    _controller.clear();
    widget.value.value = '';
    _focus.unfocus();
    setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) {
      return IconButton(
        key: const Key('event-search-open'),
        tooltip: context.l10n.eventsSearch,
        icon: const Icon(Icons.search),
        onPressed: () {
          setState(() => _open = true);
          // Focused once it's built, so the keyboard comes up.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _focus.requestFocus();
          });
        },
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: EventSearch.maxWidth),
      child: TextField(
        key: const Key('event-search'),
        controller: _controller,
        focusNode: _focus,
        onChanged: (text) {
          // Rolls as the phrase is finished, not on every key after it.
          if (BarrelRoll.asks(text) && !BarrelRoll.asks(widget.value.value)) {
            BarrelRoll.roll(context);
          }
          widget.value.value = text;
        },
        onSubmitted: (text) {
          if (text.isEmpty) _close();
          if (BarrelRoll.asks(text)) BarrelRoll.roll(context);
        },
        textInputAction: TextInputAction.search,
        // Filled and rounded, with no outline, as phone apps' search
        // fields are.
        decoration: InputDecoration(
          isDense: true,
          hintText: context.l10n.eventsSearch,
          prefixIcon: const Icon(Icons.search, size: 20),
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(20)),
            borderSide: BorderSide.none,
          ),
          suffixIcon: IconButton(
            key: const Key('event-search-clear'),
            tooltip: context.l10n.eventsSearchClear,
            icon: const Icon(Icons.close, size: 18),
            visualDensity: VisualDensity.compact,
            onPressed: _close,
          ),
        ),
      ),
    );
  }
}

/// The event counts beside the [EventSearch], as "3 / 12": *all* is
/// every event of [profileId] on this device ([EventTimeline.ofProfile]:
/// recorded here, restored, or fetched from the cloud, so it grows as sync
/// brings more), and *matching* those of them left after the search and
/// the filters: what the [EventTimeline] shows, from the same
/// [EventFilters.viewOf].
class EventCount extends StatelessWidget {
  const EventCount({
    super.key,
    required this.log,
    required this.filters,
    required this.profileId,
    required this.deviceId,
  });

  final EventLog log;
  final EventFilters filters;

  /// The signed-in account's profile; null signed out.
  final String? profileId;
  final String? deviceId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Recognition tags clips once they're recorded: count again when a
    // clip's tags or object tags change.
    listenable: Listenable.merge([log, filters, log.annotations]),
    builder: (context, _) {
      final view = filters.viewOf(
        log,
        deviceId: deviceId,
        profileId: profileId,
        l: context.l10n,
      );
      final all = view.mine.length;
      final shown = view.shown.length;
      final theme = Theme.of(context);
      return Tooltip(
        message: context.l10n.eventsCountTooltip(shown, all),
        child: Text(
          '$shown / $all',
          key: const Key('event-count'),
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    },
  );
}

/// Deletes one event from its card's header, beside its indicators, after
/// asking ([deleteEventAfterConfirming]), as its details' Delete button
/// does.
class EventDeleteButton extends StatelessWidget {
  const EventDeleteButton({
    super.key,
    required this.event,
    required this.delete,
  });

  final AppEvent event;
  final DeleteEvent delete;

  @override
  Widget build(BuildContext context) => IconButton(
    key: Key('event-delete-${event.id}'),
    tooltip: context.l10n.eventDelete,
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
    iconSize: 18,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    icon: const Icon(Icons.delete_outline),
    onPressed: () => deleteEventAfterConfirming(
      context,
      event: event,
      delete: delete,
      onDeleted: () {},
    ),
  );
}

/// Deletes every event the list shows (the filters' [EventView.shown]) of
/// the signed-in profile, after asking with their count
/// ([deleteEventsAfterConfirming]): at the far right of the events' top
/// row. Signed out (nothing can be deleted), it isn't there; with nothing
/// shown, it's disabled.
class DeleteShownEvents extends StatelessWidget {
  const DeleteShownEvents({
    super.key,
    required this.log,
    required this.filters,
    required this.profileId,
    required this.deviceId,
  });

  final EventLog log;
  final EventFilters filters;
  final String? profileId;
  final String? deviceId;

  @override
  Widget build(BuildContext context) {
    final scope = EventDetailsScope.maybeOf(context);
    final delete = scope?.deleteEvents;
    if (delete == null || scope?.profileId == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: Listenable.merge([log, filters, log.annotations]),
      builder: (context, _) {
        final shown = [
          for (final e
              in filters
                  .viewOf(
                    log,
                    deviceId: deviceId,
                    profileId: profileId,
                    l: context.l10n,
                  )
                  .shown)
            if (scope!.canDelete(e)) e,
        ];
        return IconButton(
          key: const Key('events-delete-all'),
          tooltip: context.l10n.eventsDeleteAll,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_sweep_outlined),
          onPressed: shown.isEmpty
              ? null
              : () => deleteEventsAfterConfirming(
                  context,
                  events: shown,
                  delete: delete,
                ),
        );
      },
    );
  }
}

/// The device an event was taken on, small and quiet above its card in the
/// timeline: its operating system's icon ([DeviceOs.iconOf]; no name, for
/// the room) and its ID, this device's in bold; a fetched camera's name
/// before it ([cameraName]: "Garden | device"). Tapping it searches for
/// the device ([value], the timeline's [EventFilters.search]): only its
/// events show ([EventFilters.showDevice]); tapped again, the search
/// clears and every device's show.
class EventDeviceTag extends StatelessWidget {
  const EventDeviceTag({
    super.key,
    required this.device,
    required this.thisDevice,
    required this.value,
    this.os,
    this.cameraName,
  });

  final String device;

  /// The camera's name ([AppEvent.cameraName]), shown before [device].
  final String? cameraName;

  /// The operating system the event was recorded on, if it says: its icon
  /// (no name, so the device's has the room).
  final String? os;

  /// Whether [device] is this device.
  final bool thisDevice;

  /// The events search ([EventFilters.search]).
  final ValueNotifier<String> value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final only = EventSearchScope.isActive(value.value, device);
    final color = only ? scheme.primary : scheme.onSurfaceVariant;
    return Tooltip(
      message: only
          ? context.l10n.eventsShowEveryDevice
          : context.l10n.eventsShowDevice,
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => EventSearchScope.toggle(value, device),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(DeviceOs.iconOf(os), size: 14, color: color),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      cameraName == null ? device : '$cameraName | $device',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: color,
                        fontWeight: thisDevice || only ? FontWeight.bold : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The small "Show system events" toggle in the Monitoring tab's top row,
/// after the count: an icon, no label (its tooltip names it), highlighted
/// while on, switching [value] ([EventFilters.showSystemEvents]). On in
/// DEV, off otherwise, at launch.
class ShowSystemEvents extends StatelessWidget {
  const ShowSystemEvents({super.key, required this.value});

  final ValueNotifier<bool> value;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: value,
    builder: (context, on, _) {
      final scheme = Theme.of(context).colorScheme;
      return IconButton(
        key: const Key('show-system-events'),
        isSelected: on,
        tooltip: on
            ? context.l10n.eventsHideSystem
            : context.l10n.eventsShowSystem,
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
        selectedIcon: Icon(Icons.settings_suggest, color: scheme.primary),
        icon: const Icon(Icons.settings_suggest_outlined),
        onPressed: () => value.value = !on,
      );
    },
  );
}

/// The small "Show events with no one" toggle beside [ShowSystemEvents]:
/// an icon, no label (its tooltip names it), highlighted while on,
/// switching [value] ([EventFilters.showEventsWithNoOne]). Off at launch:
/// only the grabs with a person or pet ([EventTimeline.hasSomeone]).
class ShowEventsWithNoOne extends StatelessWidget {
  const ShowEventsWithNoOne({super.key, required this.value});

  final ValueNotifier<bool> value;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: value,
    builder: (context, on, _) {
      final scheme = Theme.of(context).colorScheme;
      return IconButton(
        key: const Key('show-events-with-no-one'),
        isSelected: on,
        tooltip: on
            ? context.l10n.eventsHideNoOne
            : context.l10n.eventsShowNoOne,
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
        selectedIcon: Icon(Icons.pets, color: scheme.primary),
        icon: const Icon(Icons.pets_outlined),
        onPressed: () => value.value = !on,
      );
    },
  );
}

/// Turns grouped mode on and off ([EventFilters.grouped]): an icon with no
/// label in the events' top row, after the other toggles; on by default.
class GroupEvents extends StatelessWidget {
  const GroupEvents({super.key, required this.value});

  final ValueNotifier<bool> value;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: value,
    builder: (context, on, _) {
      final scheme = Theme.of(context).colorScheme;
      return IconButton(
        key: const Key('events-grouped'),
        isSelected: on,
        tooltip: on ? context.l10n.eventsUngroup : context.l10n.eventsGroup,
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
        selectedIcon: Icon(Icons.workspaces, color: scheme.primary),
        icon: const Icon(Icons.workspaces_outlined),
        onPressed: () => value.value = !on,
      );
    },
  );
}

/// A group's header in the grouped events list ([EventFilters.grouped]):
/// its square in its color (its dot on the map), an icon telling a named
/// subject, a general subject (what recognition saw: a human, a cat) and
/// a tag apart, its name and how many events it has; "No subject or tag"
/// for the rest.
class EventGroupHeader extends StatelessWidget {
  const EventGroupHeader({super.key, required this.group});

  final EventGroup group;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final color = group.color;
    return Semantics(
      header: true,
      child: Row(
        children: [
          if (color != null) ...[
            Container(width: 12, height: 12, color: color),
            const SizedBox(width: 6),
          ],
          Icon(
            switch (group.kind) {
              EventGroupKind.subject => Icons.person_outline,
              EventGroupKind.generalSubject => Icons.visibility_outlined,
              EventGroupKind.tag => Icons.label_outline,
              EventGroupKind.other => Icons.more_horiz,
            },
            size: 16,
            color: muted,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              group.kind == EventGroupKind.other
                  ? l.eventsGroupOther
                  : group.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            l.eventsGroupCount(group.events.length),
            style: theme.textTheme.labelSmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// One row of the events list: a group's header (grouped mode) or an
/// event's card, under its group if any; [key] is unique in the list.
typedef _TimelineRow = ({EventGroup? header, AppEvent? event, String key});

/// An event in the feed (the Monitoring timeline): one rounded card, a
/// header row on top ([header]: the device and the copies) and the event's
/// own card under it ([child]), drawn square and borderless so the two read
/// as one card.
class FeedCard extends StatelessWidget {
  const FeedCard({super.key, required this.header, required this.child});

  final Widget header;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      key: const Key('feed-card'),
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: header,
          ),
          Theme(
            data: theme.copyWith(
              cardTheme: theme.cardTheme.copyWith(
                shape: const RoundedRectangleBorder(),
              ),
            ),
            child: child,
          ),
        ],
      ),
    );
  }
}

class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event});

  final AppEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final detail = event.displayDetail(l);
    return Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(event.icon, size: 20, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.displayTitle(l),
                    style: theme.textTheme.titleSmall,
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatEventTime(event.time),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
