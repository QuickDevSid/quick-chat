import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../config.dart';
import 'api.dart';

enum Connection { connecting, connected, offline }

/// One connection to the same Socket.IO server the web chat uses, joined to all my rooms.
/// It only carries typing events and "something changed" signals; messages come from the API.
class ChatSocket {
  ChatSocket(this._api, {required this.onChange, required this.onTyping, required this.onState});

  final Api _api;
  final void Function() onChange;
  final void Function(int userId, bool typing) onTyping;
  final void Function(Connection) onState;

  io.Socket? _socket;
  Timer? _retry;
  List<String> _rooms = [];
  bool _closed = false;

  Future<void> connect() async {
    _retry?.cancel();
    if (_closed || _socket != null) return;
    onState(Connection.connecting);

    final Map<String, dynamic> first;
    try {
      first = await _api.get('socket-token');
    } catch (_) {
      _retryLater();
      return;
    }
    if (_closed || _socket != null) return;
    _rooms = (first['rooms'] as List).cast<String>();

    // Tokens last an hour, so every reconnect asks for a new one.
    Map<String, dynamic>? fresh = first;
    final socket = _socket = io.io(
      '$socketUrl$socketNamespace',
      io.OptionBuilder()
          .setPath(socketPath)
          .setTransports(['websocket', 'polling'])
          .enableForceNew()
          .disableAutoConnect()
          .setAuthFn((done) async {
            Map<String, dynamic>? data = fresh;
            fresh = null;
            if (data == null) {
              try {
                data = await _api.get('socket-token');
                _rooms = (data['rooms'] as List).cast<String>();
              } catch (_) {
                // The server refuses the login without a token; onConnectError then retries.
              }
            }
            done({'token': data?['token'], 'projectId': socketProject});
          })
          .build(),
    );

    socket
      ..onConnect((_) {
        onState(Connection.connected);
        for (final room in _rooms) {
          socket.emit('room:join', {'roomId': room});
        }
        onChange(); // catch up on whatever was missed
      })
      ..onConnectError((_) => _retryLater())
      ..onDisconnect((reason) {
        onState(Connection.offline);
        // After a server-side disconnect the library does not reconnect on its own.
        if (reason == 'io server disconnect') _retryLater();
      })
      ..on('message:new', (_) => onChange())
      ..on('typing:update', (data) {
        if (data is! Map) return;
        final userId = int.tryParse('${data['userId']}');
        if (userId != null) onTyping(userId, data['isTyping'] == true);
      })
      ..connect();
  }

  void _retryLater() {
    if (_closed) return;
    onState(Connection.offline);
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 15), retryNow);
  }

  void retryNow() {
    _retry?.cancel();
    if (_closed) return;
    final socket = _socket;
    if (socket == null) {
      connect();
    } else if (!socket.connected) {
      socket.connect();
    }
  }

  /// Tells the other side to fetch; both clients ignore the text.
  void signal(String roomId) => _emit('message:send', {'roomId': roomId, 'text': '↻'});

  void typing(String roomId, bool on) => _emit(on ? 'typing:start' : 'typing:stop', {'roomId': roomId});

  void _emit(String event, Map<String, String> data) {
    final socket = _socket;
    if (socket != null && socket.connected) socket.emit(event, data);
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _socket?.dispose();
    _socket = null;
  }
}
