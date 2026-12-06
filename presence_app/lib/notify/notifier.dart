import 'notifier_native.dart'
    if (dart.library.js_interop) 'notifier_web.dart'
    as platform;

/// Shows the user a notification from the system (or the browser), for a
/// watched subject ([SubjectWatcher]). Replaceable in tests.
abstract class Notifier {
  /// The platform's: the browser's Notification API on the web,
  /// `flutter_local_notifications` elsewhere.
  factory Notifier.platform() => platform.newPlatformNotifier();

  /// Asks the user to allow notifications (a browser asks only from a tap);
  /// whether they're allowed.
  Future<bool> requestPermission();

  /// Shows [title] and [body]; [id] replaces an earlier one with the same
  /// [id]. Nothing when notifications aren't allowed or can't show.
  Future<void> show({
    required int id,
    required String title,
    required String body,
  });
}
