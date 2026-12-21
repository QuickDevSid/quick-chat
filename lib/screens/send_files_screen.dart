import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../theme.dart';

/// A file chosen to be sent, already checked for type and size.
typedef ChosenFile = ({String path, String name, int size});

/// Shows the chosen files before sending. Returns the caption, or null when cancelled.
class SendFilesScreen extends StatefulWidget {
  const SendFilesScreen({super.key, required this.files, required this.to, this.caption = ''});
  final List<ChosenFile> files;
  final String to, caption;

  @override
  State<SendFilesScreen> createState() => _SendFilesScreenState();
}

class _SendFilesScreenState extends State<SendFilesScreen> {
  late final _caption = TextEditingController(text: widget.caption);
  int _page = 0;

  static const _images = ['jpg', 'jpeg', 'png', 'gif', 'webp'];

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final files = widget.files;
    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: ChatColors.erpAccent, brightness: Brightness.dark),
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: Text(files.length == 1 ? 'Send to ${widget.to}' : '${_page + 1} of ${files.length}'),
        ),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: PageView.builder(
                itemCount: files.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final f = files[i];
                  if (_images.contains(f.name.split('.').last.toLowerCase())) {
                    return Image.file(File(f.path), fit: BoxFit.contain, cacheWidth: 1200);
                  }
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.insert_drive_file_outlined, size: 84, color: Colors.white70),
                        const SizedBox(height: 16),
                        Text(f.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
                        Text(fileSize(f.size), style: const TextStyle(color: Colors.white70)),
                      ]),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(spacing: 8, children: [
                Expanded(
                  child: TextField(
                    controller: _caption,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: Api.maxText,
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Add a caption...',
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Send',
                  iconSize: 24,
                  padding: const EdgeInsets.all(12),
                  onPressed: () => Navigator.pop(context, _caption.text.trim()),
                  icon: const Icon(Icons.send_rounded),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
