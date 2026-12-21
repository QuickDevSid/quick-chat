import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';

/// An error whose text can be shown to the user as it is.
class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Api {
  Api({String server = cityLinkUrl, http.Client? client})
      : _base = Uri.parse(server.endsWith('/') ? server : '$server/'),
        _client = client ?? http.Client();

  static const maxFileBytes = 25 * 1024 * 1024;
  static const maxText = 5000;

  /// Same list as Chat_ajax_controller::$types.
  static const allowedExtensions = [
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'mp4', 'webm', 'mov', 'mp3', 'wav', 'ogg', 'm4a', 'aac', //
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'odt', 'ods', 'csv', 'txt', 'zip', 'rar', '7z',
  ];

  final Uri _base;
  final http.Client _client;
  String? token;

  /// Called when the server no longer accepts the token.
  void Function()? onExpired;

  Map<String, String> get headers => {'X-Chat-Token': ?token};

  String url(String path) => _base.resolve(path).toString();
  String fileUrl(int messageId) => url('chat-app/file/$messageId');

  Future<Map<String, dynamic>> get(String action, [Map<String, Object> query = const {}]) {
    final uri = _base
        .resolve('chat-app/$action')
        .replace(queryParameters: query.isEmpty ? null : query.map((k, v) => MapEntry(k, '$v')));
    return _run(http.Request('GET', uri));
  }

  Future<Map<String, dynamic>> post(String action, [Map<String, Object> body = const {}]) {
    return _run(http.Request('POST', _base.resolve('chat-app/$action'))
      ..bodyFields = body.map((k, v) => MapEntry(k, '$v')));
  }

  Future<Map<String, dynamic>> upload(
    String action,
    Map<String, String> fields,
    String path,
    String fileName,
    void Function(double) onProgress,
  ) async {
    final request = _ProgressRequest(_base.resolve('chat-app/$action'), onProgress)
      ..fields.addAll(fields)
      ..files.add(await http.MultipartFile.fromPath('file', path, filename: fileName));
    return _run(request, timeout: const Duration(minutes: 10));
  }

  /// Saves an attachment to [target]; a partial download is never left there.
  Future<File> download(int messageId, File target) async {
    final part = File('${target.path}.part');
    try {
      final request = http.Request('GET', Uri.parse(fileUrl(messageId)))..headers.addAll(headers);
      final response = await _client.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw ApiException('This file is not available.');
      await target.parent.create(recursive: true);
      await response.stream.timeout(const Duration(seconds: 30)).pipe(part.openWrite());
      return await part.rename(target.path);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('The download failed. Check your connection and try again.');
    }
  }

  Future<Map<String, dynamic>> _run(http.BaseRequest request, {Duration timeout = const Duration(seconds: 25)}) async {
    final sentToken = token;
    request.headers.addAll(headers);
    final http.Response response;
    try {
      response = await _client.send(request).then(http.Response.fromStream).timeout(timeout);
    } catch (_) {
      throw ApiException('No connection to the server. Check your internet and try again.');
    }

    if (response.statusCode == 401) {
      // Ignore answers to calls made before a logout or a new login.
      if (sentToken != null && sentToken == token) onExpired?.call();
      throw ApiException('Your session has expired. Please log in again.');
    }

    Object? data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      // An HTML error page; handled below.
    }
    if (data is! Map<String, dynamic>) {
      throw ApiException('The server had a problem (${response.statusCode}). Please try again.');
    }
    if (data['ok'] != true) throw ApiException(data['error'] as String? ?? 'Something went wrong.');
    return data;
  }
}

class _ProgressRequest extends http.MultipartRequest {
  _ProgressRequest(Uri url, this.onProgress) : super('POST', url);
  final void Function(double) onProgress;

  @override
  http.ByteStream finalize() {
    final total = contentLength;
    var sent = 0;
    return http.ByteStream(super.finalize().map((chunk) {
      sent += chunk.length;
      onProgress(sent / total);
      return chunk;
    }));
  }
}
