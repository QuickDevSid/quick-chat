import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api.dart';
import 'secure_storage.dart';
import 'store.dart';

/// Runs without any screen when a push arrives while the app is closed or in the
/// background. Android shows the notification itself; this only tells the server that
/// the message has reached the phone, so the sender gets the second tick.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {
  try {
    final token = await SecureStorage().read('token');
    if (token == null) return;
    await (Api()..token = token).post('contacts', {'background': 1});
  } catch (_) {
    // The tick then appears when the app is opened.
  }
}

/// Push notifications through Firebase, which also arrive when the app is closed.
class Push {
  Push(this._store);
  final AppStore _store;

  /// False until Firebase is set up: android/app/google-services.json, see README.md.
  bool available = false;

  /// Returns the contact whose notification started the app, if any.
  Future<int?> init(void Function(int contactId) onTap) async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Push notifications are off, Firebase is not set up: $e');
      return null;
    }
    available = true;
    FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);
    FirebaseMessaging.instance.onTokenRefresh.listen(_send);
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      final id = _contactId(m);
      if (id != null) onTap(id);
    });
    final first = await FirebaseMessaging.instance.getInitialMessage();
    return first == null ? null : _contactId(first);
  }

  static int? _contactId(RemoteMessage m) => int.tryParse('${m.data['contact_id']}');

  /// Tells the server where to send notifications for this login.
  Future<void> register() async {
    if (!available || !_store.signedIn) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _send(token);
    } catch (e) {
      debugPrint('Push registration failed, it is repeated at the next start: $e');
    }
  }

  Future<void> _send(String token) async {
    if (!_store.signedIn) return;
    try {
      // With the app lock on, notifications do not show the sender or the text.
      await _store.api.post('push-token', {'push_token': token, if (_store.appLock) 'private': 1});
    } on ApiException catch (e) {
      debugPrint('Push registration failed, it is repeated at the next start: $e');
    }
  }

  /// After a logout this phone may not receive anything, even if the server was offline.
  Future<void> unregister() async {
    if (!available) return;
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Offline; the server has usually removed it at logout already.
    }
  }
}
