import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/chat_controller.dart';
import '../core/models.dart';
import '../theme.dart';
import 'attachments.dart';
import 'common.dart';

/// One message with its quote, attachment, text, time, ticks and reactions.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.chat,
    required this.contact,
    required this.message,
    required this.tail,
    required this.onMenu,
    required this.onReply,
    required this.onQuote,
    required this.onReact,
  });

  final ChatController chat;
  final Contact contact;
  final Message message;

  /// The first of several messages in a row has a small corner.
  final bool tail;
  final VoidCallback onMenu, onReply;
  final ValueChanged<int> onQuote;
  final ValueChanged<String> onReact;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final body = _Frame(
      mine: m.mine,
      tail: tail,
      child: m.deleted
          ? _withMeta(
              context,
              Text.rich(TextSpan(
                style: TextStyle(color: context.chat.muted, fontStyle: FontStyle.italic, fontSize: 15),
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Icon(Icons.block, size: 16, color: context.chat.muted),
                  ),
                  const TextSpan(text: ' This message was deleted'),
                  _metaSpace(context),
                ],
              )),
            )
          : _content(context),
    );

    if (m.deleted) return body;
    return _SwipeToReply(
      onReply: onReply,
      child: GestureDetector(
        onLongPress: () {
          HapticFeedback.mediumImpact();
          onMenu();
        },
        onDoubleTap: () {
          HapticFeedback.lightImpact();
          onReact('❤️');
        },
        child: Column(
          crossAxisAlignment: m.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            body,
            if (m.reactions.isNotEmpty)
              Transform.translate(
                offset: const Offset(0, -6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Wrap(spacing: 4, children: [for (final r in m.reactions) _reaction(context, r)]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final m = message;
    final text = m.text.isEmpty ? null : _withMeta(context, _MessageText(m.text, metaSpace: _metaSpace(context)));
    if (text != null && m.reply == null && m.file == null) return text;

    // All parts as wide as the widest one, so the time is always at the right edge.
    return IntrinsicWidth(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (m.reply != null)
          QuoteBox(
            title: m.reply!.mine ? 'You' : contact.firstName,
            text: m.reply!.text,
            onTap: () => onQuote(m.reply!.id),
          ),
        if (m.file != null) AttachmentView(message: m),
        text ??
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [_meta(context)]),
            ),
      ]),
    );
  }

  Widget _reaction(BuildContext context, Reaction r) => GestureDetector(
        onTap: () => onReact(r.emoji),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: r.mine ? context.chat.accentSoft : context.chat.theirs,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.chat.wallpaper, width: 1.5),
          ),
          child: Text(r.count > 1 ? '${r.emoji} ${r.count}' : r.emoji, style: const TextStyle(fontSize: 13)),
        ),
      );

  Widget _withMeta(BuildContext context, Widget text) => Padding(
        padding: const EdgeInsets.fromLTRB(9, 5, 9, 5),
        child: Stack(children: [text, Positioned(right: 0, bottom: 0, child: _meta(context))]),
      );

  bool get _hasTicks => message.mine && !message.deleted && !contact.isSelf;

  /// Keeps the end of the last text line free for the time and ticks.
  InlineSpan _metaSpace(BuildContext context) {
    final text = MediaQuery.textScalerOf(context).scale(message.edited ? 88 : 52);
    return WidgetSpan(child: SizedBox(width: text + (_hasTicks ? 22 : 4), height: 14));
  }

  Widget _meta(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(
          message.edited ? 'Edited ${message.time}' : message.time,
          style: TextStyle(fontSize: 11, height: 1.2, color: context.chat.muted),
        ),
        if (_hasTicks) ...[const SizedBox(width: 3), Ticks(chat.tickFor(message))],
      ]);
}

/// A message that is still being sent, or could not be.
class OutgoingBubble extends StatelessWidget {
  const OutgoingBubble({super.key, required this.item, required this.onRetry, required this.onDiscard});
  final Outgoing item;
  final VoidCallback onRetry, onDiscard;

  @override
  Widget build(BuildContext context) {
    final failed = item.error != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      _Frame(
        mine: true,
        tail: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            if (item.path != null)
              Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [
                if (!failed)
                  SizedBox.square(
                    dimension: 26,
                    // Unknown progress while waiting for earlier messages.
                    child: CircularProgressIndicator(strokeWidth: 3, value: item.progress > 0 ? item.progress : null),
                  ),
                Flexible(
                  child: Text(
                    item.voice ? 'Voice message' : item.fileName!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            if (item.text.isNotEmpty) Text(shorten(item.text) ?? item.text, style: const TextStyle(fontSize: 16)),
            if (!failed) Icon(Icons.schedule, size: 14, color: context.chat.muted, semanticLabel: 'Sending'),
          ]),
        ),
      ),
      if (failed)
        Padding(
          padding: const EdgeInsets.only(left: 48, right: 12),
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(item.error!, style: TextStyle(color: context.scheme.error, fontSize: 12.5)),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
              TextButton(onPressed: onDiscard, child: const Text('Discard')),
            ],
          ),
        ),
    ]);
  }
}

/// Coloured bubble with rounded corners, never wider than 80% of the screen.
class _Frame extends StatelessWidget {
  const _Frame({required this.mine, required this.tail, required this.child});
  final bool mine, tail;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(16), corner = Radius.circular(4);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        margin: EdgeInsets.fromLTRB(12, tail ? 6 : 1.5, 12, 1.5),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: mine ? context.chat.mine : context.chat.theirs,
          borderRadius: BorderRadius.only(
            topLeft: !mine && tail ? corner : round,
            topRight: mine && tail ? corner : round,
            bottomLeft: round,
            bottomRight: round,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// The message being answered; also used above the text field.
class QuoteBox extends StatelessWidget {
  const QuoteBox({super.key, required this.title, required this.text, this.onTap, this.onClose});
  final String title, text;
  final VoidCallback? onTap, onClose;

  @override
  Widget build(BuildContext context) {
    final accent = context.scheme.primary;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: context.scheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(border: Border(left: BorderSide(color: accent, width: 4))),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
            child: Row(mainAxisSize: onClose == null ? MainAxisSize.min : MainAxisSize.max, children: [
              Flexible(
                fit: onClose == null ? FlexFit.loose : FlexFit.tight,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(color: accent, fontWeight: FontWeight.w600, fontSize: 13)),
                  Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.chat.muted, fontSize: 13.5),
                  ),
                ]),
              ),
              if (onClose != null)
                IconButton(tooltip: 'Cancel', onPressed: onClose, icon: const Icon(Icons.close, size: 20)),
            ]),
          ),
        ),
      ),
    );
  }
}

/* ----------------------------------------------------------------- Text */

/// The start of a very long message, or null when it can be shown whole.
String? shorten(String text) {
  const maxChars = 700, maxLines = 18;
  var end = text.length;
  var newline = -1;
  for (var i = 0; i < maxLines; i++) {
    newline = text.indexOf('\n', newline + 1);
    if (newline < 0) break;
  }
  if (newline >= 0) end = newline;
  if (end > maxChars) {
    // By visible character, so emojis and Hindi or Marathi letters are never cut in half.
    end = text.characters.take(maxChars).string.length;
  }
  return end < text.length ? text.substring(0, end).trimRight() : null;
}

final _link = RegExp(r'https?://[^\s<>"]+');
// Valid with unicode: true, which the lint does not know.
// ignore: valid_regexps
final _onlyEmoji = RegExp(r'^(?:\p{Extended_Pictographic}|\p{Emoji_Modifier}|\u200D|\uFE0F|\s)+$', unicode: true);

bool isBigEmoji(String text) => text.characters.length <= 3 && _onlyEmoji.hasMatch(text);

class _MessageText extends StatefulWidget {
  const _MessageText(this.text, {required this.metaSpace});
  final String text;
  final InlineSpan metaSpace;

  @override
  State<_MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<_MessageText> {
  final _taps = <TapGestureRecognizer>[];
  bool _expanded = false;
  late String? _short;
  late bool _big;

  /// Parsed once per text, not on every redraw.
  late List<InlineSpan> _spans;
  Color? _accent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_accent != context.scheme.primary) _parse();
  }

  @override
  void didUpdateWidget(_MessageText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _parse();
  }

  @override
  void dispose() {
    _clearTaps();
    super.dispose();
  }

  void _clearTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  void _parse() {
    _clearTaps();
    _accent = context.scheme.primary;
    _big = isBigEmoji(widget.text);
    _short = shorten(widget.text);
    final text = _expanded ? widget.text : (_short ?? widget.text);

    _spans = [];
    var start = 0;
    for (final match in _link.allMatches(text)) {
      if (match.start > start) _spans.add(TextSpan(text: text.substring(start, match.start)));
      final uri = Uri.tryParse(match[0]!);
      final tap = TapGestureRecognizer()
        ..onTap = () {
          if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
        };
      _taps.add(tap);
      _spans.add(TextSpan(
        text: match[0],
        recognizer: tap,
        style: TextStyle(color: _accent, decoration: TextDecoration.underline, decorationColor: _accent),
      ));
      start = match.end;
    }
    if (start < text.length) _spans.add(TextSpan(text: text.substring(start)));

    if (_short != null && !_expanded) {
      final more = TapGestureRecognizer()
        ..onTap = () => setState(() {
              _expanded = true;
              _parse();
            });
      _taps.add(more);
      _spans.add(TextSpan(
        text: '… Read more',
        recognizer: more,
        style: TextStyle(color: _accent, fontWeight: FontWeight.w600),
      ));
    }
  }

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [..._spans, widget.metaSpace]),
        style: TextStyle(fontSize: _big ? 38 : 16, height: 1.3),
      );
}

/* ---------------------------------------------------------------- Swipe */

/// Drag a message to the right to answer it.
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({required this.onReply, required this.child});
  final VoidCallback onReply;
  final Widget child;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> with SingleTickerProviderStateMixin {
  static const _trigger = 56.0;
  late final _offset = AnimationController(vsync: this, upperBound: 80, duration: const Duration(milliseconds: 180));

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    final before = _offset.value;
    _offset.value += d.delta.dx;
    if (before < _trigger && _offset.value >= _trigger) HapticFeedback.selectionClick();
  }

  void _end(_) {
    if (_offset.value >= _trigger) widget.onReply();
    _offset.animateTo(0, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => _offset.animateTo(0),
      child: AnimatedBuilder(
        animation: _offset,
        child: widget.child,
        builder: (context, child) => Stack(alignment: Alignment.centerLeft, children: [
          if (_offset.value > 0)
            Opacity(
              opacity: (_offset.value / _trigger).clamp(0, 1),
              child: Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Icon(Icons.reply, color: context.chat.muted),
              ),
            ),
          Transform.translate(offset: Offset(_offset.value, 0), child: child),
        ]),
      ),
    );
  }
}
