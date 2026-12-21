import 'package:material_ui/material_ui.dart';

import 'core/api.dart';
import 'core/files.dart';
import 'core/notifications.dart';
import 'core/push.dart';
import 'core/secure_storage.dart';
import 'core/store.dart';
import 'screens/chat_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/lock_gate.dart';

final _navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore(api: Api(), storage: SecureStorage());
  final notifications = Notifications();
  final push = Push(store);

  void openFromNotification(int contactId) {
    final navigator = _navigator.currentState;
    if (navigator != null && store.signedIn && store.openContactId != contactId) pushChat(navigator, contactId);
  }

  store
    ..onIncoming = (contact) {
      // While using the app the chat list already shows it; a sound would only disturb.
      // With push the server already sends a notification.
      if (!store.foreground && !push.available) notifications.show(contact, private: store.appLock);
    }
    ..onSignedOut = () {
      _navigator.currentState?.popUntil((route) => route.isFirst);
      notifications.clearAll();
      push.unregister();
      ChatFiles.clear();
    }
    ..onPushSettings = push.register;

  await store.restore();
  runApp(QuickChatApp(store: store));

  var startedFrom = await notifications.init(openFromNotification);
  startedFrom ??= await push.init(openFromNotification);
  push.register();

  // Only now: the plugin has to be ready before it can ask or clear anything.
  var asked = false, wasForeground = true;
  void onChange() {
    // Ask once someone is logged in, when it is clear what the notifications are for.
    if (store.signedIn && !asked) {
      asked = true;
      notifications.askPermission();
    }
    if (store.foreground && !wasForeground) notifications.clearAll();
    wasForeground = store.foreground;
  }

  store.addListener(onChange);
  onChange();
  if (startedFrom != null) openFromNotification(startedFrom);
}

class QuickChatApp extends StatelessWidget {
  const QuickChatApp({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      // Rebuilds only for a login, logout or theme change; screens listen for the rest themselves.
      child: _Select(
        store: store,
        builder: (signedIn, themeMode) => MaterialApp(
          title: 'Quick Chat',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          theme: _light,
          darkTheme: _dark,
          themeMode: themeMode,
          builder: (_, child) => LockGate(child: child!),
          home: signedIn ? const HomeScreen() : const LoginScreen(),
        ),
      ),
    );
  }

  static final _light = buildTheme(Brightness.light), _dark = buildTheme(Brightness.dark);
}

class _Select extends StatefulWidget {
  const _Select({required this.store, required this.builder});
  final AppStore store;
  final Widget Function(bool signedIn, ThemeMode themeMode) builder;

  @override
  State<_Select> createState() => _SelectState();
}

class _SelectState extends State<_Select> {
  late bool _signedIn = widget.store.signedIn;
  late ThemeMode _themeMode = widget.store.themeMode;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_changed);
  }

  @override
  void dispose() {
    widget.store.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_signedIn == widget.store.signedIn && _themeMode == widget.store.themeMode) return;
    setState(() {
      _signedIn = widget.store.signedIn;
      _themeMode = widget.store.themeMode;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(_signedIn, _themeMode);
}
