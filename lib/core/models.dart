/// Data as returned by the chat-app API (see Chat_app_controller.php).
library;

class Contact {
  Contact.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        name = j['name'] as String? ?? '',
        email = j['email'] as String? ?? '',
        mobile = j['mobile'] as String? ?? '',
        photo = j['photo'] as String? ?? '',
        online = j['online'] as bool? ?? false,
        seen = j['seen'] as String? ?? '',
        lastId = j['last_id'] as int? ?? 0,
        preview = j['preview'] as String? ?? '',
        time = j['time'] as String? ?? '',
        unread = j['unread'] as int? ?? 0,
        tick = j['tick'] as String? ?? '',
        isSelf = j['is_self'] as bool? ?? false;

  final int id;
  final String name, email, mobile;

  /// Path below the server address, empty when there is no photo.
  final String photo;
  final bool online;
  final String seen;
  final int lastId;
  final String preview, time;
  final int unread;

  /// sent, delivered or read when the latest message is mine, otherwise empty.
  final String tick;
  final bool isSelf;

  String get title => isSelf ? '$name (You)' : name;
  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    String first(String w) => String.fromCharCode(w.runes.first);
    return (first(words.first) + (words.length > 1 ? first(words.last) : '')).toUpperCase();
  }

  /// Only what the app needs to start before the server has answered.
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'mobile': mobile, 'photo': photo};
}

enum FileKind { image, video, audio, voice, doc }

class ChatFile {
  ChatFile.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String? ?? 'file',
        size = j['size'] as int? ?? 0,
        kind = FileKind.values.asNameMap()[j['kind']] ?? FileKind.doc;

  final String name;
  final int size;
  final FileKind kind;

  String get extension => name.contains('.') ? name.split('.').last.toUpperCase() : 'FILE';
}

class Reaction {
  Reaction.fromJson(Map<String, dynamic> j)
      : emoji = j['emoji'] as String,
        count = j['count'] as int,
        mine = j['mine'] as bool;

  final String emoji;
  final int count;
  final bool mine;
}

class Reply {
  Reply.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        mine = j['mine'] as bool,
        text = j['text'] as String? ?? '';

  final int id;
  final bool mine;
  final String text;
}

class Message {
  Message.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        mine = j['mine'] as bool,
        text = j['text'] as String? ?? '',
        day = j['day'] as String,
        date = j['date'] as String,
        time = j['time'] as String,
        deleted = j['deleted'] as bool,
        edited = j['edited'] as bool,
        file = j['file'] == null ? null : ChatFile.fromJson(j['file'] as Map<String, dynamic>),
        reply = j['reply'] == null ? null : Reply.fromJson(j['reply'] as Map<String, dynamic>),
        reactions = [for (final r in j['reactions'] as List) Reaction.fromJson(r as Map<String, dynamic>)],
        info = (j['info'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, '$v'));

  final int id;
  final bool mine;
  final String text;

  /// yyyy-MM-dd, used for grouping.
  final String day;

  /// Readable forms, formatted by the server.
  final String date, time;
  final bool deleted, edited;
  final ChatFile? file;
  final Reply? reply;
  final List<Reaction> reactions;

  /// sent / delivered / seen times; only for my own messages.
  final Map<String, String>? info;

  String get summary {
    if (deleted) return 'Message deleted';
    if (text.isNotEmpty) return text;
    return switch (file?.kind) {
      FileKind.image => '📷 Photo',
      FileKind.video => '🎬 Video',
      FileKind.voice => '🎤 Voice message',
      _ => file?.name ?? '',
    };
  }
}

/// A message on its way to the server.
class Outgoing {
  Outgoing({this.text = '', this.path, this.fileName, this.voice = false, this.replyTo});

  final String text;
  final String? path, fileName;
  final bool voice;
  final Message? replyTo;

  double progress = 0;
  String? error;
}

String fileSize(int bytes) {
  if (bytes >= 1048576) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

/// "Today", "Yesterday" or the date, for the chips between messages.
String dayLabel(Message m, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final day = DateTime.parse(m.day);
  // UTC, so a daylight-saving change cannot make a day shorter than 24 hours.
  final diff = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(day.year, day.month, day.day))
      .inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return m.date;
}
