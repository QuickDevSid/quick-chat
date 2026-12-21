import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../core/files.dart';
import '../core/models.dart';
import '../screens/media_screen.dart';
import '../theme.dart';
import 'common.dart';

/// The photo, video, sound or document of a message.
class AttachmentView extends StatelessWidget {
  const AttachmentView({super.key, required this.message});
  final Message message;

  @override
  Widget build(BuildContext context) => switch (message.file!.kind) {
        FileKind.image => Padding(
            padding: const EdgeInsets.all(4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              // A fixed size: the list never jumps when a photo finishes loading.
              child: SizedBox.square(dimension: 250, child: PhotoThumb(message: message)),
            ),
          ),
        FileKind.video => Padding(
            padding: const EdgeInsets.all(4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 250, height: 150, child: VideoTile(message: message)),
            ),
          ),
        FileKind.voice || FileKind.audio => AudioTile(message: message),
        FileKind.doc => DocumentTile(message: message),
      };
}

class PhotoThumb extends StatelessWidget {
  const PhotoThumb({super.key, required this.message});
  final Message message;

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.read(context).api;
    final placeholder = ColoredBox(
      color: context.chat.field,
      child: Center(child: Icon(Icons.image_outlined, color: context.chat.muted, size: 36)),
    );
    return Semantics(
      button: true,
      label: 'Photo ${message.file!.name}',
      child: GestureDetector(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => PhotoScreen(message: message))),
        child: CachedNetworkImage(
          imageUrl: api.fileUrl(message.id),
          httpHeaders: api.headers,
          fit: BoxFit.cover,
          // Decode at the size shown; full camera photos would use 50 MB of memory each.
          memCacheWidth: (250 * MediaQuery.devicePixelRatioOf(context)).round(),
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, _) => placeholder,
          errorWidget: (_, _, _) => placeholder,
        ),
      ),
    );
  }
}

class VideoTile extends StatelessWidget {
  const VideoTile({super.key, required this.message});
  final Message message;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF1C2A33),
        child: InkWell(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => VideoScreen(message: message))),
          child: Stack(alignment: Alignment.center, children: [
            const CircleAvatar(
              radius: 26,
              backgroundColor: Colors.black45,
              child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36, semanticLabel: 'Play video'),
            ),
            Positioned(
              left: 10,
              bottom: 8,
              child: Text(
                fileSize(message.file!.size),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ]),
        ),
      );
}

class DocumentTile extends StatefulWidget {
  const DocumentTile({super.key, required this.message});
  final Message message;

  @override
  State<DocumentTile> createState() => _DocumentTileState();
}

class _DocumentTileState extends State<DocumentTile> {
  bool _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await ChatFiles.get(StoreScope.read(context).api, widget.message);
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No app on this phone can open this file.')));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.message.file!;
    final extension = file.extension;
    final color = switch (extension) {
      'PDF' => const Color(0xFFD9483B),
      'XLS' || 'XLSX' || 'ODS' || 'CSV' => const Color(0xFF1E8E4E),
      'DOC' || 'DOCX' || 'ODT' => const Color(0xFF3B72D9),
      'PPT' || 'PPTX' => const Color(0xFFD97B2B),
      _ => const Color(0xFF66757F),
    };
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: context.scheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 40,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : Text(
                        extension,
                        maxLines: 1,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(fileSize(file.size), style: TextStyle(fontSize: 12, color: context.chat.muted)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/* ---------------------------------------------------------------- Sound */

/// One player for the whole app, so starting a voice message stops the previous one.
class _Player extends ChangeNotifier {
  _Player._() {
    _audio.onPositionChanged.listen((p) => _set(() => position = p));
    _audio.onDurationChanged.listen((d) => _set(() => duration = d));
    _audio.onPlayerStateChanged.listen((s) => _set(() => playing = s == PlayerState.playing));
    _audio.onPlayerComplete.listen((_) => _set(() {
          position = Duration.zero;
          playing = false;
          _finished = true;
        }));
  }
  static final instance = _Player._();

  final _audio = AudioPlayer();
  int? messageId;
  bool playing = false;
  bool _finished = false;
  double speed = 1;
  Duration position = Duration.zero, duration = Duration.zero;

  void _set(void Function() change) {
    change();
    notifyListeners();
  }

  Future<void> toggle(int id, String path) async {
    if (messageId == id && !_finished) return playing ? _audio.pause() : _audio.resume();
    await _audio.stop();
    _set(() {
      messageId = id;
      _finished = false;
      position = duration = Duration.zero;
    });
    await _audio.play(DeviceFileSource(path));
    await _audio.setPlaybackRate(speed);
  }

  Future<void> seek(double fraction) => _audio.seek(duration * fraction);

  Future<void> nextSpeed() async {
    _set(() => speed = speed == 1 ? 1.5 : (speed == 1.5 ? 2 : 1));
    if (playing) await _audio.setPlaybackRate(speed);
  }

  Future<void> stop() async {
    await _audio.stop();
    _set(() => messageId = null);
  }
}

/// Stops the sound when a chat is closed, or before recording.
Future<void> stopAudio() => _Player.instance.messageId == null ? Future.value() : _Player.instance.stop();

class AudioTile extends StatefulWidget {
  const AudioTile({super.key, required this.message});
  final Message message;

  @override
  State<AudioTile> createState() => _AudioTileState();
}

class _AudioTileState extends State<AudioTile> {
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await ChatFiles.get(StoreScope.read(context).api, widget.message);
      if (mounted) await _Player.instance.toggle(widget.message.id, file.path);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final file = widget.message.file!;
    final player = _Player.instance;
    return SizedBox(
      width: 270,
      child: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final active = player.messageId == widget.message.id;
          final total = player.duration.inMilliseconds;
          final value = active && total > 0 ? (player.position.inMilliseconds / total).clamp(0.0, 1.0) : 0.0;
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 8, 0),
            child: Row(children: [
              IconButton.filled(
                tooltip: active && player.playing ? 'Pause' : 'Play',
                onPressed: _toggle,
                icon: _busy
                    ? SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: context.scheme.onPrimary),
                      )
                    : Icon(active && player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (file.kind == FileKind.audio)
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  SizedBox(
                    height: 28,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      ),
                      child: Slider(value: value, onChanged: active && total > 0 ? player.seek : null),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      active ? _time(player.position) : (file.kind == FileKind.voice ? 'Voice message' : fileSize(file.size)),
                      style: TextStyle(fontSize: 12, color: context.chat.muted),
                    ),
                  ),
                ]),
              ),
              if (active)
                TextButton(
                  onPressed: player.nextSpeed,
                  style: TextButton.styleFrom(minimumSize: const Size(44, 36), padding: EdgeInsets.zero),
                  child: Text('${player.speed == 1.5 ? '1.5' : player.speed.toInt()}×'),
                ),
            ]),
          );
        },
      ),
    );
  }
}
