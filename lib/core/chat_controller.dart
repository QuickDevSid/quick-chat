import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';
import 'store.dart';

/// One conversation. Kept in memory by [AppStore], so reopening a chat is instant.
class ChatController extends ChangeNotifier {
  ChatController(this._store, this.contactId);

  final AppStore _store;
  final int contactId;

  final _messages = SplayTreeMap<int, Message>();
  final outgoing = <Outgoing>[];

  String? roomId;
  String draft = '';
  String? loadError;
  bool hasMore = false, loadingOlder = false;
  int lastRead = 0, lastDelivered = 0;

  String _since = '';
  bool _syncing = false, _syncAgain = false, _sending = false, _typingSent = false;

  /// Is the chat on screen right now?
  bool _visible = false;
  Timer? _poll, _typingStop;

  bool get isLoaded => roomId != null;

  /// A long history is cut back to this many messages when the chat is closed.
  static const _keepInMemory = 100;
  List<Message>? _newestFirst;

  /// Newest first, the order the list is drawn in. Rebuilt only when messages change.
  List<Message> get newestFirst => _newestFirst ??= List.unmodifiable(_messages.values.toList().reversed);
  Message? message(int id) => _messages[id];

  String tickFor(Message m) => m.id <= lastRead ? 'read' : (m.id <= lastDelivered ? 'delivered' : 'sent');

  /* ------------------------------------------------------------ Loading */

  Future<void> show() async {
    _visible = true;
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => sync());
    await (isLoaded ? sync() : load());
  }

  void hide() {
    _visible = false;
    _poll?.cancel();
    stopTyping();
    if (_messages.length > _keepInMemory * 2) {
      while (_messages.length > _keepInMemory) {
        _messages.remove(_messages.firstKey());
      }
      hasMore = true;
      _newestFirst = null;
    }
  }

  Future<void> load() async {
    loadError = null;
    notifyListeners();
    try {
      final data = await _store.api.get('open/$contactId');
      _since = data['since'] as String;
      hasMore = data['has_more'] as bool;
      _merge(data);
      roomId = data['room_id'] as String;
      _store.refreshSoon(); // clears the unread badge
    } on ApiException catch (e) {
      loadError = e.message;
    }
    notifyListeners();
  }

  /// Fetches what changed and marks it as read, so only while the chat is on screen.
  Future<void> sync() async {
    if (!isLoaded || !_visible || !_store.foreground) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final data = await _store.api.get('sync', {
          'room_id': roomId!,
          'after_id': _messages.isEmpty ? 0 : _messages.lastKey()!,
          'since': _since,
          'seen': 1,
        });
        _since = data['since'] as String;
        if (_merge(data)) _store.refreshSoon();
      } while (_syncAgain && _visible);
    } on ApiException {
      // The next poll tries again.
    } finally {
      _syncing = false;
    }
  }

  /// [fromId] loads everything back to that message, to jump to it.
  Future<void> loadOlder({int fromId = 0}) async {
    if (!hasMore || loadingOlder || _messages.isEmpty) return;
    loadingOlder = true;
    notifyListeners();
    try {
      final data = await _store.api
          .get('history', {'room_id': roomId!, 'before_id': _messages.firstKey()!, 'from_id': fromId});
      hasMore = data['has_more'] as bool;
      _merge(data);
    } on ApiException {
      // Scrolling up again retries.
    } finally {
      loadingOlder = false;
      notifyListeners();
    }
  }

  Future<List<Message>> search(String term, {bool files = false}) async {
    if (!isLoaded) await load();
    if (!isLoaded) throw ApiException(loadError ?? 'This chat could not be opened.');
    final data = await _store.api.get('search', {'room_id': roomId!, 'q': term, 'files': files ? 1 : 0});
    return _parse(data['messages']);
  }

  List<Message> _parse(Object? list) => [for (final m in list as List) Message.fromJson(m as Map<String, dynamic>)];

  /// Returns whether a new incoming message arrived.
  bool _merge(Map<String, dynamic> data) {
    var incoming = false;
    final list = _parse(data['messages']);
    final read = max(lastRead, data['last_read'] as int? ?? 0);
    final delivered = max(lastDelivered, data['last_delivered'] as int? ?? 0);
    // Most polls bring nothing new and must not cost a redraw.
    if (list.isEmpty && read == lastRead && delivered == lastDelivered) return false;

    for (final m in list) {
      if (!m.mine && !_messages.containsKey(m.id)) incoming = true;
      _messages[m.id] = m;
    }
    _newestFirst = null;
    lastRead = read;
    lastDelivered = delivered;
    if (incoming) _store.setTyping(contactId, false);
    notifyListeners();
    return incoming;
  }

  /* ------------------------------------------------------------ Sending */

  void send(Outgoing item) {
    outgoing.add(item);
    stopTyping();
    notifyListeners();
    _pump();
  }

  void retry(Outgoing item) {
    item
      ..error = null
      ..progress = 0;
    // Back of the queue: later messages may already have been sent.
    outgoing
      ..remove(item)
      ..add(item);
    notifyListeners();
    _pump();
  }

  void discard(Outgoing item) {
    outgoing.remove(item);
    notifyListeners();
  }

  /// Sends one at a time, so messages arrive in the order they were written.
  Future<void> _pump() async {
    if (_sending || !isLoaded) return;
    _sending = true;
    try {
      while (true) {
        final item = outgoing.where((o) => o.error == null).firstOrNull;
        if (item == null) break;
        final fields = {
          'room_id': roomId!,
          'message': item.text,
          if (item.replyTo != null) 'reply_to': '${item.replyTo!.id}',
          if (item.voice) 'voice': '1',
        };
        try {
          final data = item.path == null
              ? await _store.api.post('send', fields)
              : await _store.api.upload('send', fields, item.path!, item.fileName!, (p) {
                  // Redraw in 2% steps, not for every network packet.
                  if (p - item.progress < 0.02 && p < 1) return;
                  item.progress = p;
                  notifyListeners();
                });
          outgoing.remove(item);
          _changed(data);
        } on ApiException catch (e) {
          item.error = e.message;
          notifyListeners();
        } catch (_) {
          item.error = 'This file can no longer be read.';
          notifyListeners();
        }
      }
    } finally {
      _sending = false;
    }
  }

  Future<void> edit(Message m, String text) => _change('edit', {'id': m.id, 'message': text});
  Future<void> delete(Message m) => _change('delete', {'id': m.id});
  Future<void> react(Message m, String emoji) => _change('react', {'id': m.id, 'emoji': emoji});

  Future<void> _change(String action, Map<String, Object> body) async => _changed(await _store.api.post(action, body));

  void _changed(Map<String, dynamic> data) {
    _merge({
      'messages': [data['message']],
    });
    _store.socket?.signal(roomId!);
    _store.refreshSoon();
  }

  /* ------------------------------------------------------------- Typing */

  void typing() {
    if (!isLoaded) return;
    if (!_typingSent) _store.socket?.typing(roomId!, true);
    _typingSent = true;
    _typingStop?.cancel();
    _typingStop = Timer(const Duration(seconds: 2), stopTyping);
  }

  void stopTyping() {
    _typingStop?.cancel();
    if (!_typingSent) return;
    _typingSent = false;
    _store.socket?.typing(roomId!, false);
  }
}
