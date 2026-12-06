import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'notifier.dart';

Notifier newPlatformNotifier() => _WebNotifier();

/// The browser's Notification API, while the page is open (no service
/// worker: the app's own stays as it is).
class _WebNotifier implements Notifier {
  static bool get _supported {
    try {
      return (web.window as JSObject).has('Notification');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    try {
      if (web.Notification.permission == 'granted') return true;
      final answer = await web.Notification.requestPermission().toDart;
      return answer.toDart == 'granted';
    } catch (e) {
      debugPrint('Presence: could not ask for notifications: $e');
      return false;
    }
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_supported || web.Notification.permission != 'granted') return;
    try {
      web.Notification(
        title,
        web.NotificationOptions(body: body, tag: 'presence-watch-$id'),
      );
    } catch (e) {
      debugPrint('Presence: could not notify: $e');
    }
  }
}
