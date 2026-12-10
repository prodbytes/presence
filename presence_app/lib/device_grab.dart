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
  /// ([AppEvent.target]), or, for [thisDevice], by taking a clip here.
  /// What's asked before is forgotten.
  void asked(String device, {required DateTime at, String? thisDevice}) {
    _asks.remove(device)?.timer.cancel();
    _asks[device] = _Ask(
      at: at,
      thisDevice: thisDevice,
      known: {
        for (final e in log.events)
          if (e is ClipRequested) e.id,
      },
      timer: Timer(waitFor, () => _timedOut(device)),
    );
    notifyListeners();
  }

  void _timedOut(String device) {
    final ask = _asks[device];
    if (ask == null || ask.state != DeviceGrabState.asking) return;
    ask.state = DeviceGrabState.unanswered;
    notifyListeners();
  }

  /// Finds the clips the asked devices answered with, among the log's.
  void _check() {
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
    if (changed) notifyListeners();
  }

  /// The clip [device] answered [ask] with: one the log didn't have when
  /// it was asked. This device's is any clip of its own (it was taken
  /// here); another's is a Capture all clip within
  /// [CaptureAll.captureAllWithin] of the request (the devices' clocks
  /// may differ), so an older clip fetched meanwhile isn't taken for it.
  /// The earliest, if several.
  AppEvent? _answerOf(String device, _Ask ask) {
    final own = device == ask.thisDevice;
    ClipRequested? answer;
    for (final e in log.events) {
      if (e is! ClipRequested || ask.known.contains(e.id)) continue;
      if (EventTimeline.deviceOf(e, ask.thisDevice) != device) continue;
      if (!own) {
        if (e.trigger != ClipTrigger.all) continue;
        if (e.time.difference(ask.at).abs() >= CaptureAll.captureAllWithin) {
          continue;
        }
      }
      if (answer == null || e.time.isBefore(answer.time)) answer = e;
    }
    return answer;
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
    required this.known,
    required this.timer,
  });

  final DateTime at;
  final String? thisDevice;

  /// The clips the log had when the device was asked.
  final Set<String> known;
  final Timer timer;
  DeviceGrabState state = DeviceGrabState.asking;
  AppEvent? event;
}
