import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../theme.dart';

/// Gives every screen access to the [AppStore] and rebuilds it on changes.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// For callbacks and initState: no rebuild when the store changes.
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

void showError(BuildContext context, Object error) {
  if (!context.mounted) return;
  final text = error is ApiException ? error.message : 'Something went wrong. Please try again.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Staff photo, or coloured initials, with an optional online dot.
class Avatar extends StatelessWidget {
  const Avatar(this.contact, {super.key, this.radius = 25, this.showOnline = false});

  final Contact contact;
  final double radius;
  final bool showOnline;

  static const _colors = [
    Color(0xFF5B7FD6), Color(0xFF3D9C8F), Color(0xFFC46A8E), Color(0xFFB9803A), //
    Color(0xFF8468C4), Color(0xFF4C93B8), Color(0xFFC2674F), Color(0xFF6A9447),
  ];

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    final size = radius * 2;
    final initials = Container(
      color: _colors[contact.id % _colors.length],
      alignment: Alignment.center,
      child: Text(
        contact.initials,
        textScaler: TextScaler.noScaling,
        style: TextStyle(color: Colors.white, fontSize: radius * 0.72, fontWeight: FontWeight.w600),
      ),
    );

    return SizedBox.square(
      dimension: size,
      child: Stack(children: [
        Positioned.fill(
          child: ClipOval(
            child: contact.photo.isEmpty
                ? initials
                : CachedNetworkImage(
                    imageUrl: store.api.url(contact.photo),
                    httpHeaders: store.api.headers,
                    fit: BoxFit.cover,
                    memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
                    placeholder: (_, _) => initials,
                    errorWidget: (_, _, _) => initials,
                  ),
          ),
        ),
        if (showOnline && contact.online && !contact.isSelf)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: const Color(0xFF25D366),
                shape: BoxShape.circle,
                border: Border.all(color: context.scheme.surface, width: 2),
              ),
            ),
          ),
      ]),
    );
  }
}

/// One grey tick: sent. Two grey: delivered. Two blue: read.
class Ticks extends StatelessWidget {
  const Ticks(this.state, {super.key, this.size = 16});
  final String state;
  final double size;

  @override
  Widget build(BuildContext context) => Icon(
        state == 'sent' ? Icons.done : Icons.done_all,
        size: size,
        color: state == 'read' ? ChatColors.read : context.chat.muted,
        semanticLabel: {'sent': 'Sent', 'delivered': 'Delivered', 'read': 'Read'}[state],
      );
}

/// Rounded search box used on the list screens.
class SearchPill extends StatelessWidget {
  const SearchPill({super.key, required this.controller, required this.hint, required this.onChanged});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: context.chat.muted),
            prefixIcon: Icon(Icons.search, color: context.chat.muted),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            filled: true,
            fillColor: context.chat.field,
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
          ),
        ),
      ),
    );
  }
}

/// Centred icon and text for empty and error states.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.text, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? text, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: context.chat.muted),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          if (text != null) ...[
            const SizedBox(height: 6),
            Text(text!, textAlign: TextAlign.center, style: TextStyle(color: context.chat.muted)),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: onAction, child: Text(action!)),
          ],
        ]),
      ),
    );
  }
}

/// Chat background with a faint pattern of small parcel and route shapes.
class Wallpaper extends StatelessWidget {
  const Wallpaper({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.chat.wallpaper,
        child: CustomPaint(painter: _Doodles(context.chat.doodle), size: Size.infinite),
      );
}

class _Doodles extends CustomPainter {
  _Doodles(this.color);
  final Color color;

  static const _icons = [
    Icons.local_shipping_outlined, Icons.inventory_2_outlined, Icons.place_outlined, Icons.chat_bubble_outline, //
    Icons.star_border, Icons.route_outlined, Icons.schedule, Icons.favorite_border, Icons.phone_outlined,
    Icons.map_outlined, Icons.photo_camera_outlined, Icons.music_note_outlined,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const step = 58.0;
    final random = Random(7); // same pattern every time
    for (var row = 0; row * step < size.height + step; row++) {
      for (var column = 0; column * step < size.width + step; column++) {
        final icon = _icons[random.nextInt(_icons.length)];
        final angle = (random.nextDouble() - 0.5) * 0.9;
        final painter = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 24, color: color),
          ),
        )..layout();
        canvas
          ..save()
          ..translate(column * step + (row.isOdd ? step / 2 : 0), row * step + 12)
          ..rotate(angle);
        painter.paint(canvas, Offset.zero);
        canvas.restore();
        painter.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_Doodles old) => old.color != color;
}
