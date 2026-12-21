import 'dart:convert';

import 'package:quick_chat/core/api.dart';
import 'package:quick_chat/core/models.dart';
import 'package:quick_chat/core/store.dart';
import 'package:quick_chat/main.dart';
import 'package:quick_chat/widgets/bubble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class MemoryStorage implements KeyValue {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

/// Answers like Chat_app_controller.php, from memory.
class FakeServer {
  FakeServer(int count) {
    for (var i = 1; i <= count; i++) {
      messages.add(message(i, mine: i % 3 == 0, text: 'Message number $i'));
    }
  }

  final messages = <Map<String, Object?>>[];
  final calls = <String>[];
  bool expired = false, failSend = false;

  static Map<String, Object?> message(int id, {bool mine = false, String text = '', Object? file, Object? reply}) => {
        'id': id, 'mine': mine, 'text': text, 'day': '2026-12-1${id ~/ 100 % 10}', 'date': 'Dec 2026', //
        'time': '10:30 AM', 'deleted': false, 'edited': false, 'file': file, 'reply': reply, 'reactions': <Object>[],
        'info': mine ? {'sent': '10:30', 'delivered': '', 'seen': ''} : null,
      };

  static Map<String, Object?> contact(int id, String name, {int last = 0, int unread = 0, bool self = false}) => {
        'id': id, 'name': name, 'email': '$id@x.in', 'mobile': '98', 'photo': '', 'online': id == 2, //
        'seen': 'last seen today', 'last_id': last, 'preview': last > 0 ? 'Latest' : '', 'time': '10:30 AM',
        'unread': unread, 'tick': '', 'is_self': self,
      };

  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path.split('/chat-app/').last;
    calls.add(path);
    if (expired) return http.Response('{"ok":false}', 401);
    final q = r.url.queryParameters;
    List<Object?> page(Iterable<Map<String, Object?>> all) {
      final list = all.toList();
      return list.length > 50 ? list.sublist(list.length - 50) : list;
    }

    final Map<String, Object?> body;
    switch (path) {
      case 'login':
        if (r.bodyFields['password'] != 'right') {
          body = {'ok': false, 'error': 'Email or password is wrong.'};
        } else {
          body = {'token': 't', 'me': contact(1, 'Asha Kulkarni', self: true)};
        }
      case 'contacts':
        body = {
          'contacts': [
            contact(1, 'Asha Kulkarni', self: true),
            contact(2, 'Ravi Patil', last: 500, unread: 3),
            contact(3, 'Meera Joshi'),
          ],
        };
      case 'open/2':
        body = {
          'room_id': 'dm_1_2', 'since': 'now', 'messages': page(messages), 'has_more': messages.length > 50, //
          'last_read': 0, 'last_delivered': 0,
        };
      case 'history':
        final before = int.parse(q['before_id']!), from = int.parse(q['from_id']!);
        final older = messages.where((m) => (m['id']! as int) < before && (m['id']! as int) >= from);
        final list = from > 0 ? older.toList() : page(older);
        body = {'messages': list, 'has_more': (list.first! as Map)['id'] != 1};
      case 'sync':
        final after = int.parse(q['after_id']!);
        body = {
          'messages': messages.where((m) => (m['id']! as int) > after).toList(), //
          'since': 'now', 'last_read': 0, 'last_delivered': 0,
        };
      case 'send':
        if (failSend) return http.Response('down', 500);
        final m = message(messages.length + 1, mine: true, text: r.bodyFields['message']!);
        messages.add(m);
        body = {'message': m};
      default:
        body = {'ok': false, 'error': 'Unknown $path'};
    }
    return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, ...body})), 200);
  }
}

void main() {
  late FakeServer server;
  late MemoryStorage storage;
  late AppStore store;

  Future<void> start(WidgetTester tester, {int messages = 3, bool signedIn = true}) async {
    server = FakeServer(messages);
    storage = MemoryStorage();
    if (signedIn) {
      storage.values.addAll({'token': 't', 'me': jsonEncode(FakeServer.contact(1, 'Asha Kulkarni'))});
    }
    store = AppStore(
      api: Api(server: 'https://x.test/erp/', client: MockClient(server.handle)),
      storage: storage,
      useSocket: false,
    );
    addTearDown(store.stop);
    await store.restore();
    await tester.pumpWidget(QuickChatApp(store: store));
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Loading spinners never settle, so wait a fixed time instead of pumpAndSettle.
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Leaves the chat, so no timers remain at the end of the test.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    store.stop();
    await tester.pump(const Duration(seconds: 3));
  }

  testWidgets('login shows errors, then the chat list, and stores the token', (tester) async {
    await start(tester, signedIn: false);
    await tester.enterText(find.byType(TextFormField).first, 'asha@x.in');
    await tester.enterText(find.byType(TextFormField).last, 'wrong');
    await tester.tap(find.text('Log in'));
    await wait(tester);
    expect(find.text('Email or password is wrong.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).last, 'right');
    await tester.tap(find.text('Log in'));
    await wait(tester);
    expect(find.text('Ravi Patil'), findsWidgets);
    expect(storage.values['token'], 't');
    await close(tester);
  });

  testWidgets('an expired token returns to the login page and is deleted', (tester) async {
    await start(tester);
    server.expired = true;
    await store.refresh();
    await wait(tester);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.textContaining('expired'), findsOneWidget);
    expect(storage.values, isEmpty);
    await close(tester);
  });

  testWidgets('sending a message; a failed one can be retried', (tester) async {
    await start(tester);
    await tester.tap(find.text('Ravi Patil').last);
    await wait(tester);
    expect(find.textContaining('Message number 3', findRichText: true), findsOneWidget);

    server.failSend = true;
    await tester.enterText(find.byType(TextField), 'Hello 👋');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await wait(tester);
    expect(find.text('Try again'), findsOneWidget);

    server.failSend = false;
    await tester.tap(find.text('Try again'));
    await wait(tester);
    expect(find.text('Try again'), findsNothing);
    expect(server.messages.last['text'], 'Hello 👋');
    expect(find.textContaining('Hello 👋', findRichText: true), findsOneWidget);
    await close(tester);
  });

  testWidgets('older pages load on scroll; new messages do not move the text being read', (tester) async {
    await start(tester, messages: 400);
    await tester.tap(find.text('Ravi Patil').last);
    await wait(tester);
    final chat = store.chat(2);
    expect(chat.newestFirst.length, 50);

    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await wait(tester, 100);
    }
    expect(chat.newestFirst.length, greaterThan(50));
    // Only what is near the screen exists as widgets.
    expect(find.byType(MessageBubble, skipOffstage: false).evaluate().length, lessThan(45));

    final visible = find.byType(MessageBubble).first;
    final id = tester.widget<MessageBubble>(visible).message.id;
    Finder same() => find.byWidgetPredicate((w) => w is MessageBubble && w.message.id == id);
    final before = tester.getTopLeft(same());
    server.messages.add(FakeServer.message(401, text: 'Brand new'));
    await chat.sync();
    await wait(tester, 200);
    expect(tester.getTopLeft(same()), before);
    expect(find.textContaining('Brand new', findRichText: true), findsNothing);

    await tester.tap(find.byTooltip('Go to latest message'));
    await wait(tester);
    expect(find.textContaining('Brand new', findRichText: true), findsOneWidget);
    await close(tester);
    expect(chat.newestFirst.length, lessThanOrEqualTo(200));
  });

  testWidgets('tapping a quote jumps to a message that is not loaded yet', (tester) async {
    await start(tester, messages: 400);
    server.messages.last['reply'] = {'id': 20, 'mine': false, 'text': 'Message number 20'};
    await tester.tap(find.text('Ravi Patil').last);
    await wait(tester);
    await tester.tap(find.text('Message number 20'));
    await wait(tester, 4000);
    final target = find.byWidgetPredicate((w) => w is MessageBubble && w.message.id == 20);
    expect(target, findsOneWidget);
    expect(tester.getCenter(target).dy, inInclusiveRange(0, 600));
    await close(tester);
  });

  testWidgets('polls without news do not redraw the chat', (tester) async {
    await start(tester);
    await tester.tap(find.text('Ravi Patil').last);
    await wait(tester);
    var redraws = 0;
    final chat = store.chat(2)..addListener(() => redraws++);
    await chat.sync();
    expect(redraws, 0);
    await close(tester);
  });

  test('long messages are shortened without breaking characters', () {
    expect(shorten('short'), isNull);
    expect(shorten('नमस्ते ' * 300)!.length, lessThan(2100));
    final family = '👨‍👩‍👧' * 800;
    expect(family.startsWith(shorten(family)!), isTrue);
    expect(shorten(family)!.characters.length, 700);
    expect(shorten('line\n' * 40)!.split('\n').length, 18);
  });

  test('only short emoji messages are shown large', () {
    expect(isBigEmoji('❤️'), isTrue);
    expect(isBigEmoji('👍🏽👨‍👩‍👧'), isTrue);
    expect(isBigEmoji('👍👍👍👍'), isFalse);
    expect(isBigEmoji('123'), isFalse);
    expect(isBigEmoji('ok 👍'), isFalse);
  });

  test('day labels', () {
    final m = Message.fromJson(FakeServer.message(1).cast());
    expect(dayLabel(m, DateTime(2026, 12, 10, 1)), 'Today');
    expect(dayLabel(m, DateTime(2026, 12, 11)), 'Yesterday');
    expect(dayLabel(m, DateTime(2026, 12, 15)), 'Dec 2026');
  });
}
