import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/files.dart';
import '../core/models.dart';
import '../widgets/common.dart';

AppBar _bar(Message m) => AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          m.file!.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
        Text('${m.date}, ${m.time}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ]),
    );

/// Full-screen photo with pinch to zoom.
class PhotoScreen extends StatelessWidget {
  const PhotoScreen({super.key, required this.message});
  final Message message;

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.read(context).api;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _bar(message),
      body: InteractiveViewer(
        maxScale: 5,
        child: SizedBox.expand(
          child: CachedNetworkImage(
            imageUrl: api.fileUrl(message.id),
            httpHeaders: api.headers,
            fit: BoxFit.contain,
            // Sharp when zoomed, without decoding a 50-megapixel original.
            memCacheWidth: 2400,
            placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
            errorWidget: (_, _, _) => const Center(
              child: Text('This photo could not be loaded.', style: TextStyle(color: Colors.white70)),
            ),
          ),
        ),
      ),
    );
  }
}

class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key, required this.message});
  final Message message;

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  VideoPlayerController? _video;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = StoreScope.read(context).api;
    try {
      final File file = await ChatFiles.get(api, widget.message);
      if (!mounted) return;
      final video = VideoPlayerController.file(file);
      _video = video;
      await video.initialize();
      if (!mounted) return;
      setState(() {});
      await video.play();
    } catch (_) {
      if (mounted) setState(() => _error = 'This video could not be played.');
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;
    final ready = video != null && video.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _bar(widget.message),
      body: SafeArea(
        child: Center(
          child: _error != null
              ? Text(_error!, style: const TextStyle(color: Colors.white70))
              : !ready
                  ? const CircularProgressIndicator()
                  : GestureDetector(
                      onTap: () => video.value.isPlaying ? video.pause() : video.play(),
                      child: AspectRatio(
                        aspectRatio: video.value.aspectRatio,
                        child: Stack(alignment: Alignment.center, children: [
                          VideoPlayer(video),
                          ValueListenableBuilder(
                            valueListenable: video,
                            builder: (_, value, _) => value.isPlaying
                                ? const SizedBox.shrink()
                                : const Icon(Icons.play_circle_fill, size: 72, color: Colors.white70),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: VideoProgressIndicator(video, allowScrubbing: true),
                          ),
                        ]),
                      ),
                    ),
        ),
      ),
    );
  }
}
