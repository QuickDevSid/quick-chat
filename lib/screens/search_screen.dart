import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Searches one chat and returns the id of the message that was chosen.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.contactId});
  final int contactId;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _input = TextEditingController();
  Timer? _wait;
  List<Message>? _results;
  String? _error;
  String _term = '';

  @override
  void dispose() {
    _wait?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _wait?.cancel();
    _term = value.trim();
    if (_term.length < 2) {
      setState(() => _results = _error = null);
      return;
    }
    _wait = Timer(const Duration(milliseconds: 300), _search);
  }

  Future<void> _search() async {
    final term = _term;
    List<Message>? results;
    String? error;
    try {
      results = await StoreScope.read(context).chat(widget.contactId).search(term);
    } on ApiException catch (e) {
      error = e.message;
    }
    // A slow answer to an older search must not replace a newer one.
    if (!mounted || term != _term) return;
    setState(() {
      _results = results;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final contact = StoreScope.of(context).contact(widget.contactId);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _input,
          autofocus: true,
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search in chat',
            hintStyle: TextStyle(color: context.chat.muted),
            border: InputBorder.none,
          ),
        ),
      ),
      body: _error != null
          ? EmptyState(icon: Icons.cloud_off, title: 'Search failed', text: _error, action: 'Try again', onAction: _search)
          : results == null
              ? const EmptyState(icon: Icons.search, title: 'Type at least 2 characters')
              : results.isEmpty
                  ? const EmptyState(icon: Icons.search_off, title: 'Nothing found')
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, i) {
                        final m = results[i];
                        return ListTile(
                          title: Text(m.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${m.mine ? 'You' : contact?.firstName ?? ''} · ${m.date}, ${m.time}',
                            style: TextStyle(color: context.chat.muted, fontSize: 12.5),
                          ),
                          onTap: () => Navigator.pop(context, m.id),
                        );
                      },
                    ),
    );
  }
}
