import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/socket.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/lock_gate.dart';
import 'chat_screen.dart';
import 'contact_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final unread = StoreScope.of(context).unreadChats;
    return PopScope(
      // Back goes to the chat list first, then leaves the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(index: _tab, children: const [_ChatsTab(), _StaffTab(), _YouTab()]),
        ),
        floatingActionButton: _tab == 0
            ? FloatingActionButton(
                tooltip: 'New chat',
                onPressed: () => setState(() => _tab = 1),
                child: const Icon(Icons.add_comment_rounded),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(
              icon: Badge(
                isLabelVisible: unread > 0,
                backgroundColor: context.scheme.primary,
                textColor: context.scheme.onPrimary,
                label: Text('$unread'),
                child: Icon(_tab == 0 ? Icons.chat : Icons.chat_outlined),
              ),
              label: 'Chats',
            ),
            const NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'Staff',
            ),
            const NavigationDestination(
              icon: Icon(Icons.account_circle_outlined),
              selectedIcon: Icon(Icons.account_circle),
              label: 'You',
            ),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final state = StoreScope.of(context).connection;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(children: [
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: color)),
        ),
        if (state != Connection.connected)
          Text(
            state == Connection.connecting ? 'Connecting...' : 'Waiting for network...',
            style: TextStyle(color: context.chat.muted, fontSize: 13),
          ),
      ]),
    );
  }
}

/* ---------------------------------------------------------------- Chats */

class _ChatsTab extends StatefulWidget {
  const _ChatsTab();

  @override
  State<_ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<_ChatsTab> {
  final _search = TextEditingController();
  bool _unreadOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final term = _search.text.trim().toLowerCase();
    // Searching also finds staff I have not written to yet.
    final list = (term.isEmpty ? store.conversations : store.contacts)
        .where((c) => c.name.toLowerCase().contains(term) && (!_unreadOnly || c.unread > 0))
        .toList();

    return Column(children: [
      _Title('Quick Chat', color: context.scheme.primary),
      SearchPill(controller: _search, hint: 'Search chats and staff', onChanged: (_) => setState(() {})),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(spacing: 8, children: [
          for (final unread in [false, true])
            ChoiceChip(
              label: Text(unread && store.unreadChats > 0 ? 'Unread ${store.unreadChats}' : (unread ? 'Unread' : 'All')),
              selected: _unreadOnly == unread,
              showCheckmark: false,
              shape: StadiumBorder(side: BorderSide(color: context.chat.muted.withValues(alpha: 0.3))),
              onSelected: (_) => setState(() => _unreadOnly = unread),
            ),
        ]),
      ),
      Expanded(
        child: _ContactList(
          store: store,
          contacts: list,
          empty: term.isNotEmpty
              ? const EmptyState(icon: Icons.search_off, title: 'No one found')
              : _unreadOnly
                  ? const EmptyState(icon: Icons.mark_chat_read_outlined, title: 'No unread chats')
                  : const EmptyState(
                      icon: Icons.forum_outlined,
                      title: 'No chats yet',
                      text: 'Tap the button below to message someone.',
                    ),
          builder: (c) => _ChatTile(c),
        ),
      ),
    ]);
  }
}

/// Handles loading, error, empty and pull-to-refresh for both lists.
class _ContactList extends StatelessWidget {
  const _ContactList({required this.store, required this.contacts, required this.empty, required this.builder});
  final AppStore store;
  final List<Contact> contacts;
  final Widget empty;
  final Widget Function(Contact) builder;

  @override
  Widget build(BuildContext context) {
    if (!store.contactsLoaded) {
      return store.contactsError == null
          ? const Center(child: CircularProgressIndicator())
          : EmptyState(
              icon: Icons.cloud_off,
              title: 'Could not load your chats',
              text: store.contactsError,
              action: 'Try again',
              onAction: store.refresh,
            );
    }
    if (contacts.isEmpty) return empty;
    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4, bottom: 88),
        itemCount: contacts.length,
        itemBuilder: (_, i) => KeyedSubtree(key: ValueKey(contacts[i].id), child: builder(contacts[i])),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile(this.contact);
  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final c = contact;
    final typing = StoreScope.of(context).isTyping(c.id);
    final accent = context.scheme.primary, muted = context.chat.muted;
    final preview = c.preview.isEmpty && c.isSelf ? 'Message yourself' : c.preview;

    return InkWell(
      onTap: () => openChat(context, c.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          GestureDetector(onTap: () => openContact(context, c.id), child: Avatar(c, showOnline: true)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
              Row(children: [
                Expanded(
                  child: Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  c.time,
                  style: TextStyle(
                    fontSize: 12,
                    color: c.unread > 0 ? accent : muted,
                    fontWeight: c.unread > 0 ? FontWeight.w600 : null,
                  ),
                ),
              ]),
              Row(children: [
                if (!typing && c.tick.isNotEmpty) ...[Ticks(c.tick, size: 18), const SizedBox(width: 3)],
                Expanded(
                  child: Text(
                    typing ? 'typing...' : preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: typing ? accent : muted),
                  ),
                ),
                if (c.unread > 0) ...[
                  const SizedBox(width: 8),
                  Badge(
                    backgroundColor: accent,
                    textColor: context.scheme.onPrimary,
                    largeSize: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    label: Text(c.unread > 99 ? '99+' : '${c.unread}'),
                  ),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/* ---------------------------------------------------------------- Staff */

class _StaffTab extends StatefulWidget {
  const _StaffTab();

  @override
  State<_StaffTab> createState() => _StaffTabState();
}

class _StaffTabState extends State<_StaffTab> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final term = _search.text.trim().toLowerCase();
    final found = store.contacts.where((c) => c.name.toLowerCase().contains(term));
    // My own "message yourself" chat is pinned on top.
    final list = [...found.where((c) => c.isSelf), ...found.where((c) => !c.isSelf)];

    return Column(children: [
      const _Title('Staff'),
      SearchPill(controller: _search, hint: 'Search staff', onChanged: (_) => setState(() {})),
      Expanded(
        child: _ContactList(
          store: store,
          contacts: list,
          empty: const EmptyState(icon: Icons.search_off, title: 'No one found'),
          builder: (c) => ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            leading: Avatar(c, radius: 22, showOnline: true),
            title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              c.isSelf ? 'Message yourself' : (c.online ? 'online' : (c.seen.isEmpty ? 'offline' : c.seen)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.online && !c.isSelf ? context.scheme.primary : context.chat.muted),
            ),
            onTap: () => openChat(context, c.id),
          ),
        ),
      ),
    ]);
  }
}

/* ------------------------------------------------------------------ You */

class _YouTab extends StatelessWidget {
  const _YouTab();

  Future<void> _logout(BuildContext context) async {
    final store = StoreScope.read(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will stop receiving messages on this phone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Log out')),
        ],
      ),
    );
    if (yes == true) await store.logout();
  }

  Future<void> _setLock(BuildContext context, bool on) async {
    final store = StoreScope.read(context);
    if (on && !await AppLock.available) {
      if (context.mounted) showError(context, ApiException('Set a screen lock in your phone settings first.'));
      return;
    }
    // Also asked when switching off, so nobody else can remove it.
    if (await AppLock.confirm('Confirm it is you')) store.setAppLock(on);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final me = store.me;
    if (me == null) return const SizedBox.shrink();
    return ListView(children: [
      const _Title('You'),
      const SizedBox(height: 12),
      Center(child: Avatar(me, radius: 52)),
      const SizedBox(height: 14),
      Text(me.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
      const SizedBox(height: 20),
      ListTile(leading: const Icon(Icons.mail_outline), title: const Text('Email'), subtitle: Text(me.email)),
      if (me.mobile.isNotEmpty)
        ListTile(leading: const Icon(Icons.phone_outlined), title: const Text('Mobile'), subtitle: Text(me.mobile)),
      const Divider(),
      Padding(
        padding: const EdgeInsets.all(16),
        child: SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Auto'), icon: Icon(Icons.brightness_auto_outlined)),
            ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
          ],
          selected: {store.themeMode},
          showSelectedIcon: false,
          onSelectionChanged: (s) => store.setTheme(s.first),
        ),
      ),
      SwitchListTile(
        secondary: const Icon(Icons.fingerprint),
        title: const Text('App lock'),
        subtitle: const Text('Unlock with fingerprint, face or phone PIN'),
        value: store.appLock,
        onChanged: (on) => _setLock(context, on),
      ),
      const Divider(),
      ListTile(
        leading: Icon(Icons.logout, color: context.scheme.error),
        title: Text('Log out', style: TextStyle(color: context.scheme.error)),
        onTap: () => _logout(context),
      ),
    ]);
  }
}
