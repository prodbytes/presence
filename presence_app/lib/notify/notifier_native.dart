import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notifier.dart';

Notifier newPlatformNotifier() => _LocalNotifier();

/// Notifications through `flutter_local_notifications` (Android, iOS,
/// Linux); none elsewhere.
class _LocalNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();

  static bool get _supported =>
      Platform.isAndroid || Platform.isIOS || Platform.isLinux;

  late final Future<bool> _ready = () async {
    if (!_supported) return false;
    try {
      return await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              // Asked for when a subject is first watched, not at launch.
              iOS: DarwinInitializationSettings(
                requestAlertPermission: false,
                requestBadgePermission: false,
                requestSoundPermission: false,
              ),
              linux: LinuxInitializationSettings(defaultActionName: 'Open'),
            ),
          ) ??
          false;
    } catch (e) {
      debugPrint('Presence: notifications unavailable: $e');
      return false;
    }
  }();

  @override
  Future<bool> requestPermission() async {
    if (!await _ready) return false;
    try {
      if (Platform.isAndroid) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            false;
      }
      if (Platform.isIOS) {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, sound: true) ??
            false;
      }
      return true;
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
    if (!await _ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'subject_watch',
            'Watched subjects',
            channelDescription: 'A watched person or pet arrived or is missing',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          linux: LinuxNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('Presence: could not notify: $e');
    }
  }
}
