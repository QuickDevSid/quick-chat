import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'models.dart';

/// Notifications the app shows itself. Used while it runs in the background without
/// Firebase; with Firebase the server sends them, see push.dart.
class Notifications {
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Returns the contact whose notification started the app, if any.
  Future<int?> init(void Function(int contactId) onTap) async {
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: (response) {
        final id = int.tryParse(response.payload ?? '');
        if (id != null) onTap(id);
      },
    );
    // Push messages from the server use this channel too, so it has to exist beforehand.
    await _android?.createNotificationChannel(const AndroidNotificationChannel(
      'messages',
      'Messages',
      description: 'New chat messages',
      importance: Importance.high,
    ));
    final launch = await _plugin.getNotificationAppLaunchDetails();
    return (launch?.didNotificationLaunchApp ?? false)
        ? int.tryParse(launch?.notificationResponse?.payload ?? '')
        : null;
  }

  Future<void> askPermission() async {
    await _android?.requestNotificationsPermission();
  }

  /// One notification per chat, replaced by newer messages. [private] hides the text.
  Future<void> show(Contact c, {required bool private}) => _plugin.show(
        id: c.id,
        title: private ? 'Quick Chat' : c.name,
        body: private ? 'New message' : c.preview,
        payload: '${c.id}',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'messages',
            'Messages',
            channelDescription: 'New chat messages',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.message,
            visibility: NotificationVisibility.private,
          ),
        ),
      );

  Future<void> clearAll() => _plugin.cancelAll();
}
