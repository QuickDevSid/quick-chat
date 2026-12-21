import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'models.dart';

/// Downloaded attachments, kept in the app's private cache folder.
class ChatFiles {
  ChatFiles._();

  static final _running = <int, Future<File>>{};

  static Future<Directory> _folder() async => Directory('${(await getTemporaryDirectory()).path}/chat');

  /// The local copy of an attachment, downloaded the first time.
  static Future<File> get(Api api, Message m) => _running[m.id] ??= _get(api, m).whenComplete(() {
        _running.remove(m.id);
      });

  static Future<File> _get(Api api, Message m) async {
    // A folder per message, so equal file names do not collide and the name stays readable.
    final name = m.file!.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${(await _folder()).path}/${m.id}/$name');
    return await file.exists() ? file : api.download(m.id, file);
  }

  /// On logout nothing of the conversations may stay on the phone.
  static Future<void> clear() async {
    try {
      await DefaultCacheManager().emptyCache();
      final folder = await _folder();
      if (await folder.exists()) await folder.delete(recursive: true);
    } on FileSystemException {
      // A file still in use; Android clears the cache folder itself when needed.
    }
  }
}
