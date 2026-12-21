import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'chat_controller.dart';
import 'models.dart';
import 'socket.dart';

/// Small key-value storage, so tests do not need the phone's keystore.
abstract class KeyValue {
  Future<String?> read(String key);

  /// A null value deletes the key.
  Future<void> write(String key, String? value);
}

/// Login, contact list, presence and typing: everything shared between screens.
class AppStore extends ChangeNotifier with WidgetsBindingObserver {
  AppStore({required this.api, required this.storage, this.useSocket = true}) {
    api.onExpired = () => _signOut('Your session has expired. Please log in again.');
  }

  final Api api;
  final KeyValue storage;
  final bool useSocket;

  /// Shows a notification for a chat that is not on screen.
  void Function(Contact)? onIncoming;

  /// Called when someone is logged in, and again when the app lock changes.
  void Function()? onPushSettings;

  /// Closes all open screens and clears notifications.
  void Function()? onSignedOut;

  Contact? me;
  ThemeMode themeMode = ThemeMode.system;
  List<Contact> contacts = [];
  bool contactsLoaded = false;
  String? contactsError, loginNotice;
  Connection connection = Connection.connecting;
  ChatSocket? socket;
  bool foreground = true;

  /// Asks for fingerprint, face or phone PIN when the app is opened.
  bool appLock = false, locked = false;
  DateTime? _leftAt;

  /// The contact whose chat is on screen.
  int? openContactId;

  final _typers = <int, Timer>{};
  final _chats = <int, ChatController>{};
  Timer? _poll, _soon;
  bool _refreshing = false, _refreshAgain = false;

  bool get signedIn => me != null;
  int get unreadChats => contacts.where((c) => c.unread > 0).length;
  bool isTyping(int userId) => _typers.containsKey(userId);
  Contact? contact(int id) => contacts.where((c) => c.id == id).firstOrNull;
  ChatController chat(int contactId) => _chats.putIfAbsent(contactId, () => ChatController(this, contactId));

  /// Contacts I have messages with, latest first.
  List<Contact> get conversations =>
      contacts.where((c) => c.lastId > 0).toList()..sort((a, b) => b.lastId.compareTo(a.lastId));

  /* -------------------------------------------------------------- Login */

  Future<void> restore() async {
    try {
      themeMode = ThemeMode.values.asNameMap()[await storage.read('theme')] ?? ThemeMode.system;
      appLock = locked = await storage.read('lock') == '1';
      final token = await storage.read('token');
      final saved = await storage.read('me');
      if (token != null && saved != null) {
        api.token = token;
        me = Contact.fromJson(jsonDecode(saved) as Map<String, dynamic>);
        _start();
      }
    } catch (_) {
      // Unreadable storage, for example after restoring a backup: log in again.
    }
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final data = await api.post('login', {
      'email': email,
      'password': password,
      'device': '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    });
    api.token = data['token'] as String;
    me = Contact.fromJson(data['me'] as Map<String, dynamic>);
    loginNotice = null;
    _start();
    notifyListeners();
    await storage.write('token', api.token);
    await storage.write('me', jsonEncode(me!.toJson()));
    onPushSettings?.call();
  }

  Future<void> logout() async {
    try {
      await api.post('logout');
    } on ApiException {
      // Offline: the token is removed from this phone either way.
    }
    _signOut(null);
  }

  void _signOut(String? notice) {
    if (!signedIn) return;
    stop();
    onSignedOut?.call();
    for (final chat in _chats.values) {
      chat.hide();
    }
    _chats.clear();
    api.token = null;
    me = null;
    contacts = [];
    contactsLoaded = false;
    contactsError = null;
    openContactId = null;
    appLock = locked = false;
    storage.write('lock', null);
    loginNotice = notice;
    storage.write('token', null);
    storage.write('me', null);
    notifyListeners();
  }

  void _start() {
    WidgetsBinding.instance.addObserver(this);
    foreground = true;
    _startPolling();
    refresh();
    if (!useSocket) return;
    socket = ChatSocket(
      api,
      onChange: () {
        refreshSoon();
        if (openContactId != null) chat(openContactId!).sync();
      },
      onTyping: (userId, on) {
        if (userId != me?.id) setTyping(userId, on);
      },
      onState: (state) {
        if (connection == state) return;
        connection = state;
        notifyListeners();
      },
    )..connect();
  }

  /// Ends all timers and the socket connection.
  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _soon?.cancel();
    socket?.close();
    socket = null;
    for (final timer in _typers.values) {
      timer.cancel();
    }
    _typers.clear();
  }

  void setTheme(ThemeMode mode) {
    themeMode = mode;
    storage.write('theme', mode.name);
    notifyListeners();
  }

  void setAppLock(bool on) {
    appLock = on;
    storage.write('lock', on ? '1' : null);
    onPushSettings?.call();
    notifyListeners();
  }

  void unlock() {
    locked = false;
    notifyListeners();
  }

  /* ------------------------------------------------------- Contact list */

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(Duration(seconds: foreground ? 10 : 30), (_) => refresh());
  }

  /// Groups bursts of socket events into one request.
  void refreshSoon() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), refresh);
  }

  Future<void> refresh() async {
    if (!signedIn) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    final token = api.token;
    try {
      final data = await api.post('contacts', {if (!foreground) 'background': 1});
      if (token == api.token) {
        _apply([for (final c in data['contacts'] as List) Contact.fromJson(c as Map<String, dynamic>)]);
        contactsError = null;
      }
    } on ApiException catch (e) {
      if (token == api.token) contactsError = e.message;
    } finally {
      _refreshing = false;
    }
    notifyListeners();
    if (_refreshAgain) {
      _refreshAgain = false;
      refreshSoon();
    }
  }

  void _apply(List<Contact> list) {
    final before = {for (final c in contacts) c.id: c.lastId};
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    contacts = list;
    for (final c in list) {
      if (c.isSelf) me = c;
      final reading = foreground && openContactId == c.id;
      if (contactsLoaded && !reading && c.unread > 0 && c.lastId > (before[c.id] ?? 0)) onIncoming?.call(c);
    }
    contactsLoaded = true;
  }

  void setTyping(int userId, bool on) {
    final had = _typers.containsKey(userId);
    _typers.remove(userId)?.cancel();
    // Expires by itself in case the "stopped typing" event never arrives.
    if (on) _typers[userId] = Timer(const Duration(seconds: 8), () => setTyping(userId, false));
    if (had != on) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final now = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (now == foreground) return;
    foreground = now;
    _startPolling();
    if (!now) {
      _leftAt = DateTime.now();
      return;
    }
    // A short trip to the camera or file picker does not lock the app.
    if (appLock && DateTime.now().difference(_leftAt!) > const Duration(minutes: 1)) locked = true;
    notifyListeners();
    socket?.retryNow();
    refresh();
    if (openContactId != null) chat(openContactId!).sync();
  }
}
