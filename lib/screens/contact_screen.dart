import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../theme.dart';
import '../widgets/attachments.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';

void openContact(BuildContext context, int contactId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ContactScreen(contactId: contactId)));

/// Photo, phone, email and everything shared in the chat.
class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key, required this.contactId});
  final int contactId;

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  late Future<List<Message>> _files = _load();

  Future<List<Message>> _load() => StoreScope.read(context).chat(widget.contactId).search('', files: true);

  Future<void> _launch(String scheme, String path) async {
    final ok = await launchUrl(Uri(scheme: scheme, path: path)).catchError((_) => false);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No app on this phone can do that.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = StoreScope.of(context).contact(widget.contactId);
    if (c == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.person_off_outlined, title: 'This staff member is no longer active'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Contact info')),
      body: FutureBuilder(
        future: _files,
        builder: (context, snapshot) {
          final files = snapshot.data ?? const <Message>[];
          final photos = files.where((m) => m.file?.kind == FileKind.image).toList();
          final videos = files.where((m) => m.file?.kind == FileKind.video).toList();
          final documents = files.where((m) => m.file?.kind == FileKind.doc).toList();
          final media = [...photos, ...videos]..sort((a, b) => b.id.compareTo(a.id));

          return CustomScrollView(slivers: [
            SliverToBoxAdapter(child: _profile(context, c)),
            if (snapshot.connectionState != ConnectionState.done)
              const SliverToBoxAdapter(
                child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              )
            else if (snapshot.hasError)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.cloud_off,
                  title: 'Could not load shared files',
                  text: '${snapshot.error}',
                  action: 'Try again',
                  onAction: () => setState(() => _files = _load()),
                ),
              )
            else if (media.isEmpty && documents.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Photos, videos and documents you share appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.chat.muted),
                  ),
                ),
              ),
            if (media.isNotEmpty) ...[
              const SliverToBoxAdapter(child: _Heading('Photos and videos')),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 140,
                    mainAxisSpacing: 3,
                    crossAxisSpacing: 3,
                  ),
                  itemCount: media.length,
                  itemBuilder: (_, i) => media[i].file!.kind == FileKind.image
                      ? PhotoThumb(message: media[i])
                      : VideoTile(message: media[i]),
                ),
              ),
            ],
            if (documents.isNotEmpty) ...[
              const SliverToBoxAdapter(child: _Heading('Documents')),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverList.builder(
                  itemCount: documents.length,
                  itemBuilder: (_, i) => DocumentTile(message: documents[i]),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ]);
        },
      ),
    );
  }

  Widget _profile(BuildContext context, Contact c) => Column(children: [
        const SizedBox(height: 12),
        Avatar(c, radius: 60),
        const SizedBox(height: 14),
        Text(c.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600)),
        if (!c.isSelf)
          Text(c.online ? 'online' : c.seen, style: TextStyle(color: context.chat.muted)),
        const SizedBox(height: 16),
        Wrap(spacing: 12, children: [
          _action(Icons.chat_outlined, 'Message', () => openChat(context, c.id)),
          if (!c.isSelf && c.mobile.isNotEmpty) _action(Icons.call_outlined, 'Call', () => _launch('tel', c.mobile)),
          if (!c.isSelf && c.email.isNotEmpty) _action(Icons.mail_outline, 'Email', () => _launch('mailto', c.email)),
        ]),
        const SizedBox(height: 16),
        if (c.mobile.isNotEmpty)
          ListTile(leading: const Icon(Icons.phone_outlined), title: Text(c.mobile), subtitle: const Text('Mobile')),
        if (c.email.isNotEmpty)
          ListTile(leading: const Icon(Icons.mail_outline), title: Text(c.email), subtitle: const Text('Email')),
        const Divider(),
      ]);

  Widget _action(IconData icon, String label, VoidCallback onTap) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          fixedSize: const Size(96, 66),
          padding: EdgeInsets.zero,
          side: BorderSide(color: context.chat.muted.withValues(alpha: 0.3)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 4, children: [Icon(icon), Text(label)]),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
        child: Text(text, style: TextStyle(color: context.chat.muted, fontWeight: FontWeight.w600)),
      );
}
