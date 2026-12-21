import 'dart:async';
import 'dart:io';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/api.dart';
import '../core/chat_controller.dart';
import '../core/models.dart';
import '../screens/send_files_screen.dart';
import '../theme.dart';
import 'attachments.dart';
import 'bubble.dart';
import 'common.dart';

/// The text field with emoji, attachments, reply, edit and voice recording.
class Composer extends StatefulWidget {
  const Composer({super.key, required this.chat, required this.contactId, required this.onSent});
  final ChatController chat;
  final int contactId;
  final VoidCallback onSent;

  @override
  State<Composer> createState() => ComposerState();
}

class ComposerState extends State<Composer> {
  static const _maxFiles = 10;
  static const _maxVoice = Duration(minutes: 5);

  late final _text = TextEditingController(text: widget.chat.draft);
  final _focus = FocusNode();
  Message? _replyTo, _editing;
  bool _emoji = false, _saving = false;

  /// Created by the first recording, not by every chat that is opened.
  AudioRecorder? _recorder;

  /// Set while recording.
  String? _recordPath;
  Timer? _recordTimer;
  Duration _recorded = Duration.zero;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus && _emoji) setState(() => _emoji = false);
    });
  }

  @override
  void dispose() {
    if (_editing == null) widget.chat.draft = _text.text;
    _recordTimer?.cancel();
    if (_recordPath != null) _recorder?.cancel();
    _recorder?.dispose();
    stopAudio();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /* ----------------------------------------------------- Reply and edit */

  void reply(Message m) {
    if (_editing != null) _text.clear();
    setState(() {
      _editing = null;
      _replyTo = m;
    });
    _focus.requestFocus();
  }

  void edit(Message m) {
    setState(() {
      _replyTo = null;
      _editing = m;
    });
    _text.text = m.text;
    _focus.requestFocus();
  }

  void _clearContext() {
    if (_editing != null) _text.clear();
    setState(() => _editing = _replyTo = null);
  }

  /* --------------------------------------------------------------- Send */

  Future<void> _send() async {
    final text = _text.text.trim();
    final editing = _editing;
    if (editing != null) {
      if (_saving || (text.isEmpty && editing.file == null)) return;
      setState(() => _saving = true);
      try {
        if (text != editing.text) await widget.chat.edit(editing, text);
        if (mounted) _clearContext();
      } catch (e) {
        if (mounted) showError(context, e);
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }
    if (text.isEmpty) return;
    widget.chat.send(Outgoing(text: text, replyTo: _replyTo));
    _text.clear();
    setState(() => _replyTo = null);
    widget.onSent();
  }

  /* -------------------------------------------------------- Attachments */

  Future<void> _attach() async {
    _focus.unfocus();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            for (final (value, icon, label, color) in const [
              ('document', Icons.description, 'Document', Color(0xFF7F66FF)),
              ('camera', Icons.photo_camera, 'Camera', Color(0xFFE0457B)),
              ('gallery', Icons.photo_library, 'Gallery', Color(0xFF007BFC)),
              ('audio', Icons.headphones, 'Audio', Color(0xFFE9692C)),
            ])
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pop(context, value),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: context.chat.muted.withValues(alpha: 0.25)),
                      ),
                      child: Icon(icon, color: color),
                    ),
                    Text(label, style: const TextStyle(fontSize: 13)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
    if (choice == null) return;

    try {
      final picked = switch (choice) {
        'camera' => [?await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2560, imageQuality: 88)],
        'gallery' => await ImagePicker().pickMultipleMedia(limit: _maxFiles),
        _ => [
            for (final f in await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: choice == 'audio'
                  ? const ['mp3', 'wav', 'ogg', 'm4a', 'aac']
                  : Api.allowedExtensions,
            ))
              XFile(f.path!, name: f.name),
          ],
      };
      await _sendFiles(picked);
    } on PlatformException {
      _notice('That could not be opened. Check the app permissions in your phone settings.');
    }
  }

  Future<void> _sendFiles(List<XFile> picked) async {
    final files = <ChosenFile>[];
    for (final f in picked) {
      final name = f.name;
      final size = await f.length();
      if (!Api.allowedExtensions.contains(name.split('.').last.toLowerCase())) {
        _notice('$name: this file type is not allowed.');
      } else if (size > Api.maxFileBytes) {
        _notice('$name is larger than ${fileSize(Api.maxFileBytes)}.');
      } else if (files.length == _maxFiles) {
        _notice('You can send up to $_maxFiles files at once.');
        break;
      } else {
        files.add((path: f.path, name: name, size: size));
      }
    }
    if (files.isEmpty || !mounted) return;

    final editing = _editing != null;
    final caption = await Navigator.of(context).push(MaterialPageRoute<String>(
      builder: (_) => SendFilesScreen(
        files: files,
        to: StoreScope.read(context).contact(widget.contactId)?.firstName ?? '',
        caption: editing ? '' : _text.text,
      ),
    ));
    if (caption == null || !mounted) return;

    // One message per file; the caption and quote go with the first.
    for (final (i, f) in files.indexed) {
      widget.chat.send(Outgoing(
        text: i == 0 ? caption : '',
        path: f.path,
        fileName: f.name,
        replyTo: i == 0 ? _replyTo : null,
      ));
    }
    _text.clear();
    setState(() => _editing = _replyTo = null);
    widget.onSent();
  }

  /* -------------------------------------------------------------- Voice */

  Future<void> _startRecording() async {
    if (_starting || _recordPath != null) return;
    _starting = true;
    try {
      final recorder = _recorder ??= AudioRecorder();
      if (!await recorder.hasPermission()) {
        _notice('Allow the microphone in your phone settings to record voice messages.');
        return;
      }
      await stopAudio();
      final path = '${(await getTemporaryDirectory()).path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
      await recorder.start(const RecordConfig(bitRate: 48000, numChannels: 1), path: path);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      _focus.unfocus();
      setState(() {
        _recordPath = path;
        _recorded = Duration.zero;
        _emoji = false;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _recorded += const Duration(seconds: 1));
        if (_recorded >= _maxVoice) _stopRecording(send: true);
      });
    } catch (_) {
      _notice('Recording could not be started.');
    } finally {
      _starting = false;
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    final path = _recordPath;
    if (path == null) return;
    final tooShort = _recorded < const Duration(seconds: 1);
    _recordTimer?.cancel();
    setState(() => _recordPath = null);
    if (!send || tooShort) {
      await _recorder?.cancel();
      if (send) _notice('That recording was too short.');
      return;
    }
    await _recorder?.stop();
    if (!mounted || !await File(path).exists()) return;
    widget.chat.send(Outgoing(path: path, fileName: 'voice-message.m4a', voice: true, replyTo: _replyTo));
    setState(() => _replyTo = null);
    widget.onSent();
  }

  /* -------------------------------------------------------------- Build */

  void _toggleEmoji() {
    if (_emoji) {
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _emoji = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contact = StoreScope.read(context).contact(widget.contactId);
    final quoted = _editing ?? _replyTo;
    return PopScope(
      canPop: !_emoji,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _emoji = false);
      },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 6, children: [
            Expanded(
              child: Material(
                color: context.chat.theirs,
                borderRadius: BorderRadius.circular(26),
                clipBehavior: Clip.antiAlias,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (quoted != null)
                    QuoteBox(
                      title: _editing != null ? 'Edit message' : (quoted.mine ? 'You' : contact?.firstName ?? ''),
                      text: quoted.summary,
                      onClose: _clearContext,
                    ),
                  _recordPath == null ? _field(context) : _recording(context),
                ]),
              ),
            ),
            ListenableBuilder(listenable: Listenable.merge([_text, widget.chat]), builder: (context, _) => _button()),
          ]),
        ),
        if (_emoji) _emojiPicker(context),
      ]),
    );
  }

  Widget _field(BuildContext context) {
    final muted = context.chat.muted;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      IconButton(
        tooltip: _emoji ? 'Keyboard' : 'Emoji',
        onPressed: _toggleEmoji,
        icon: Icon(_emoji ? Icons.keyboard_outlined : Icons.emoji_emotions_outlined, color: muted),
      ),
      Expanded(
        child: TextField(
          controller: _text,
          focusNode: _focus,
          minLines: 1,
          maxLines: 6,
          maxLength: Api.maxText,
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => widget.chat.typing(),
          style: const TextStyle(fontSize: 16.5),
          decoration: InputDecoration(
            hintText: 'Message',
            hintStyle: TextStyle(color: muted),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
      ),
      if (_editing == null)
        IconButton(
          tooltip: 'Attach files',
          onPressed: widget.chat.isLoaded ? _attach : null,
          icon: Icon(Icons.attach_file, color: muted),
        ),
    ]);
  }

  Widget _recording(BuildContext context) => Row(children: [
        IconButton(
          tooltip: 'Discard recording',
          onPressed: () => _stopRecording(send: false),
          icon: Icon(Icons.delete_outline, color: context.scheme.error),
        ),
        Icon(Icons.fiber_manual_record, color: context.scheme.error, size: 14),
        const SizedBox(width: 8),
        Text(
          '${_recorded.inMinutes}:${(_recorded.inSeconds % 60).toString().padLeft(2, '0')}',
          style: const TextStyle(fontSize: 16, fontFeatures: [FontFeature.tabularFigures()]),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text('Recording...', style: TextStyle(color: context.chat.muted))),
      ]);

  Widget _button() {
    final recording = _recordPath != null;
    final mic = !recording && _editing == null && _text.text.trim().isEmpty;
    return IconButton.filled(
      tooltip: mic ? 'Record a voice message' : (_editing != null ? 'Save' : 'Send'),
      style: IconButton.styleFrom(fixedSize: const Size.square(50)),
      onPressed: !widget.chat.isLoaded || _saving
          ? null
          : mic
              ? _startRecording
              : (recording ? () => _stopRecording(send: true) : _send),
      icon: Icon(mic ? Icons.mic : (_editing != null ? Icons.check : Icons.send_rounded)),
    );
  }

  Widget _emojiPicker(BuildContext context) {
    final background = context.scheme.surface, accent = context.scheme.primary;
    return EmojiPicker(
      textEditingController: _text,
      onEmojiSelected: (_, _) => widget.chat.typing(),
      config: Config(
        height: 290,
        emojiViewConfig: EmojiViewConfig(backgroundColor: background, columns: 8),
        categoryViewConfig: CategoryViewConfig(
          backgroundColor: background,
          indicatorColor: accent,
          iconColorSelected: accent,
          iconColor: context.chat.muted,
        ),
        bottomActionBarConfig: const BottomActionBarConfig(enabled: false),
        skinToneConfig: SkinToneConfig(dialogBackgroundColor: background),
      ),
    );
  }
}
