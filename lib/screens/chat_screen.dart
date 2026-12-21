import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../core/chat_controller.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../theme.dart';
import '../widgets/bubble.dart';
import '../widgets/common.dart';
import '../widgets/composer.dart';
import 'contact_screen.dart';
import 'search_screen.dart';

/// Opens a chat directly above the home screen, closing any other open chat.
void openChat(BuildContext context, int contactId) => pushChat(Navigator.of(context), contactId);

void pushChat(NavigatorState navigator, int contactId) {
  navigator.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => ChatScreen(contactId: contactId)),
    (route) => route.isFirst,
  );
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.contactId});
  final int contactId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final AppStore _store = StoreScope.read(context);
  late final ChatController _chat = _store.chat(widget.contactId);
  final _scroll = ScrollController();
  final _composer = GlobalKey<ComposerState>();

  /// While reading older messages, new ones wait below instead of moving the text away.
  int? _frozenAt;

  int? _targetId, _flashId;
  final _targetKey = GlobalKey();
  Timer? _flash;

  final _listKey = GlobalKey();

  /// First and last row that exist right now, to find the direction of a far away message.
  (int, int) _builtRows() {
    RenderSliverMultiBoxAdaptor? list;
    void visit(RenderObject o) => o is RenderSliverMultiBoxAdaptor ? list = o : o.visitChildren(visit);
    _listKey.currentContext?.findRenderObject()?.visitChildren(visit);
    final first = list?.firstChild, last = list?.lastChild;
    return first == null || last == null ? (0, 0) : (list!.indexOf(first), list!.indexOf(last));
  }

  @override
  void initState() {
    super.initState();
    _store.openContactId = widget.contactId;
    _scroll.addListener(_onScroll);
    // After the first frame, because loading notifies listeners straight away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _chat.show();
    });
  }

  @override
  void dispose() {
    // Another chat may already have been opened from a notification.
    if (_store.openContactId == widget.contactId) _store.openContactId = null;
    _chat.hide();
    _flash?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scroll.position;
    // Fetch the next page well before the top is reached.
    if (position.extentAfter < 1500) _chat.loadOlder();

    final away = position.pixels > 250;
    if (away && _frozenAt == null && _chat.newestFirst.isNotEmpty) {
      setState(() => _frozenAt = _chat.newestFirst.first.id);
    } else if (!away && _frozenAt != null && _targetId == null) {
      setState(() => _frozenAt = null);
    }
  }

  void _toBottom({bool animate = true}) {
    setState(() => _frozenAt = null);
    if (!_scroll.hasClients) return;
    // A long animated scroll would build every message on the way.
    if (_scroll.offset > 3000) _scroll.jumpTo(1500);
    if (animate) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      _scroll.jumpTo(0);
    }
  }

  List<Message> get _shown {
    final all = _chat.newestFirst;
    final frozen = _frozenAt;
    if (frozen == null) return all;
    final waiting = all.indexWhere((m) => m.id <= frozen);
    return waiting <= 0 ? all : all.sublist(waiting);
  }

  Future<void> _jumpTo(int id) async {
    if (_chat.message(id) == null) await _chat.loadOlder(fromId: id);
    if (!mounted || _chat.message(id) == null || !_scroll.hasClients) return;

    setState(() {
      _frozenAt ??= _chat.newestFirst.first.id;
      _targetId = id;
    });
    final list = _shown;
    final index = list.indexWhere((m) => m.id == id) + _chat.outgoing.length;
    await WidgetsBinding.instance.endOfFrame;

    for (var i = 0; i < 80 && mounted && _targetKey.currentContext == null; i++) {
      final position = _scroll.position;
      final (first, last) = _builtRows();
      // The first step uses the average row height; the rest go screen by screen.
      final next = i == 0 && index - last > 30
          ? position.maxScrollExtent * index / max(1, list.length)
          : position.pixels + (index > last ? 0.9 : (index < first ? -0.9 : 0)) * position.viewportDimension;
      _scroll.jumpTo(next.clamp(0, position.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    final target = _targetKey.currentContext;
    if (!mounted) return;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(target, alignment: 0.5, duration: const Duration(milliseconds: 200));
    }
    if (!mounted) return;
    setState(() {
      _targetId = null;
      _flashId = id;
    });
    _onScroll();
    _flash?.cancel();
    _flash = Timer(const Duration(milliseconds: 1400), () => setState(() => _flashId = null));
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _openSearch() async {
    final id = await Navigator.of(context)
        .push(MaterialPageRoute<int>(builder: (_) => SearchScreen(contactId: widget.contactId)));
    if (id != null && mounted) _jumpTo(id);
  }

  /* --------------------------------------------------------------- Menu */

  Future<void> _menu(Message m) async {
    final contact = _store.contact(widget.contactId);
    FocusScope.of(context).unfocus();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final emoji in const ['👍', '❤️', '😂', '😮', '😢', '🙏'])
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.pop(context, 'react:$emoji'),
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: m.reactions.any((r) => r.mine && r.emoji == emoji) ? context.chat.accentSoft : null,
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 28)),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            for (final (value, icon, label) in [
              ('reply', Icons.reply, 'Reply'),
              if (m.text.isNotEmpty) ('copy', Icons.copy, 'Copy text'),
              if (m.mine && m.text.isNotEmpty) ('edit', Icons.edit_outlined, 'Edit'),
              if (m.mine && !(contact?.isSelf ?? false)) ('info', Icons.info_outline, 'Message info'),
              if (m.mine) ('delete', Icons.delete_outline, 'Delete for everyone'),
            ])
              ListTile(
                leading: Icon(icon, color: value == 'delete' ? context.scheme.error : null),
                title: Text(label, style: TextStyle(color: value == 'delete' ? context.scheme.error : null)),
                onTap: () => Navigator.pop(context, value),
              ),
          ]),
        ),
      ),
    );
    if (!mounted || choice == null) return;

    switch (choice) {
      case 'reply':
        _composer.currentState?.reply(m);
      case 'edit':
        _composer.currentState?.edit(m);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.text));
      case 'info':
        await _info(m);
      case 'delete':
        if (await _confirmDelete()) await _try(() => _chat.delete(m));
      default:
        await _try(() => _chat.react(m, choice.substring('react:'.length)));
    }
  }

  Future<bool> _confirmDelete() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete this message for everyone?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
          ],
        ),
      ) ??
      false;

  Future<void> _info(Message old) {
    final m = _chat.message(old.id) ?? old;
    final tick = _chat.tickFor(m);
    String time(String key, bool done) {
      final value = m.info?[key] ?? '';
      // Messages from before these times were recorded have none to show.
      return value.isNotEmpty ? value : (done ? 'Time not recorded' : 'Not yet');
    }

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Ticks('read', size: 22), title: const Text('Seen'), subtitle: Text(time('seen', tick == 'read'))),
          ListTile(
            leading: const Ticks('delivered', size: 22),
            title: const Text('Delivered'),
            subtitle: Text(time('delivered', tick != 'sent')),
          ),
          ListTile(leading: const Ticks('sent', size: 22), title: const Text('Sent'), subtitle: Text(time('sent', true))),
        ]),
      ),
    );
  }

  /* -------------------------------------------------------------- Build */

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.scheme.surface,
      child: Stack(children: [
        // Its own layer outside the Scaffold: scrolling and the keyboard never repaint it.
        const Positioned.fill(child: RepaintBoundary(child: Wallpaper())),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: _Header(contactId: widget.contactId, onSearch: _openSearch),
          body: SafeArea(
            top: false,
            child: Column(children: [
              Expanded(
                child: ListenableBuilder(listenable: _chat, builder: (context, _) => _buildBody(context)),
              ),
              Composer(key: _composer, chat: _chat, contactId: widget.contactId, onSent: _toBottom),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (!_chat.isLoaded) {
      return _chat.loadError == null
          ? const Center(child: CircularProgressIndicator())
          : EmptyState(
              icon: Icons.cloud_off,
              title: 'Could not open this chat',
              text: _chat.loadError,
              action: 'Try again',
              onAction: _chat.load,
            );
    }

    final contact = _store.contact(widget.contactId);
    if (contact == null) {
      return const EmptyState(icon: Icons.person_off_outlined, title: 'This staff member is no longer active');
    }
    final list = _shown;
    final outgoing = _chat.outgoing;
    final waiting = _chat.newestFirst.length - list.length;

    if (list.isEmpty && outgoing.isEmpty) {
      return EmptyState(
        icon: contact.isSelf ? Icons.bookmark_border : Icons.waving_hand_outlined,
        title: contact.isSelf ? 'Your personal space' : 'No messages yet',
        text: contact.isSelf ? 'Send yourself notes, files and reminders.' : 'Say hello to ${contact.firstName}.',
      );
    }

    return Stack(children: [
      ListView.builder(
        key: _listKey,
        controller: _scroll,
        reverse: true,
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: outgoing.length + list.length + 1,
        // Lets existing rows keep their state when a new message shifts them.
        findChildIndexCallback: (key) {
          if (key is! ValueKey<int>) return null;
          final i = list.indexWhere((m) => m.id == key.value);
          return i < 0 ? null : i + outgoing.length;
        },
        itemBuilder: (context, i) {
          if (i < outgoing.length) {
            final item = outgoing[outgoing.length - 1 - i];
            return OutgoingBubble(
              key: ObjectKey(item),
              item: item,
              onRetry: () => _chat.retry(item),
              onDiscard: () => _chat.discard(item),
            );
          }
          i -= outgoing.length;
          if (i == list.length) return _top();
          return _row(contact, list[i], i + 1 < list.length ? list[i + 1] : null);
        },
      ),
      Positioned(
        right: 12,
        bottom: 12,
        child: AnimatedScale(
          scale: _frozenAt == null ? 0 : 1,
          duration: const Duration(milliseconds: 150),
          child: Badge(
            isLabelVisible: waiting > 0,
            label: Text('$waiting'),
            backgroundColor: context.scheme.primary,
            textColor: context.scheme.onPrimary,
            child: FloatingActionButton.small(
              heroTag: null,
              tooltip: 'Go to latest message',
              shape: const CircleBorder(),
              backgroundColor: context.chat.chip,
              foregroundColor: context.chat.muted,
              onPressed: _toBottom,
              child: const Icon(Icons.keyboard_double_arrow_down),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _top() => SizedBox(
        height: 44,
        child: _chat.loadingOlder
            ? const Center(child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)))
            : null,
      );

  Widget _row(Contact contact, Message m, Message? older) {
    final newDay = older == null || older.day != m.day;
    Widget bubble = MessageBubble(
      key: m.id == _targetId ? _targetKey : null,
      chat: _chat,
      contact: contact,
      message: m,
      tail: newDay || older.mine != m.mine,
      onMenu: () => _menu(m),
      onReply: () => _composer.currentState?.reply(m),
      onQuote: _jumpTo,
      onReact: (emoji) => _try(() => _chat.react(m, emoji)),
    );
    if (m.id == _flashId) {
      bubble = ColoredBox(color: context.scheme.primary.withValues(alpha: 0.18), child: bubble);
    }
    return KeyedSubtree(
      key: ValueKey(m.id),
      child: newDay
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_DayChip(dayLabel(m)), bubble])
          : bubble,
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: context.chat.chip, borderRadius: BorderRadius.circular(10)),
          child: Text(text, style: TextStyle(fontSize: 12.5, color: context.chat.muted)),
        ),
      );
}

/// Name, photo and online state. Separate, so typing updates redraw only this.
class _Header extends StatelessWidget implements PreferredSizeWidget {
  const _Header({required this.contactId, required this.onSearch});
  final int contactId;
  final VoidCallback onSearch;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final contact = store.contact(contactId);
    final typing = store.isTyping(contactId);
    final status = contact == null
        ? ''
        : contact.isSelf
            ? 'Message yourself'
            : typing
                ? 'typing...'
                : (contact.online ? 'online' : contact.seen);

    return AppBar(
      titleSpacing: 0,
      title: contact == null
          ? null
          : InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => openContact(context, contactId),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Avatar(contact, radius: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        contact.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                      if (status.isNotEmpty)
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            color: typing ? context.scheme.primary : context.chat.muted,
                          ),
                        ),
                    ]),
                  ),
                ]),
              ),
            ),
      actions: [IconButton(tooltip: 'Search in chat', icon: const Icon(Icons.search), onPressed: onSearch)],
    );
  }
}
