import 'dart:async';

import 'package:flutter/foundation.dart';

import 'camera/capture_all.dart';
import 'clips.dart';
import 'events.dart';

/// Where a grab asked of a device ([DeviceGrabs]) stands.
enum DeviceGrabState {
  /// Asked, and waiting for the device's clip.
  asking,

  /// The device's clip arrived ([DeviceGrab.event]).
  done,

  /// No clip within [DeviceGrabs.waitFor]: the device is off, offline or
  /// can't take one. One arriving later still makes it [done].
  unanswered,
}

/// A grab asked of a device: its state, and its event once it's [done].
typedef DeviceGrab = ({DeviceGrabState state, AppEvent? event});

/// The grabs asked of single devices from the Profile tab's device list
/// (a clip of this device's, or a Capture all request for another one,
/// `CameraRig.askDevice`), each followed until the device's clip shows up
/// in the [log]: the list then links to it. One per device, the latest
/// asked; kept by the home screen, so they survive switching tabs.
class DeviceGrabs extends ChangeNotifier {
  DeviceGrabs(this.log, {this.waitFor = const Duration(seconds: 90)}) {
    log.addListener(_check);
  }

  final EventLog log;

  /// How long a device has to answer before its grab is
  /// [DeviceGrabState.unanswered].
  final Duration waitFor;

  final _asks = <String, _Ask>{};

  /// The grab asked of [device], if any.
  DeviceGrab? of(String device) => switch (_asks[device]) {
    null => null,
    final ask => (state: ask.state, event: ask.event),
  };

  /// Notes that [device] was asked for a grab at [at]: by a request
  /// ([AppEvent.target]; with [everyone], a request for every device),
  /// or, for [thisDevice], by taking a clip here. What's asked before is
  /// forgotten.
  void asked(
    String device, {
    required DateTime at,
    String? thisDevice,
    bool everyone = false,
  }) {
    _asks.remove(device)?.timer.cancel();
    _asks[device] = _Ask(
      at: at,
      thisDevice: thisDevice,
      everyone: everyone,
      known: {
        for (final e in log.events)
          if (e is ClipRequested) e.id,
      },
      timer: Timer(waitFor, () => _timedOut(device)),
    );
    // Already answered: a device's fresh Capture all clip.
    _check(notify: false);
    notifyListeners();
  }

  void _timedOut(String device) {
    final ask = _asks[device];
    if (ask == null || ask.state != DeviceGrabState.asking) return;
    ask.state = DeviceGrabState.unanswered;
    notifyListeners();
  }

  /// Finds the clips the asked devices answered with, among the log's.
  void _check({bool notify = true}) {
    var changed = false;
    for (final MapEntry(key: device, value: ask) in _asks.entries) {
      if (ask.state == DeviceGrabState.done) continue;
      final answer = _answerOf(device, ask);
      if (answer == null) continue;
      ask
        ..event = answer
        ..state = DeviceGrabState.done
        ..timer.cancel();
      changed = true;
    }
    if (changed && notify) notifyListeners();
  }

  /// The clip [device] answered [ask] with. This device's is any clip of
  /// its own the log didn't have when it was asked (it was taken here).
  /// Another's is a Capture all clip within [CaptureAll.captureAllWithin]
  /// of the request (the devices' clocks may differ) that the log didn't
  /// have, so an older clip fetched meanwhile isn't taken for it; or,
  /// asked by everyone's request ([_Ask.everyone]), one it took within
  /// [CaptureAll.answerAllEvery] before the request, even one the log had:
  /// the device takes no other then, as that one is fresh enough. The
  /// earliest new one, if several; else the latest fresh one.
  AppEvent? _answerOf(String device, _Ask ask) {
    final own = device == ask.thisDevice;
    ClipRequested? answer;
    ClipRequested? fresh;
    for (final e in log.events) {
      if (e is! ClipRequested) continue;
      if (EventTimeline.deviceOf(e, ask.thisDevice) != device) continue;
      final known = ask.known.contains(e.id);
      if (own) {
        if (known) continue;
      } else {
        if (e.trigger != ClipTrigger.all) continue;
        final before = ask.at.difference(e.time);
        if (known) {
          // Fresh enough for everyone's request: the device's answer.
          if (ask.everyone &&
              !before.isNegative &&
              before < CaptureAll.answerAllEvery &&
              (fresh == null || e.time.isAfter(fresh.time))) {
            fresh = e;
          }
          continue;
        }
        if (before.abs() >= CaptureAll.captureAllWithin) continue;
      }
      if (answer == null || e.time.isBefore(answer.time)) answer = e;
    }
    return answer ?? fresh;
  }

  @override
  void dispose() {
    log.removeListener(_check);
    for (final ask in _asks.values) {
      ask.timer.cancel();
    }
    super.dispose();
  }
}

class _Ask {
  _Ask({
    required this.at,
    required this.thisDevice,
    required this.everyone,
    required this.known,
    required this.timer,
  });

  final DateTime at;
  final String? thisDevice;

  /// Asked by a request for every device (the list's grab-all button).
  final bool everyone;

  /// The clips the log had when the device was asked.
  final Set<String> known;
  final Timer timer;
  DeviceGrabState state = DeviceGrabState.asking;
  AppEvent? event;
}
