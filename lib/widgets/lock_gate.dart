import 'package:material_ui/material_ui.dart';
import 'package:local_auth/local_auth.dart';

import 'common.dart';

/// Fingerprint, face or the phone's own PIN.
class AppLock {
  AppLock._();
  static final _auth = LocalAuthentication();

  static Future<bool> confirm(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } on LocalAuthException {
      return false; // cancelled, or nothing set up on this phone
    }
  }

  static Future<bool> get available => _auth.isDeviceSupported();
}

/// Covers the whole app until the user has proved who they are.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  bool _asking = false, _wasLocked = false;

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    final store = StoreScope.read(context);
    if (await AppLock.confirm('Unlock Quick Chat')) store.unlock();
    _asking = false;
  }

  @override
  Widget build(BuildContext context) {
    final locked = StoreScope.of(context).locked;
    if (locked && !_wasLocked) {
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
    _wasLocked = locked;

    return Stack(children: [
      // Kept alive underneath, so nothing typed is lost.
      ExcludeFocus(excluding: locked, child: ExcludeSemantics(excluding: locked, child: widget.child)),
      if (locked)
        Positioned.fill(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: EmptyState(
              icon: Icons.lock_outline,
              title: 'Quick Chat is locked',
              action: 'Unlock',
              onAction: _unlock,
            ),
          ),
        ),
    ]);
  }
}
